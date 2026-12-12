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
                FoodPreparationSimulationStore.shared.syncFromServer(list)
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

    /// One-shot pull-to-refresh snapshot fetch for responsive manual refresh.
    public func refreshOnce(seekerUid: String) async {
        errorMessage = nil
        do {
            for try await list in reservationRepository.observeMyReservations(seekerUid: seekerUid) {
                FoodPreparationSimulationStore.shared.syncFromServer(list)
                self.reservations = list
                self.isLoading = false
                break
            }
        } catch is CancellationError {
            // Cancelled normally
        } catch {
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
    @State private var celebrationTarget: Reservation?
    @State private var engagement = DinerEngagementStore.shared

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
                        // Sleek Botanical Pickup Summary Strip
                        if !viewModel.reservations.isEmpty {
                            pickupSummaryRibbon
                                .padding(.horizontal, 16)
                                .padding(.top, 8)
                                .padding(.bottom, 4)
                        }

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
                            ScrollView {
                                FoodLoopStateView(
                                    icon: "bag.badge.plus",
                                    title: FL.t("ยังไม่มีรายการจองในหมวดนี้", "No Bookings Here Yet"),
                                    message: FL.t(
                                        "ค้นหาอาหารฟรีหรือราคาพิเศษใกล้คุณแล้วกดจองเพื่อรับ QR Code",
                                        "Browse free or discounted surplus meals nearby and reserve to receive your QR pass."
                                    )
                                )
                                .padding(.top, 36)
                            }
                            .refreshable {
                                FoodLoopHaptics.lightTap()
                                await viewModel.refreshOnce(seekerUid: user.id)
                            }
                        } else {
                            ScrollView {
                                LazyVStack(spacing: 12) {
                                    ForEach(filtered) { res in
                                        reservationRow(res)
                                    }
                                }
                                .padding(16)
                            }
                            .refreshable {
                                FoodLoopHaptics.lightTap()
                                await viewModel.refreshOnce(seekerUid: user.id)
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
            .sheet(item: $celebrationTarget) { res in
                PickupCelebrationAndRatingSheet(
                    reservation: res,
                    seekerName: session.currentUser.map { FL.userDisplayName($0.displayName) } ?? FL.t("สมาชิก FoodLoop", "FoodLoop Member"),
                    reservationRepository: session.dependencies.reservationRepository
                )
            }
            .navigationDestination(item: $selectedPass) { pass in
                PickupPassView(pass: pass, session: session)
            }
            .navigationDestination(item: $fallbackReservation) { res in
                PickupPassView(reservation: res, rawPickupToken: nil, session: session)
            }
        }
    }

    private var pickupSummaryRibbon: some View {
        let upcomingCount = countFor(.upcoming)
        let completedCount = countFor(.completed)
        let rescuedMeals = viewModel.reservations
            .filter { $0.status == .pickedUp }
            .reduce(0) { $0 + $1.quantity }
        let co2Badge = FoodLoopImpactMath.compactSavedBadge(forMeals: rescuedMeals)

        return HStack(spacing: 8) {
            HStack(spacing: 5) {
                Image(systemName: "ticket.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color(hex: 0xFFE57A))
                Text(FL.t("รอรับ \(upcomingCount)", "\(upcomingCount) Active"))
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(FoodLoopColors.emeraldSignatureGradient)
            .clipShape(Capsule())

            HStack(spacing: 4) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(FoodLoopColors.forest)
                Text(FL.t("รับแล้ว \(completedCount) มื้อ", "\(completedCount) Completed"))
                    .font(.caption.weight(.bold))
                    .foregroundStyle(FoodLoopColors.inkPrimary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(FoodLoopColors.surface)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(FoodLoopColors.border, lineWidth: 1))

            Spacer(minLength: 2)

            HStack(spacing: 4) {
                Image(systemName: "leaf.fill")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(FoodLoopColors.leaf)
                Text(co2Badge)
                    .font(.caption2.weight(.heavy))
                    .foregroundStyle(FoodLoopColors.forest)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(FoodLoopColors.mint)
            .clipShape(Capsule())
            .fixedSize()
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
                        .foregroundStyle(isSelected ? .white : FoodLoopColors.inkPrimary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(isSelected ? FoodLoopColors.forest : FoodLoopColors.surface)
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
        let isActivePickup = res.status == .confirmed && simStore.stage(for: res) != .handedOver
        let isCompleted = res.status == .pickedUp || simStore.stage(for: res) == .handedOver

        return VStack(spacing: 0) {
            // 1. Apple Wallet-Style Ticket Header Strip
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    if isActivePickup {
                        PulsingLiveDot(color: Color(hex: 0x86EFAC), size: 7)
                            .frame(width: 10, height: 10)
                    } else {
                        Image(systemName: isCompleted ? "checkmark.seal.fill" : "clock.fill")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(isCompleted ? FoodLoopColors.forest : FoodLoopColors.mutedInk)
                    }
                    Text(res.referenceCode)
                        .font(.caption.bold().monospaced())
                        .foregroundStyle(isActivePickup ? .white : FoodLoopColors.inkPrimary)
                }

                Spacer()

                if isActivePickup {
                    let stage = simStore.stage(for: res)
                    HStack(spacing: 4) {
                        Image(systemName: stage.systemImage)
                            .flScaledFont(size: 9.5, weight: .bold)
                        Text(FL.prepStageBadge(stage))
                            .flScaledFont(size: 10, weight: .heavy)
                            .lineLimit(1)
                    }
                    .foregroundStyle(FoodLoopColors.forestDeep)
                    .padding(.horizontal, 8.5)
                    .padding(.vertical, 3.5)
                    .background(Color(hex: 0xFFE57A))
                    .clipShape(Capsule())
                } else {
                    FoodLoopBadge(badgeForStatus(res.status), compact: true)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background {
                if isActivePickup {
                    FoodLoopColors.emeraldSignatureGradient
                } else {
                    isCompleted ? FoodLoopColors.mint.opacity(0.65) : FoodLoopColors.mutedSurface
                }
            }

            // 2. Ticket Body: Meal Info + Pickup Time + Price
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(FL.listingTitle(res.listingTitle))
                            .flSingleLineCardTitle(size: 15.5, weight: .bold, minScale: 0.80)
                            .foregroundStyle(FoodLoopColors.inkPrimary)
                        Text(FL.providerName(res.providerName))
                            .flSingleLineMeta(size: 12.5, weight: .medium)
                            .foregroundStyle(FoodLoopColors.inkSecondary)
                    }
                    Spacer(minLength: 4)
                    let paymentTx = paymentManager.transaction(forReservationId: res.id)
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(FL.t("\(res.quantity) ชุด", "\(res.quantity) set(s)"))
                            .flSingleLineCardTitle(size: 14, weight: .heavy)
                            .foregroundStyle(FoodLoopColors.forest)
                            .fixedSize()
                        if let paymentTx {
                            Text(paymentTx.status == .refunded
                                 ? FL.t("คืนเงินแล้ว", "Refunded")
                                 : FL.t("พร้อมเพย์ \(THBFormatter.format(satang: paymentTx.amountSatang))", "PromptPay \(THBFormatter.format(satang: paymentTx.amountSatang))"))
                                .flSingleLineMeta(size: 11, weight: .bold)
                                .foregroundStyle(paymentTx.status == .refunded ? FoodLoopColors.accentDeep : Color.adaptive(lightHex: 0x113566, darkHex: 0x7CC5FF))
                                .fixedSize()
                        } else {
                            Text(res.priceMode == .free
                                 ? FL.t("ฟรี ฿0", "Free ฿0")
                                 : THBFormatter.format(satang: res.amountDueSatang))
                                .flSingleLineMeta(size: 11.5, weight: .bold)
                                .foregroundStyle(res.priceMode == .free ? FoodLoopColors.leaf : FoodLoopColors.accentDeep)
                                .fixedSize()
                        }
                    }
                }

                HStack(spacing: 6) {
                    Image(systemName: "clock.fill")
                        .font(.caption2)
                        .foregroundStyle(isActivePickup ? FoodLoopColors.coralFlash : FoodLoopColors.mutedInk)
                    Text(
                        FL.t(
                            "รับได้ถึง \(BangkokDateFormatter.pickupUntilString(res.pickupEndAt))",
                            "Pick up by \(BangkokDateFormatter.pickupUntilString(res.pickupEndAt))"
                        )
                    )
                    .font(.caption.weight(.medium))
                    .foregroundStyle(FoodLoopColors.inkSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    Spacer()

                    if isActivePickup, let arrival = res.dinerArrivalStatus {
                        HStack(spacing: 3.5) {
                            Image(systemName: arrival.systemImage)
                                .flScaledFont(size: 9.5, weight: .bold)
                            Text(arrival.shortChipTitle)
                                .flScaledFont(size: 10, weight: .bold)
                        }
                        .foregroundStyle(arrival.isRunningLate ? FoodLoopColors.accentDeep : FoodLoopColors.forest)
                        .padding(.horizontal, 7.5)
                        .padding(.vertical, 3)
                        .background(arrival.isRunningLate ? FoodLoopColors.cream : FoodLoopColors.mint)
                        .clipShape(Capsule())
                        .fixedSize()
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 10)

            // 3. Perforated Ticket-Stub Tear Divider
            HStack(spacing: 0) {
                Circle()
                    .fill(FoodLoopColors.canvas)
                    .frame(width: 14, height: 14)
                    .offset(x: -7)
                Rectangle()
                    .fill(Color.clear)
                    .frame(height: 1)
                    .overlay(
                        Rectangle()
                            .stroke(style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                            .foregroundStyle(FoodLoopColors.border)
                    )
                Circle()
                    .fill(FoodLoopColors.canvas)
                    .frame(width: 14, height: 14)
                    .offset(x: 7)
            }
            .frame(height: 14)

            // 4. Tactile Ticket Action Bar (Prominent Show QR CTA on active tickets!)
            HStack(spacing: 8) {
                Button {
                    FoodLoopHaptics.mediumTap()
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
                    HStack(spacing: 5) {
                        Image(systemName: isCachedOffline ? "qrcode.viewfinder" : "qrcode")
                        Text(
                            res.status == .confirmed
                                ? (isCachedOffline ? FL.t("เปิด QR รับของ", "Open QR Pass") : FL.t("แสดง QR", "Show QR"))
                                : FL.t("ดูรายละเอียด", "Details")
                        )
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                    }
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(isActivePickup ? .white : FoodLoopColors.forest)
                    .padding(.horizontal, isActivePickup ? 12 : 10)
                    .padding(.vertical, 6.5)
                    .background {
                        if isActivePickup {
                            FoodLoopColors.emeraldSignatureGradient
                        } else {
                            FoodLoopColors.mint
                        }
                    }
                    .clipShape(Capsule())
                }
                .buttonStyle(TactilePressButtonStyle(pressedScale: 0.95, enableHaptic: false))

                if res.status == .confirmed {
                    Button {
                        FoodLoopHaptics.mediumTap()
                        simulationTarget = res
                    } label: {
                        Label(FL.t("ติดตาม", "Track"), systemImage: "clock.arrow.circlepath")
                            .font(.caption.weight(.bold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .foregroundStyle(FoodLoopColors.accentDeep)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6.5)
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
                            .foregroundStyle(Color.adaptive(lightHex: 0x113566, darkHex: 0x7CC5FF))
                            .padding(.horizontal, 9.5)
                            .padding(.vertical, 6.5)
                            .background(Color.adaptive(lightHex: 0xEBF3FC, darkHex: 0x16293D))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }

                if res.status == .pickedUp {
                    let existingRating = engagement.rating(forReservationId: res.id)
                    Button {
                        FoodLoopHaptics.lightTap()
                        celebrationTarget = res
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "star.fill")
                                .font(.caption2.weight(.bold))
                            Text(
                                existingRating.map { "\($0.stars).0" }
                                    ?? FL.t("ให้ดาวร้าน", "Rate Store")
                            )
                            .font(.caption.weight(.bold))
                            .lineLimit(1)
                        }
                        .foregroundStyle(FoodLoopColors.accentDeep)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6.5)
                        .background(FoodLoopColors.cream)
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                Button {
                    reportTarget = res
                } label: {
                    Image(systemName: "flag")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(FoodLoopColors.mutedInk)
                        .frame(width: 28, height: 28)
                        .background(FoodLoopColors.canvas)
                        .clipShape(Circle())
                }
                .accessibilityLabel(FL.t("รายงานปัญหา", "Report issue"))
            }
            .padding(.horizontal, 14)
            .padding(.top, 4)
            .padding(.bottom, 12)
        }
        .background(FoodLoopColors.surface)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(
                    isActivePickup ? FoodLoopColors.forest.opacity(0.24) : FoodLoopColors.border,
                    lineWidth: isActivePickup ? 1.3 : 1
                )
        )
        .shadow(
            color: (isActivePickup ? FoodLoopColors.forestDeep : Color.black).opacity(isActivePickup ? 0.12 : 0.05),
            radius: isActivePickup ? 14 : 8,
            y: isActivePickup ? 6 : 3
        )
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
                    .background(FoodLoopColors.surface)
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
