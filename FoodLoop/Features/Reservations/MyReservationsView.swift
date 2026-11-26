import Observation
import SwiftUI

@MainActor
@Observable
public final class MyReservationsViewModel {
    private let reservationRepository: any ReservationRepository

    public private(set) var reservations: [Reservation] = []
    public private(set) var isLoading: Bool = false
    public private(set) var errorMessage: String?

    public init(reservationRepository: any ReservationRepository) {
        self.reservationRepository = reservationRepository
    }

    public func observe(seekerUid: String) async {
        isLoading = reservations.isEmpty
        errorMessage = nil
        do {
            for try await list in reservationRepository.observeMyReservations(seekerUid: seekerUid) {
                self.reservations = list
                self.isLoading = false
            }
        } catch is CancellationError {
            // Cancelled normally
        } catch {
            self.isLoading = false
            self.errorMessage = FirebaseBootstrap.mapError(error).localizedDescription
        }
    }
}

/// Seeker My Reservations screen matching PDF Page 1 (`ทั้งหมด / รอรับ / รับแล้ว`).
public struct MyReservationsView: View {
    public enum FilterTab: String, CaseIterable {
        case all
        case upcoming
        case completed

        @MainActor
        var localizedTitle: String {
            switch self {
            case .all: return FL.t("ทั้งหมด", "All")
            case .upcoming: return FL.t("รอรับ", "Active")
            case .completed: return FL.t("รับแล้ว", "Picked Up")
            }
        }
    }

    @Bindable var session: AppSessionViewModel
    @State private var viewModel: MyReservationsViewModel
    @State private var selectedTab: FilterTab = .all
    @State private var selectedPass: PickupPass?
    @State private var fallbackReservation: Reservation?
    @State private var showAuthSheet = false
    @State private var reportTarget: Reservation?
    @State private var simulationTarget: Reservation?
    @State private var simStore = FoodPreparationSimulationStore.shared
    @State private var paymentManager = PromptPayPaymentManager.shared
    @State private var offlineCache = OfflinePickupPassCache.shared
    @State private var receiptTarget: PromptPayTransaction?

    public init(session: AppSessionViewModel) {
        self.session = session
        _viewModel = State(initialValue: MyReservationsViewModel(reservationRepository: session.dependencies.reservationRepository))
    }

    private var filtered: [Reservation] {
        switch selectedTab {
        case .all:
            return viewModel.reservations
        case .upcoming:
            return viewModel.reservations.filter { $0.status == .confirmed && simStore.stage(for: $0) != .handedOver }
        case .completed:
            return viewModel.reservations.filter { $0.status == .pickedUp || simStore.stage(for: $0) == .handedOver }
        }
    }

