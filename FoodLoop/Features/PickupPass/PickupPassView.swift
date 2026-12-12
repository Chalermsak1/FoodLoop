import SwiftUI
import UIKit

/// 04 · Redesigned Pickup Pass screen — calm, Apple-Wallet boarding-pass hierarchy.
/// Puts the single-use Offline Zero-PII QR pass immediately above the fold, pairs it with a single
/// focused Store Pickup & Directions card, and keeps secondary utilities neatly tucked in the nav bar.
public struct PickupPassView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var reservation: Reservation
    let rawPickupToken: String?
    @Bindable var session: AppSessionViewModel

    @State private var isCancelling = false
    @State private var showCancelConfirm = false
    @State private var errorMessage: String?
    @State private var cardAppeared = false
    @State private var isQRZoomed = false
    @State private var showSimulationSheet = false
    @State private var showDynamicIslandStudio = false
    @State private var listingStorageMethod: StorageMethod = .hotAbove63C
    @State private var listingCoordinate: GeoCoordinate?
    @State private var listingZoneId: String?
    @State private var simStore = FoodPreparationSimulationStore.shared
    @State private var paymentManager = PromptPayPaymentManager.shared
    @State private var notificationManager = PickupNotificationManager.shared
    @State private var liveActivityManager = PickupLiveActivityManager.shared
    @State private var offlineCache = OfflinePickupPassCache.shared
    @State private var speechManager = FoodLoopSpeechAccessibilityManager.shared
    @State private var receiptToShow: PromptPayTransaction?
    @State private var showNavigationOptions = false
    @State private var copiedAddress = false
    @State private var transientToast: String?
    @State private var showCelebrationSheet = false
    @State private var reminderScheduled = false
    @State private var brightnessController = PickupQRBrightnessController()
    @State private var sendingArrivalPing: DinerArrivalStatus?

    private var speechId: String { "pass-\(reservation.id)" }

    private var currentStage: FoodPreparationStage {
        simStore.stage(for: reservation)
    }

    private var resolvedPickupToken: String? {
        if let rawPickupToken, !rawPickupToken.isEmpty {
            return rawPickupToken
        }
        return offlineCache.cachedPass(forReservationId: reservation.id)?.rawPickupToken
    }

    private var resolvedCoordinate: GeoCoordinate? {
        if let listingCoordinate { return listingCoordinate }
        if let cached = offlineCache.cachedPass(forReservationId: reservation.id)?.coordinate {
            return cached
        }
        if let zoneId = listingZoneId ?? session.selectedZoneId,
           let zone = PilotCity.bangkok.zones.first(where: { $0.id == zoneId })
        {
            return GeoCoordinate(latitude: zone.latitude, longitude: zone.longitude)
        }
        return GeoCoordinate(latitude: 13.7465, longitude: 100.5347)
    }

    private var travelEstimate: PickupTravelEstimate? {
        guard let target = resolvedCoordinate else { return nil }
        let fallbackZone = PilotCity.bangkok.zones.first(where: { $0.id == session.selectedZoneId })
            ?? PilotCity.bangkok.zones.first(where: { $0.id == "pathumwan" })
        return PickupNavigationService.estimate(
            from: session.locationService.currentCoordinate,
            fallbackZone: fallbackZone,
            to: target
        )
    }

    public init(pass: PickupPass, session: AppSessionViewModel) {
        _reservation = State(initialValue: pass.reservation)
        self.rawPickupToken = pass.rawPickupToken
        self.session = session
    }

    public init(reservation: Reservation, rawPickupToken: String?, session: AppSessionViewModel) {
        _reservation = State(initialValue: reservation)
        self.rawPickupToken = rawPickupToken
        self.session = session
    }

    public var body: some View {
        ZStack(alignment: .bottom) {
            FoodLoopColors.canvas.ignoresSafeArea()

            // Dreamy illustrated pastel Bangkok cityscape & green park footer
            PickupPassCityscapeFooter()
                .frame(height: 190)
                .frame(maxWidth: .infinity)
                .ignoresSafeArea(edges: .bottom)

            // Celebratory brand confetti shower on confirmed reservation
            if reservation.status == .confirmed {
                ConfettiShowerView()
                    .ignoresSafeArea()
            }

            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        // 1. Compact Status Header (keeps QR ticket cleanly above the fold)
                        compactStatusHeader
                            .padding(.top, 8)

                        // 2. Unified Boarding-Pass QR Ticket Card (Undisputed Hero)
                        boardingPassTicketCard
                            .scaleEffect(cardAppeared ? 1.0 : 0.96)
                            .opacity(cardAppeared ? 1.0 : 0)

                        // 2b. Quick 1-Tap Utility Strip + 1-Tap Bangkok Arrival Ping Card (On My Way / Running Late)
                        if reservation.status == .confirmed {
                            quickPassUtilityRow
                            dinerArrivalPingCard
                        } else if reservation.status == .pickedUp {
                            Button {
                                FoodLoopHaptics.lightTap()
                                showCelebrationSheet = true
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: "star.bubble.fill")
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(FoodLoopColors.marigold)
                                    Text(FL.t("ให้กำลังใจร้านค้า & แชร์การ์ดช่วยโลก", "Praise Store & Share Impact Card"))
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(FoodLoopColors.inkPrimary)
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(FoodLoopColors.forest)
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 13)
                                .foodLoopCard()
                            }
                            .buttonStyle(TactilePressButtonStyle(pressedScale: 0.97, enableHaptic: false))
                        }

                        // 3. Single Focused Pickup Location & Payment Card
                        pickupLocationAndPaymentCard
                            .id("pickup_location_card")

                        if let errorMessage {
                            Text(errorMessage)
                                .font(.caption)
                                .foregroundStyle(FoodLoopColors.danger)
                                .padding(12)
                                .frame(maxWidth: .infinity)
                                .background(FoodLoopColors.dangerSurface)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        }

                        // 4. Quiet Secondary Footer Action (Cancel only when active)
                        if reservation.status == .confirmed {
                            Button(role: .destructive) {
                                FoodLoopHaptics.lightTap()
                                showCancelConfirm = true
                            } label: {
                                Text(
                                    reservation.canSeekerCancelWithStockReturn(at: Date())
                                        ? FL.t("ยกเลิกการจอง (คืนสิทธิ์อัตโนมัติ)", "Cancel Booking (Auto-Returns Meal)")
                                        : FL.t("ยกเลิกการจอง", "Cancel Booking")
                                )
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(FoodLoopColors.danger)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 9)
                                .background(FoodLoopColors.surface.opacity(0.94))
                                .clipShape(Capsule())
                                .overlay(Capsule().stroke(FoodLoopColors.danger.opacity(0.18), lineWidth: 1))
                            }
                            .disabled(isCancelling)
                            .padding(.top, 2)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 28)
                }
                .onAppear {
                    #if DEBUG
                    if ProcessInfo.processInfo.arguments.contains("--scroll-to-live-strip") {
                        Task {
                            try? await Task.sleep(for: .milliseconds(600))
                            proxy.scrollTo("pickup_location_card", anchor: .center)
                        }
                    }
                    #endif
                }
            }

            // Subtle floating feedback toast when toggling reminders / live activity / copy
            if let transientToast {
                HStack(spacing: 7) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.caption.bold())
                        .foregroundStyle(FoodLoopLiveActivityPalette.luminousMint)
                    Text(transientToast)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(FoodLoopColors.forest.opacity(0.96))
                .clipShape(Capsule())
                .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
                .padding(.bottom, 20)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(FoodLoopSpring.snappy, value: transientToast)
        .navigationTitle(FL.t("บัตรรับอาหาร", "Pickup Pass"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                // Clean overflow menu for secondary controls (Reminders, Live Activity, Share, Preview)
                passOptionsMenu
            }
        }
        .onAppear {
            withAnimation(FoodLoopSpring.bouncy.delay(0.08)) {
                cardAppeared = true
            }
            if let token = resolvedPickupToken, reservation.status == .confirmed {
                offlineCache.save(reservation: reservation, rawPickupToken: token, coordinate: listingCoordinate)
                brightnessController.boostForQR()
            }
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("--preview-dynamic-island-studio") {
                showDynamicIslandStudio = true
            } else if ProcessInfo.processInfo.arguments.contains("--preview-order-tracker") {
                showSimulationSheet = true
            } else if ProcessInfo.processInfo.arguments.contains("--preview-pickup-celebration") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    showCelebrationSheet = true
                }
            }
            #endif
            Task {
                await notificationManager.refreshAuthorizationStatus()
            }
        }
        .onDisappear {
            brightnessController.restoreIfNeeded()
            FoodLoopSpeechAccessibilityManager.shared.stop()
        }
        .onChange(of: isQRZoomed) { _, zoomed in
            guard reservation.status == .confirmed else { return }
            if zoomed {
                brightnessController.boostForZoomedQR()
            } else {
                brightnessController.boostForQR()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
            brightnessController.restoreIfNeeded()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            if reservation.status == .confirmed, resolvedPickupToken != nil {
                if isQRZoomed {
                    brightnessController.boostForZoomedQR()
                } else {
                    brightnessController.boostForQR()
                }
            }
        }
        .task(id: reservation.id) {
            simStore.syncFromServer(reservation)
            do {
                for try await updated in session.dependencies.reservationRepository.observeReservation(id: reservation.id) {
                    simStore.syncFromServer(updated)
                    withAnimation(FoodLoopSpring.snappy) {
                        reservation = updated
                    }
                    if updated.status != .confirmed {
                        offlineCache.remove(reservationId: updated.id)
                    }
                }
            } catch is CancellationError {
                // Normal dismissal
            } catch {}
        }
        .task(id: reservation.listingId) {
            if let listing = try? await session.dependencies.listingRepository.fetchListing(id: reservation.listingId) {
                listingStorageMethod = listing.storageMethod
                listingCoordinate = listing.coordinate
                listingZoneId = listing.zoneId
                if let token = resolvedPickupToken, reservation.status == .confirmed {
                    offlineCache.save(reservation: reservation, rawPickupToken: token, coordinate: listing.coordinate)
                }
            }
        }
        .confirmationDialog(
            FL.t("นำทางไปยัง \(reservation.providerName)", "Directions to \(FL.providerName(reservation.providerName))"),
            isPresented: $showNavigationOptions,
            titleVisibility: .visible
        ) {
            if let target = resolvedCoordinate {
                let walkEta = travelEstimate.map {
                    FL.t($0.walkingETAText, "~\($0.walkingMinutes) min walk")
                } ?? FL.t("เดิน", "Walk")
                let driveEta = travelEstimate.map {
                    FL.t($0.drivingETAText, "~\($0.drivingMinutes) min ride")
                } ?? FL.t("ขับรถ", "Drive")
                let storeName = FL.providerName(reservation.providerName)
                Button(FL.t("Apple Maps · เดินเท้า (\(walkEta))", "Apple Maps · Walk (\(walkEta))")) {
                    PickupNavigationService.openInAppleMaps(
                        coordinate: target,
                        placeName: storeName,
                        address: reservation.pickupAddress,
                        walking: true
                    )
                }
                Button(FL.t("Apple Maps · ขับรถ/มอเตอร์ไซค์ (\(driveEta))", "Apple Maps · Drive / Ride (\(driveEta))")) {
                    PickupNavigationService.openInAppleMaps(
                        coordinate: target,
                        placeName: storeName,
                        address: reservation.pickupAddress,
                        walking: false
                    )
                }
                Button(FL.t("เปิดใน Google Maps", "Open in Google Maps")) {
                    PickupNavigationService.openInGoogleMaps(
                        coordinate: target,
                        walking: travelEstimate?.prefersWalking ?? true
                    )
                }
            }
            Button(FL.t("ยกเลิก", "Cancel"), role: .cancel) {}
        } message: {
            Text(reservation.pickupAddress)
        }
        .sheet(isPresented: $showSimulationSheet) {
            FoodHandoverSimulationSheet(
                reservation: reservation,
                rawPickupToken: resolvedPickupToken,
                storageMethod: listingStorageMethod,
                perspective: .seeker,
                listingRepository: session.dependencies.listingRepository,
                userCoordinate: session.locationService.currentCoordinate,
                fallbackZoneId: session.selectedZoneId,
                onCommitRealHandover: nil,
                onReleaseReservation: {
                    await performCancellation()
                    return reservation
                }
            )
        }
        .sheet(isPresented: $showDynamicIslandStudio) {
            DynamicIslandShowcaseSheet(
                reservation: reservation,
                etaMinutes: travelEstimate?.walkingMinutes
            )
        }
        .sheet(item: $receiptToShow) { tx in
            PromptPayReceiptSheet(transaction: tx)
        }
        .sheet(isPresented: $showCelebrationSheet) {
            PickupCelebrationAndRatingSheet(
                reservation: reservation,
                seekerName: session.currentUser.map { FL.userDisplayName($0.displayName) } ?? FL.t("สมาชิก FoodLoop", "FoodLoop Member"),
                reservationRepository: session.dependencies.reservationRepository
            ) { _ in
                showToast(FL.t("ส่งกำลังใจให้ร้านแล้ว (+10 แต้มรักษ์โลก)", "Store praise sent (+10 Eco Points)"))
            }
        }
        .onChange(of: reservation.status) { oldStatus, newStatus in
            if newStatus != .confirmed {
                brightnessController.restoreIfNeeded()
            }
            if oldStatus != .pickedUp && newStatus == .pickedUp {
                showCelebrationSheet = true
            }
        }
        .alert(FL.t("ยืนยันการยกเลิกการจอง?", "Cancel This Reservation?"), isPresented: $showCancelConfirm) {
            Button(FL.t("ไม่ยกเลิก", "Keep Booking"), role: .cancel) {}
            Button(FL.t("ยืนยันยกเลิก", "Confirm Cancel"), role: .destructive) {
                Task { await performCancellation() }
            }
        } message: {
            Text(
                reservation.canSeekerCancelWithStockReturn(at: Date())
                    ? FL.t(
                        "คุณยกเลิกก่อนเวลาเริ่มรับ ระบบจะคืนจำนวนอาหารให้ร้านโดยอัตโนมัติ",
                        "Cancelling before pickup starts automatically returns this meal to the store for someone else."
                    )
                    : FL.t(
                        "เข้าสู่ช่วงเวลารับอาหารแล้ว ระบบจะไม่คืนจำนวนอาหารอัตโนมัติ กรุณาแจ้งร้านหากจำเป็น",
                        "The pickup window has already started, so stock won't auto-return. Please inform the store if needed."
                    )
            )
        }
    }

    private var dinerArrivalPingCard: some View {
        let activeStatus = reservation.dinerArrivalStatus
        return VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 6) {
                Image(systemName: activeStatus?.systemImage ?? "paperplane.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(activeStatus?.isRunningLate == true ? FoodLoopColors.accentDeep : FoodLoopColors.forest)
                Text(FL.t("แจ้งร้านล่วงหน้า (แตะครั้งเดียว)", "1-Tap Arrival Ping"))
                    .font(.caption.weight(.bold))
                    .foregroundStyle(FoodLoopColors.inkPrimary)
                Spacer()
                if let activeStatus {
                    Text(activeStatus.shortChipTitle)
                        .flScaledFont(size: 10, weight: .heavy)
                        .foregroundStyle(activeStatus.isRunningLate ? FoodLoopColors.accentDeep : FoodLoopColors.forest)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(activeStatus.isRunningLate ? FoodLoopColors.cream : FoodLoopColors.mint)
                        .clipShape(Capsule())
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(DinerArrivalStatus.allCases) { choice in
                        let isSelected = activeStatus == choice
                        let isSending = sendingArrivalPing == choice
                        Button {
                            guard sendingArrivalPing == nil else { return }
                            Task { await sendArrivalPing(choice) }
                        } label: {
                            HStack(spacing: 5) {
                                if isSending {
                                    ProgressView()
                                        .controlSize(.mini)
                                        .tint(isSelected ? .white : FoodLoopColors.forest)
                                } else {
                                    Image(systemName: choice.systemImage)
                                        .flScaledFont(size: 10.5, weight: .bold)
                                }
                                Text(choice.shortChipTitle)
                                    .flSingleLineMeta(size: 11.5, weight: .bold)
                            }
                            .foregroundStyle(
                                isSelected
                                    ? Color.white
                                    : (choice.isRunningLate ? FoodLoopColors.accentDeep : FoodLoopColors.inkPrimary)
                            )
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7.5)
                            .background {
                                if isSelected {
                                    choice.isRunningLate ? FoodLoopColors.accentDeep : FoodLoopColors.forest
                                } else {
                                    choice.isRunningLate ? FoodLoopColors.cream.opacity(0.85) : Color.adaptive(lightHex: 0xF4F7F5, darkHex: 0x16261D)
                                }
                            }
                            .clipShape(Capsule())
                            .overlay(
                                Capsule().stroke(
                                    isSelected
                                        ? Color.clear
                                        : (choice.isRunningLate ? FoodLoopColors.accent.opacity(0.32) : FoodLoopColors.border),
                                    lineWidth: 1
                                )
                            )
                        }
                        .disabled(sendingArrivalPing != nil)
                        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.94, enableHaptic: false))
                    }
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .foodLoopCard()
    }

    private func sendArrivalPing(_ status: DinerArrivalStatus) async {
        FoodLoopHaptics.mediumTap()
        sendingArrivalPing = status
        errorMessage = nil
        do {
            let updated = try await session.dependencies.reservationRepository.sendDinerArrivalPing(
                reservationId: reservation.id,
                status: status
            )
            withAnimation(FoodLoopSpring.snappy) {
                reservation = updated
            }
            FoodLoopHaptics.successBurst()
            showToast(
                FL.t(
                    "แจ้งร้าน \(reservation.providerName) แล้ว: \(status.confirmationToastTitle)",
                    "Notified \(FL.providerName(reservation.providerName)): \(status.confirmationToastTitle)"
                )
            )
        } catch {
            FoodLoopHaptics.errorBuzz()
            errorMessage = FirebaseBootstrap.mapError(error).localizedDescription
        }
        sendingArrivalPing = nil
    }

    // MARK: - 1. Compact Status Header

    private var quickPassUtilityRow: some View {
        HStack(spacing: 10) {
            Button {
                FoodLoopHaptics.selectionTick()
                Task {
                    let granted = await notificationManager.requestPermissionIfNeeded()
                    if granted {
                        await notificationManager.schedulePickupReminders(for: reservation)
                        withAnimation(FoodLoopSpring.snappy) { reminderScheduled = true }
                        showToast(FL.t("ตั้งแจ้งเตือนก่อนหมดเวลารับ 15 นาทีแล้ว", "15-min pickup reminder set"))
                    } else {
                        showToast(FL.t("กรุณาเปิดแจ้งเตือนในการตั้งค่าเครื่อง", "Enable Notifications in Settings"))
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: reminderScheduled ? "bell.badge.fill" : "bell.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(reminderScheduled ? FoodLoopColors.leaf : FoodLoopColors.marigold)
                    Text(
                        reminderScheduled
                            ? FL.t("ตั้งเตือนแล้ว", "Alert Active")
                            : FL.t("เตือนก่อนรับ 15 นาที", "15-Min Alert")
                    )
                    .font(.caption.weight(.bold))
                    .foregroundStyle(FoodLoopColors.inkPrimary)
                    .lineLimit(1)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .background(FoodLoopColors.surface)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(reminderScheduled ? FoodLoopColors.leaf.opacity(0.45) : FoodLoopColors.border, lineWidth: 1)
                )
            }
            .buttonStyle(TactilePressButtonStyle(pressedScale: 0.96, enableHaptic: false))

            Button {
                FoodLoopHaptics.lightTap()
                showNavigationOptions = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "map.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(FoodLoopColors.forest)
                    Text(
                        travelEstimate.map { FL.t("นำทาง · \($0.walkingMinutes) นาที", "Walk · \($0.walkingMinutes) min") }
                            ?? FL.t("เปิดแผนที่นำทาง", "Directions")
                    )
                    .font(.caption.weight(.bold))
                    .foregroundStyle(FoodLoopColors.inkPrimary)
                    .lineLimit(1)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .background(FoodLoopColors.surface)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(FoodLoopColors.border, lineWidth: 1)
                )
            }
            .buttonStyle(TactilePressButtonStyle(pressedScale: 0.96, enableHaptic: false))
        }
    }

    private var compactStatusHeader: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(statusHeaderColor.opacity(0.14))
                    .frame(width: 44, height: 44)
                Circle()
                    .fill(statusHeaderColor)
                    .frame(width: 34, height: 34)
                Image(systemName: statusHeaderIcon)
                    .font(.system(size: 15, weight: .heavy))
                    .foregroundStyle(.white)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(statusHeaderTitle)
                    .font(.system(.title3, design: .rounded, weight: .heavy))
                    .foregroundStyle(FoodLoopColors.inkPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
                Text(statusHeaderSubtitle)
                    .font(.caption)
                    .foregroundStyle(FoodLoopColors.inkSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }

            Spacer(minLength: 4)

            if reservation.status == .confirmed {
                countdownCompactBadge
            }
        }
        .padding(.horizontal, 4)
    }

    private var countdownCompactBadge: some View {
        PickupWindowCountdownBadge(pickupEndAt: reservation.pickupEndAt)
    }

    // MARK: - 2. Unified Boarding-Pass QR Ticket Card

    private var boardingPassTicketCard: some View {
        VStack(spacing: 0) {
            // Signature Holographic Botanical Crown Header (Apple Wallet Collector Ticket Feel)
            HStack(spacing: 8) {
                FoodLoopBrandMark(size: 20)
                VStack(alignment: .leading, spacing: 1) {
                    Text(FL.t("บัตรรับอาหาร FoodLoop", "FoodLoop Pickup Pass"))
                        .font(.caption.weight(.heavy))
                        .foregroundStyle(.white)
                    Text(FL.t("รหัสใช้ครั้งเดียว · ยืนยันสิทธิ์หน้าร้าน", "Single-Use Verified Counter Pass"))
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(Color(hex: 0xFFE57A))
                }
                Spacer()
                HStack(spacing: 4) {
                    Image(systemName: "checkmark.shield.fill")
                        .font(.system(size: 10, weight: .bold))
                    Text(FL.t("\(reservation.quantity) ชุด", "\(reservation.quantity) \(reservation.quantity > 1 ? "sets" : "set")"))
                        .font(.caption2.weight(.heavy))
                }
                .foregroundStyle(FoodLoopColors.forestDeep)
                .padding(.horizontal, 10)
                .padding(.vertical, 4.5)
                .background(Color(hex: 0xFFE57A))
                .clipShape(Capsule())
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(
                FoodLoopColors.emeraldSignatureGradient
                    .overlay(alignment: .topTrailing) {
                        Circle()
                            .fill(FoodLoopColors.marigold.opacity(0.32))
                            .frame(width: 140, height: 140)
                            .blur(radius: 26)
                            .offset(x: 34, y: -44)
                    }
                    .clipped()
            )
            .shimmerSweep()

            // Upper Stub: Meal Summary + Slim Live Kitchen Progress Bar
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(FL.listingTitle(reservation.listingTitle))
                            .font(.headline.weight(.bold))
                            .foregroundStyle(FoodLoopColors.inkPrimary)
                            .lineLimit(2)
                        Text(FL.providerName(reservation.providerName))
                            .font(.subheadline)
                            .foregroundStyle(FoodLoopColors.inkSecondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)
                }

                // Slim, whisper-clean kitchen status progress bar
                if reservation.status == .confirmed || reservation.status == .pickedUp {
                    slimKitchenProgressStrip
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 15)
            .padding(.bottom, 14)

            // Iconic Boarding-Pass Tear Line with Side Notches
            ticketTearDivider

            // Lower Stub: Hero Offline Single-Use QR Code
            VStack(spacing: 14) {
                HStack(spacing: 8) {
                    Text(reservation.referenceCode)
                        .font(.subheadline.bold().monospaced())
                        .foregroundStyle(FoodLoopColors.inkPrimary)

                    if reservation.status == .confirmed, let token = resolvedPickupToken, !token.isEmpty {
                        HStack(spacing: 3.5) {
                            Image(systemName: "arrow.down.circle.fill")
                                .flScaledFont(size: 9.5, weight: .bold)
                            Text(FL.t("พร้อมออฟไลน์", "Offline Ready"))
                                .flScaledFont(size: 9.5, weight: .heavy)
                        }
                        .foregroundStyle(FoodLoopColors.forest)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(FoodLoopColors.mint)
                        .clipShape(Capsule())

                        if brightnessController.isBoosted {
                            Image(systemName: "sun.max.fill")
                                .flScaledFont(size: 10, weight: .bold)
                                .foregroundStyle(FoodLoopColors.accentDeep)
                                .padding(5)
                                .background(FoodLoopColors.cream)
                                .clipShape(Circle())
                                .accessibilityLabel(FL.t("ปรับความสว่างหน้าจออัตโนมัติเพื่อให้สแกนง่าย", "Screen brightness automatically boosted for QR scanning"))
                        }
                    }
                }

                if reservation.status == .confirmed {
                    if let activeToken = resolvedPickupToken, !activeToken.isEmpty {
                        LivingQRFrameView(rawToken: activeToken, size: isQRZoomed ? 236 : 194)
                            .onTapGesture {
                                FoodLoopHaptics.lightTap()
                                withAnimation(FoodLoopSpring.bouncy) {
                                    isQRZoomed.toggle()
                                }
                            }
                            .accessibilityElement(children: .ignore)
                            .accessibilityAddTraits(.isButton)
                            .accessibilityLabel(
                                FL.t(
                                    "คิวอาร์โค้ดรับอาหารแบบใช้ครั้งเดียว หมายเลข \(reservation.referenceCode) พร้อมใช้ออฟไลน์",
                                    "Single-use offline pickup QR code for booking \(reservation.referenceCode)"
                                )
                            )
                            .accessibilityHint(
                                isQRZoomed
                                    ? FL.t("แตะสองครั้งเพื่อย่อขนาดคิวอาร์โค้ด", "Double tap to shrink QR code")
                                    : FL.t("แตะสองครั้งเพื่อขยายขนาดคิวอาร์โค้ด", "Double tap to enlarge QR code")
                            )

                        Text(
                            isQRZoomed
                                ? FL.t("แตะเพื่อย่อ · ไม่เปิดเผยข้อมูลส่วนตัว", "Tap to shrink · Zero-PII single-use pass")
                                : FL.t("แตะ QR เพื่อขยาย · แสดงให้พนักงานสแกนที่หน้าร้าน", "Tap QR to enlarge · Staff scans at pickup counter")
                        )
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                        .multilineTextAlignment(.center)

                        // Warm Eco Celebration Footer Ribbon inside Ticket
                        HStack(spacing: 6) {
                            Image(systemName: "leaf.fill")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(FoodLoopColors.leaf)
                            Text(
                                FL.t(
                                    "มื้อนี้ช่วยลดคาร์บอนประมาณ \(FoodLoopImpactMath.shortCO2eBadge(forMeals: reservation.quantity)) · ขอบคุณที่ร่วมลดอาหารเหลือ!",
                                    "Est. \(FoodLoopImpactMath.shortCO2eBadge(forMeals: reservation.quantity)) saved · Thank you!"
                                )
                            )
                            .flSingleLineMeta(size: 10.5, weight: .semibold, minScale: 0.78)
                            .foregroundStyle(FoodLoopColors.forest)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .frame(maxWidth: .infinity)
                        .background(FoodLoopColors.mint.opacity(0.75))
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                    } else {
                        VStack(spacing: 8) {
                            Image(systemName: "qrcode")
                                .flScaledFont(size: 52)
                                .foregroundStyle(FoodLoopColors.forest)
                            Text(FL.t("แจ้งรหัส \(reservation.referenceCode) แก่พนักงานหน้าร้าน", "Show code \(reservation.referenceCode) to store staff"))
                                .font(.caption)
                                .foregroundStyle(FoodLoopColors.inkSecondary)
                                .multilineTextAlignment(.center)
                        }
                        .padding(20)
                        .frame(maxWidth: .infinity)
                        .background(FoodLoopColors.canvas)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                    }
                } else {
                    FoodLoopBadge(badgeForStatus(reservation.status))
                        .padding(.vertical, 10)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 20)
        }
        .frame(maxWidth: .infinity)
        .background(FoodLoopColors.surface)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(FoodLoopColors.forest.opacity(0.18), lineWidth: 1.2)
        )
        .shadow(color: FoodLoopColors.forestDeep.opacity(0.14), radius: 20, y: 10)
    }

    private var slimKitchenProgressStrip: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                PulsingLiveDot(
                    color: currentStage == .handedOver ? FoodLoopColors.forest : FoodLoopColors.leaf,
                    size: 7
                )
                .frame(width: 11, height: 11)

                Text(FL.prepStageTitle(currentStage))
                    .font(.caption.weight(.bold))
                    .foregroundStyle(FoodLoopColors.forest)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)

                Spacer(minLength: 4)

                Text(FL.t("รับได้ถึง \(BangkokDateFormatter.timeString(reservation.pickupEndAt)) น.", "By \(FL.timeString(reservation.pickupEndAt))"))
                    .flScaledFont(size: 10.5, weight: .semibold)
                    .foregroundStyle(FoodLoopColors.inkSecondary)
            }

            // 5-segment sleek horizontal progress track
            HStack(spacing: 5) {
                ForEach(FoodPreparationStage.allCases) { step in
                    Capsule()
                        .fill(
                            step.rawValue <= currentStage.rawValue
                                ? FoodLoopColors.forest
                                : FoodLoopColors.border.opacity(0.75)
                        )
                        .frame(height: 4.5)
                        .frame(maxWidth: .infinity)
                }
            }
            .animation(FoodLoopSpring.snappy, value: currentStage)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Color.adaptive(lightHex: 0xF5FAF7, darkHex: 0x16261D))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var ticketTearDivider: some View {
        HStack(spacing: 0) {
            Circle()
                .fill(FoodLoopColors.canvas)
                .frame(width: 18, height: 18)
                .offset(x: -9)

            Rectangle()
                .fill(Color.clear)
                .frame(height: 1)
                .overlay(
                    TicketDashedLine()
                        .stroke(FoodLoopColors.border, style: StrokeStyle(lineWidth: 1.2, dash: [5, 4]))
                )

            Circle()
                .fill(FoodLoopColors.canvas)
                .frame(width: 18, height: 18)
                .offset(x: 9)
        }
        .frame(height: 18)
    }

    // MARK: - 3. Single Focused Store Pickup & Payment Card

    private var pickupLocationAndPaymentCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Address & Pickup Point + Quiet Copy Icon
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "mappin.circle.fill")
                    .font(.title3)
                    .foregroundStyle(FoodLoopColors.forest)
                    .padding(.top, 1)

                VStack(alignment: .leading, spacing: 3) {
                    Text(FL.providerName(reservation.providerName))
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                    Text(reservation.pickupAddress)
                        .font(.caption)
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if !reservation.pickupInstructions.isEmpty {
                        Text(FL.t("จุดรับ: \(reservation.pickupInstructions)", "Pickup point: \(reservation.pickupInstructions)"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(FoodLoopColors.forest)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Button {
                    UIPasteboard.general.string = "\(FL.providerName(reservation.providerName)) \(reservation.pickupAddress)"
                    FoodLoopHaptics.successBurst()
                    FoodLoopSpeechAccessibilityManager.announce(FL.t("คัดลอกที่อยู่ร้านค้าแล้ว", "Store address copied"))
                    copiedAddress = true
                    showToast(FL.t("คัดลอกที่อยู่ร้านค้าแล้ว", "Store address copied"))
                    Task {
                        try? await Task.sleep(for: .seconds(2.0))
                        copiedAddress = false
                    }
                } label: {
                    Image(systemName: copiedAddress ? "checkmark" : "doc.on.doc")
                        .font(.caption.bold())
                        .foregroundStyle(FoodLoopColors.forest)
                        .frame(width: 34, height: 34)
                        .background(FoodLoopColors.mint.opacity(0.85))
                        .clipShape(Circle())
                }
                .buttonStyle(TactilePressButtonStyle(pressedScale: 0.92, enableHaptic: false))
                .accessibilityLabel(FL.t("คัดลอกที่อยู่ร้านค้า", "Copy store address"))
            }

            // Single Primary Action: Navigate to Store
            if reservation.status == .confirmed {
                Button {
                    FoodLoopHaptics.mediumTap()
                    showNavigationOptions = true
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "location.north.fill")
                            .font(.caption.bold())
                        Text(
                            travelEstimate.map {
                                FL.t("นำทางไปหน้าร้าน · \($0.primaryETAText)", "Directions to Store · \($0.localizedPrimaryETAText)")
                            } ?? FL.t("นำทางไปหน้าร้าน", "Directions to Store")
                        )
                        .font(.subheadline.weight(.bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(
                        LinearGradient(
                            colors: [FoodLoopColors.forest, FoodLoopColors.leaf],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .clipShape(Capsule())
                }
                .buttonStyle(TactilePressButtonStyle(pressedScale: 0.97, enableHaptic: false))
                .accessibilityLabel(FL.t("เปิดแผนที่นำทางไปรับอาหารที่ร้าน", "Open maps directions to pickup store"))
            }

            // Clean Payment / Free Meal Summary Row
            paymentStatusRow
        }
        .padding(16)
        .background(FoodLoopColors.surface)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(FoodLoopColors.border.opacity(0.9), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.04), radius: 10, y: 4)
    }

    @ViewBuilder
    private var paymentStatusRow: some View {
        if let paymentTx = paymentManager.transaction(forReservationId: reservation.id) {
            Button {
                FoodLoopHaptics.lightTap()
                receiptToShow = paymentTx
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: paymentTx.status == .refunded ? "arrow.uturn.backward.circle.fill" : "checkmark.seal.fill")
                        .foregroundStyle(paymentTx.status == .refunded ? FoodLoopColors.accentDeep : Color.adaptive(lightHex: 0x113566, darkHex: 0x7CC5FF))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(
                            paymentTx.status == .refunded
                                ? FL.t(
                                    "คืนเงินพร้อมเพย์แล้ว \(THBFormatter.format(satang: paymentTx.amountSatang))",
                                    "PromptPay Refunded: \(THBFormatter.format(satang: paymentTx.amountSatang))"
                                )
                                : FL.t(
                                    "ชำระผ่านพร้อมเพย์แล้ว \(THBFormatter.format(satang: paymentTx.amountSatang))",
                                    "Paid via PromptPay: \(THBFormatter.format(satang: paymentTx.amountSatang))"
                                )
                        )
                        .font(.caption.weight(.bold))
                        .foregroundStyle(paymentTx.status == .refunded ? FoodLoopColors.accentDeep : Color.adaptive(lightHex: 0x113566, darkHex: 0x7CC5FF))
                        Text(FL.t("ดูใบเสร็จรับเงิน", "View payment receipt"))
                            .font(.caption2)
                            .foregroundStyle(FoodLoopColors.inkSecondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption2.bold())
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(paymentTx.status == .refunded ? FoodLoopColors.cream : Color.adaptive(lightHex: 0xEDF4FC, darkHex: 0x16293D))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.plain)
        } else if reservation.priceMode == .discounted {
            HStack(spacing: 8) {
                Image(systemName: "banknote.fill")
                    .foregroundStyle(FoodLoopColors.accentDeep)
                Text(
                    FL.t(
                        "ชำระกับร้าน ณ จุดรับ: \(THBFormatter.format(satang: reservation.amountDueSatang))",
                        "Pay at counter: \(THBFormatter.format(satang: reservation.amountDueSatang))"
                    )
                )
                .font(.caption.weight(.semibold))
                .foregroundStyle(FoodLoopColors.accentDeep)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(FoodLoopColors.cream)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        } else {
            HStack(spacing: 8) {
                Image(systemName: "gift.fill")
                    .foregroundStyle(FoodLoopColors.forest)
                Text(FL.t("อาหารแจกฟรี · ไม่มีการชำระเงิน", "Free surplus meal · No payment needed"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(FoodLoopColors.forest)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(FoodLoopColors.mint.opacity(0.75))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    // MARK: - Top-Right Overflow Menu (Optional Secondary Controls)

    private var passOptionsMenu: some View {
        let isReminderOn = notificationManager.hasActiveReminder(forReservationId: reservation.id)
        let isLiveActivityOn = liveActivityManager.isTracking(reservationId: reservation.id)
        let shareMessage = FL.t(
            "ฉันเพิ่งจองอาหารผ่าน FoodLoop เพื่อช่วยลดอาหารเหลือทิ้งในกรุงเทพฯ 🌿",
            "I just rescued a surplus meal on FoodLoop to help reduce food waste in Bangkok! 🌿"
        )

        return Menu {
            if reservation.status == .confirmed {
                Button {
                    Task {
                        if isReminderOn {
                            notificationManager.cancelReminders(forReservationId: reservation.id)
                            showToast(FL.t("ปิดการแจ้งเตือนแล้ว", "Pickup reminder turned off"))
                        } else {
                            let summary = await notificationManager.schedulePickupReminders(
                                for: reservation,
                                requestPermission: true
                            )
                            showToast(
                                summary.authorizationGranted
                                    ? FL.t("เปิดแจ้งเตือนก่อนปิดรับ 15 นาทีแล้ว", "15-min pickup reminder enabled")
                                    : (notificationManager.lastStatusNote ?? FL.t("บันทึกการแจ้งเตือนแล้ว", "Reminder saved"))
                            )
                        }
                    }
                } label: {
                    Label(
                        isReminderOn
                            ? FL.t("ปิดแจ้งเตือนรับอาหาร", "Turn Off Pickup Reminder")
                            : FL.t("ตั้งเตือนก่อนปิดรับ 15 นาที", "Remind 15 Min Before Cutoff"),
                        systemImage: isReminderOn ? "bell.slash" : "bell.badge"
                    )
                }

                Button {
                    Task {
                        if isLiveActivityOn {
                            await liveActivityManager.endActivity(
                                forReservationId: reservation.id,
                                finalStatus: .cancelled,
                                immediate: true
                            )
                            showToast(FL.t("ปิดการแสดงบนหน้าจอล็อกแล้ว", "Lock Screen Live Activity off"))
                        } else {
                            _ = await liveActivityManager.startOrUpdate(
                                for: reservation,
                                stage: currentStage,
                                etaMinutes: travelEstimate?.walkingMinutes
                            )
                            showToast(FL.t("เปิดติดตามบนหน้าจอล็อกและ Dynamic Island แล้ว", "Live Activity pinned to Dynamic Island"))
                        }
                    }
                } label: {
                    Label(
                        isLiveActivityOn
                            ? FL.t("ปิดติดตามบน Dynamic Island", "Hide from Dynamic Island")
                            : FL.t("แสดงบนหน้าจอล็อก & Dynamic Island", "Show on Dynamic Island"),
                        systemImage: isLiveActivityOn ? "platter.filled.top.iphone" : "platter.top.iphone"
                    )
                }
            }

            ShareLink(item: shareMessage) {
                Label(FL.t("แชร์ให้เพื่อน", "Share with Friends"), systemImage: "square.and.arrow.up")
            }

            if reservation.status == .confirmed || reservation.status == .pickedUp {
                Divider()
                Button {
                    showSimulationSheet = true
                } label: {
                    Label(FL.t("ดูขั้นตอนเตรียมและส่งมอบ", "View Prep & Handover Steps"), systemImage: "list.bullet.clipboard")
                }
            }

            if reservation.status == .confirmed && session.canUseInstantRoleQuickSwitch {
                Button {
                    Task {
                        dismiss()
                        await session.quickSwitchWorkspace(to: .provider)
                    }
                } label: {
                    Label(FL.t("สลับไปโหมดร้านค้าเพื่อสแกน QR", "Switch to Merchant Scanner"), systemImage: "storefront")
                }
            }
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(FoodLoopColors.forest)
        }
        .accessibilityLabel(FL.t("ตัวเลือกเพิ่มเติมสำหรับบัตรรับอาหาร", "More pickup pass options"))
    }

    // MARK: - Helpers

    private func showToast(_ message: String) {
        transientToast = message
        Task {
            try? await Task.sleep(for: .seconds(2.4))
            if transientToast == message {
                transientToast = nil
            }
        }
    }

    private func performCancellation() async {
        isCancelling = true
        errorMessage = nil
        defer { isCancelling = false }

        do {
            let reasonText = FL.t("ติดธุระไม่สามารถไปรับได้", "Unable to make it for pickup")
            reservation = try await session.dependencies.reservationRepository.cancelReservation(
                id: reservation.id,
                reason: reasonText,
                requestId: UUID().uuidString
            )
            offlineCache.remove(reservationId: reservation.id)
            notificationManager.cancelReminders(forReservationId: reservation.id)
            await PickupLiveActivityManager.shared.endActivity(
                forReservationId: reservation.id,
                finalStatus: .cancelled,
                immediate: true
            )
            if reservation.stockReturned {
                _ = paymentManager.processAutoRefund(
                    forReservationId: reservation.id,
                    reason: FL.t(
                        "ยกเลิกการจองก่อนเวลาเริ่มรับอาหาร (คืนเงินพร้อมเพย์อัตโนมัติ)",
                        "Cancelled before pickup started (PromptPay auto-refund)"
                    )
                )
            }
        } catch {
            errorMessage = FirebaseBootstrap.mapError(error).localizedDescription
        }
    }

    private var statusHeaderColor: Color {
        switch reservation.status {
        case .confirmed: return FoodLoopColors.leaf
        case .pickedUp: return FoodLoopColors.forest
        case .cancelledBySeeker, .cancelledByProvider: return FoodLoopColors.danger
        case .expired, .noShow: return FoodLoopColors.mutedInk
        }
    }

    private var statusHeaderIcon: String {
        switch reservation.status {
        case .confirmed: return "checkmark"
        case .pickedUp: return "checkmark.seal.fill"
        case .cancelledBySeeker, .cancelledByProvider: return "xmark"
        case .expired, .noShow: return "clock.badge.xmark"
        }
    }

    private var statusHeaderTitle: String {
        switch reservation.status {
        case .confirmed: return FL.t("จองสำเร็จ!", "Booking Confirmed")
        case .pickedUp: return FL.t("รับอาหารแล้ว", "Meal Picked Up")
        case .cancelledBySeeker, .cancelledByProvider: return FL.t("ยกเลิกการจองแล้ว", "Cancelled")
        case .expired, .noShow: return FL.t("หมดเวลารับอาหาร", "Window Expired")
        }
    }

    private var statusHeaderSubtitle: String {
        switch reservation.status {
        case .confirmed: return FL.t("แสดง QR นี้ที่หน้าร้าน", "Show this QR at counter")
        case .pickedUp: return FL.t("ขอบคุณที่ช่วยลดอาหารเหลือทิ้ง", "Thanks for rescuing food")
        case .cancelledBySeeker, .cancelledByProvider: return reservation.cancellationReason ?? FL.t("รายการนี้ถูกยกเลิกแล้ว", "Booking cancelled")
        case .expired, .noShow: return FL.t("เลยช่วงเวลารับอาหารแล้ว", "Pickup window ended")
        }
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

/// Isolated 1-second leaf countdown badge powered by `TimelineView` so ticking seconds
/// never re-renders the root `PickupPassView`, QR pass, or travel estimates.
private struct PickupWindowCountdownBadge: View {
    let pickupEndAt: Date

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let current = context.date
            let isExpiredNow = pickupEndAt <= current
            VStack(alignment: .trailing, spacing: 1) {
                Text(isExpiredNow ? FL.t("สถานะ", "Window") : FL.t("เหลือเวลา", "Time left"))
                    .flScaledFont(size: 9.5, weight: .semibold)
                    .foregroundStyle(FoodLoopColors.accentDeep.opacity(0.85))
                Text(BangkokDateFormatter.remainingCountdownString(until: pickupEndAt, now: current))
                    .font(.caption.bold().monospacedDigit())
                    .foregroundStyle(FoodLoopColors.accentDeep)
                    .contentTransition(.numericText())
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(FoodLoopColors.cream)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(FoodLoopColors.accent.opacity(0.25), lineWidth: 1)
            )
            .fixedSize()
        }
    }
}

private struct TicketDashedLine: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return path
    }
}