    public var body: some View {
        NavigationStack {
            Group {
                if let user = session.currentUser {
                    VStack(spacing: 0) {
                        segmentedFilterBar
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)

                        if session.isOfflineRestricted && !offlineCache.activePasses().isEmpty {
                            offlineCachedPassesBanner
                                .padding(.horizontal, 16)
                                .padding(.bottom, 8)
                        }

                        if viewModel.isLoading {
                            ProgressView(FL.t("กำลังโหลดรายการจอง...", "Loading bookings..."))
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        } else if let err = viewModel.errorMessage {
                            FoodLoopStateView(
                                icon: "exclamationmark.triangle.fill",
                                title: FL.t("โหลดข้อมูลไม่สำเร็จ", "Couldn't Load Bookings"),
                                message: err
                            )
                        } else if filtered.isEmpty {
                            FoodLoopStateView(
                                icon: "bag.badge.plus",
                                title: FL.t("ยังไม่มีรายการจองในหมวดนี้", "No Bookings Here Yet"),
                                message: FL.t(
                                    "ค้นหาอาหารฟรีหรือราคาพิเศษใกล้คุณแล้วกดจองเพื่อรับ QR Code",
                                    "Browse free or discounted surplus meals nearby and reserve to receive your QR pass."
                                )
                            )
                        } else {
                            ScrollView {
                                LazyVStack(spacing: 12) {
                                    ForEach(filtered) { res in
                                        reservationRow(res)
                                    }
                                }
                                .padding(16)
                            }
                        }
                    }
                    .task(id: user.id) {
                        await viewModel.observe(seekerUid: user.id)
                    }
                } else {
                    FoodLoopStateView(
                        icon: "person.crop.circle.badge.checkmark",
                        title: FL.t("เข้าสู่ระบบเพื่อดูรายการจองของคุณ", "Sign In to View Bookings"),
                        message: FL.t(
                            "รายการจองและบัตร QR Code แบบใช้ครั้งเดียวจะแสดงที่นี่",
                            "Your active reservations and single-use QR pickup passes appear here."
                        ),
                        actionTitle: FL.t("เข้าสู่ระบบ", "Sign In")
                    ) {
                        showAuthSheet = true
                    }
                }
            }
            .background(FoodLoopColors.canvas)
            .navigationTitle(FL.t("การจองของฉัน", "My Bookings"))
            .sheet(isPresented: $showAuthSheet) {
                AuthSheetView(session: session)
            }
            .sheet(item: $reportTarget) { res in
                ReportIssueSheet(
                    session: session,
                    targetType: "reservation",
                    targetId: res.id,
                    targetName: "\(FL.listingTitle(res.listingTitle)) (\(FL.providerName(res.providerName)))"
                )
            }
            .sheet(item: $simulationTarget) { res in
                FoodHandoverSimulationSheet(
                    reservation: res,
                    rawPickupToken: nil,
                    storageMethod: .chilledBelow5C,
                    perspective: .seeker,
                    listingRepository: session.dependencies.listingRepository,
                    userCoordinate: session.locationService.currentCoordinate,
                    fallbackZoneId: session.selectedZoneId,
                    onCommitRealHandover: nil,
                    onReleaseReservation: {
                        await releaseReservationFromList(res)
                    }
                )
            }
            .sheet(item: $receiptTarget) { tx in
                PromptPayReceiptSheet(transaction: tx)
            }
            .navigationDestination(item: $selectedPass) { pass in
                PickupPassView(pass: pass, session: session)
            }
            .navigationDestination(item: $fallbackReservation) { res in
                PickupPassView(reservation: res, rawPickupToken: nil, session: session)
            }
        }
    }

    private var segmentedFilterBar: some View {
        HStack(spacing: 8) {
            ForEach(FilterTab.allCases, id: \.self) { tab in
                let count = countFor(tab)
                let isSelected = selectedTab == tab
                Button {
                    selectedTab = tab
                } label: {
                    Text("\(tab.localizedTitle) (\(count))")
                        .font(.caption.weight(.bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .foregroundStyle(isSelected ? .white : FoodLoopColors.forest)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(isSelected ? FoodLoopColors.forest : Color.white)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(isSelected ? .clear : FoodLoopColors.border))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func countFor(_ tab: FilterTab) -> Int {
        switch tab {
        case .all:
            return viewModel.reservations.count
        case .upcoming:
            return viewModel.reservations.filter { $0.status == .confirmed && simStore.stage(for: $0) != .handedOver }.count
        case .completed:
            return viewModel.reservations.filter { $0.status == .pickedUp || simStore.stage(for: $0) == .handedOver }.count
        }
    }

    private func reservationRow(_ res: Reservation) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(res.referenceCode)
                    .font(.caption.bold().monospaced())
                    .foregroundStyle(FoodLoopColors.inkSecondary)
                Spacer()
                FoodLoopBadge(badgeForStatus(res.status), compact: true)
            }

            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(FL.listingTitle(res.listingTitle))
                        .flSingleLineCardTitle(size: 15.5, weight: .semibold, minScale: 0.80)
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                    Text(FL.providerName(res.providerName))
                        .flSingleLineMeta(size: 13, weight: .regular)
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                }
                Spacer(minLength: 4)
                let paymentTx = paymentManager.transaction(forReservationId: res.id)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(FL.t("\(res.quantity) ชุด", "\(res.quantity) set(s)"))
                        .flSingleLineCardTitle(size: 14, weight: .semibold)
                        .foregroundStyle(FoodLoopColors.forest)
                        .fixedSize()
                    if let paymentTx {
                        Text(paymentTx.status == .refunded
                             ? FL.t("คืนเงินแล้ว", "Refunded")
                             : FL.t("พร้อมเพย์ \(THBFormatter.format(satang: paymentTx.amountSatang))", "PromptPay \(THBFormatter.format(satang: paymentTx.amountSatang))"))
                            .flSingleLineMeta(size: 11.5, weight: .semibold)
                            .foregroundStyle(paymentTx.status == .refunded ? FoodLoopColors.accentDeep : Color(hex: 0x113566))
                            .fixedSize()
                    } else {
                        Text(res.priceMode == .free
                             ? FL.t("ฟรี", "Free")
                             : THBFormatter.format(satang: res.amountDueSatang))
                            .flSingleLineMeta(size: 11.5, weight: .semibold)
                            .foregroundStyle(res.priceMode == .free ? FoodLoopColors.leaf : FoodLoopColors.accentDeep)
                            .fixedSize()
                    }
                }
            }

            HStack(spacing: 8) {
                Label(
                    FL.t(
                        "รับได้ถึง \(BangkokDateFormatter.pickupUntilString(res.pickupEndAt))",
                        "Pick up by \(BangkokDateFormatter.pickupUntilString(res.pickupEndAt))"
                    ),
                    systemImage: "clock"
                )
                    .font(.caption)
                    .foregroundStyle(FoodLoopColors.inkSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer()
                if res.status == .confirmed {
                    let stage = simStore.stage(for: res)
                    HStack(spacing: 4) {
                        Image(systemName: stage.systemImage)
                            .flScaledFont(size: 10, weight: .bold)
                        Text(FL.prepStageBadge(stage))
                            .flScaledFont(size: 10.5, weight: .bold)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(FoodLoopColors.forest)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(FoodLoopColors.mint)
                    .clipShape(Capsule())
                }
            }

            Divider()

            HStack(spacing: 12) {
                Button {
                    Task {
                        if let token = await session.dependencies.reservationRepository.cachedPickupToken(for: res.id)
                            ?? offlineCache.cachedPass(forReservationId: res.id)?.rawPickupToken
                        {
                            selectedPass = PickupPass(reservation: res, rawPickupToken: token, isIdempotentReplay: false)
                        } else {
                            fallbackReservation = res
                        }
                    }
                } label: {
                    let isCachedOffline = offlineCache.cachedPass(forReservationId: res.id) != nil && res.status == .confirmed
                    HStack(spacing: 4) {
                        Image(systemName: isCachedOffline ? "qrcode.viewfinder" : "qrcode")
                        Text(
                            res.status == .confirmed
                                ? (isCachedOffline ? FL.t("QR ออฟไลน์", "Offline QR") : FL.t("แสดง QR", "Show QR"))
                                : FL.t("ดูรายละเอียด", "Details")
                        )
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(FoodLoopColors.forest)
                }

                if res.status == .confirmed {
                    Button {
                        FoodLoopHaptics.mediumTap()
                        simulationTarget = res
                    } label: {
                        Label(FL.t("ติดตามสถานะ", "Track Order"), systemImage: "clock.arrow.circlepath")
                            .font(.caption.weight(.bold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .foregroundStyle(FoodLoopColors.accentDeep)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(FoodLoopColors.cream)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }

                if let paymentTx = paymentManager.transaction(forReservationId: res.id) {
                    Button {
                        FoodLoopHaptics.lightTap()
                        receiptTarget = paymentTx
                    } label: {
                        Label(FL.t("สลิป", "Slip"), systemImage: "doc.text.fill")
                            .font(.caption.weight(.bold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .foregroundStyle(Color(hex: 0x113566))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(Color(hex: 0xEBF3FC))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                Button {
                    reportTarget = res
                } label: {
                    Label(FL.t("รายงาน", "Report"), systemImage: "flag")
                        .font(.caption.weight(.medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                }
            }
        }
        .padding(14)
        .foodLoopCard()
    }

    private var offlineCachedPassesBanner: some View {
        let passes = offlineCache.activePasses()
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "wifi.slash")
                    .font(.caption.bold())
                    .foregroundStyle(FoodLoopColors.forest)
                Text(
                    FL.t(
                        "โหมดออฟไลน์ · บัตร QR พร้อมใช้งาน (\(passes.count))",
                        "Offline Mode · \(passes.count) QR \(passes.count == 1 ? "Pass" : "Passes") Ready"
                    )
                )
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(FoodLoopColors.forest)
            }

            ForEach(passes) { cached in
                Button {
                    FoodLoopHaptics.lightTap()
                    selectedPass = PickupPass(
                        reservation: cached.asReservation(seekerUid: session.currentUser?.id ?? "offline"),
                        rawPickupToken: cached.rawPickupToken,
                        isIdempotentReplay: false
                    )
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "qrcode")
                            .foregroundStyle(FoodLoopColors.forest)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("\(FL.listingTitle(cached.listingTitle)) · \(cached.referenceCode)")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(FoodLoopColors.inkPrimary)
                                .lineLimit(1)
                            Text(
                                FL.t(
                                    "\(cached.providerName) · รับถึง \(BangkokDateFormatter.timeString(cached.pickupEndAt)) น.",
                                    "\(FL.providerName(cached.providerName)) · Until \(FL.timeString(cached.pickupEndAt))"
                                )
                            )
                                .font(.caption2)
                                .foregroundStyle(FoodLoopColors.inkSecondary)
                                .lineLimit(1)
                        }
                        Spacer()
                        Text(FL.t("เปิด QR", "Open QR"))
                            .font(.caption2.weight(.heavy))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(FoodLoopColors.forest)
                            .clipShape(Capsule())
                    }
                    .padding(10)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(12)
        .background(FoodLoopColors.mint.opacity(0.75))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(FoodLoopColors.forest.opacity(0.22), lineWidth: 1))
    }

    private func releaseReservationFromList(_ res: Reservation) async -> Reservation? {
        guard let updated = try? await session.dependencies.reservationRepository.cancelReservation(
            id: res.id,
            reason: FL.t("ติดธุระ ปล่อยสิทธิ์ให้คนใกล้ร้านรับแทน", "Running late — released meal for nearby neighbor"),
            requestId: UUID().uuidString
        ) else {
            return nil
        }
        offlineCache.remove(reservationId: res.id)
        PickupNotificationManager.shared.cancelReminders(forReservationId: res.id)
        await PickupLiveActivityManager.shared.endActivity(
            forReservationId: res.id,
            finalStatus: .cancelled,
            immediate: true
        )
        if updated.stockReturned {
            _ = paymentManager.processAutoRefund(
                forReservationId: res.id,
                reason: FL.t("ปล่อยสิทธิ์ก่อนเวลาเริ่มรับอาหาร (คืนเงินพร้อมเพย์อัตโนมัติ)", "Released before pickup started (PromptPay auto-refund)")
            )
        }
        return updated
    }

    private func badgeForStatus(_ status: ReservationStatus) -> FoodLoopBadgeKind {
        switch status {
        case .confirmed: return .reserved
        case .pickedUp: return .completed
        case .cancelledBySeeker, .cancelledByProvider: return .cancelled
        case .expired, .noShow: return .expired
        }
    }
}
