import Observation
import PhotosUI
import SwiftUI
import UIKit

// MARK: - Operational Preparation Stage Store (Shared Live State Across Seeker & Merchant)

public struct PreparationStepLog: Identifiable, Hashable, Sendable {
    public let id: String
    public let stage: FoodPreparationStage
    public let timestamp: Date
    public let noteTh: String

    public init(
        id: String = UUID().uuidString,
        stage: FoodPreparationStage,
        timestamp: Date = Date(),
        noteTh: String
    ) {
        self.id = id
        self.stage = stage
        self.timestamp = timestamp
        self.noteTh = noteTh
    }
}

/// Shared `@MainActor` live order progress store synchronizing Seeker screens, Merchant KDS,
/// Vision OCR Step 3 safety audit records, and iOS Dynamic Island / Lock Screen Live Activities.
@MainActor
@Observable
public final class FoodPreparationSimulationStore {
    public struct BatchStageEntry: Equatable, Hashable, Sendable {
        public let reservationId: String
        public let previousStage: FoodPreparationStage

        public init(reservationId: String, previousStage: FoodPreparationStage) {
            self.reservationId = reservationId
            self.previousStage = previousStage
        }
    }

    public struct BatchStageSnapshot: Equatable, Hashable, Sendable {
        public let id: String
        public let entries: [BatchStageEntry]
        public let createdAt: Date

        public init(
            id: String = UUID().uuidString,
            entries: [BatchStageEntry],
            createdAt: Date = Date()
        ) {
            self.id = id
            self.entries = entries
            self.createdAt = createdAt
        }
    }

    public static let shared = FoodPreparationSimulationStore()

    private var stagesByReservationId: [String: FoodPreparationStage] = [
        "res_demo_001": .preparingInKitchen,
        "res_demo_kds_002": .preparingInKitchen,
        "res_demo_kds_003": .orderReceived,
        "res_demo_kds_004": .safetyCheckedAndPacked
    ]
    private var lastSyncedServerStageById: [String: FoodPreparationStage] = [:]
    private var logsByReservationId: [String: [PreparationStepLog]] = [:]
    private var safetyChecksByReservationId: [String: FoodSafetyVisionScanResult] = [:]

    public init() {}

    /// Synchronizes authoritative `preparationStage` updates streamed from Firestore/backend
    /// into the local observable store & Live Activity without fighting local merchant undo actions.
    public func syncFromServer(_ reservation: Reservation) {
        let resolvedServerStage: FoodPreparationStage? = {
            if reservation.status == .pickedUp {
                return .handedOver
            }
            return reservation.preparationStage
        }()
        guard let serverStage = resolvedServerStage else { return }
        guard lastSyncedServerStageById[reservation.id] != serverStage else { return }
        lastSyncedServerStageById[reservation.id] = serverStage
        if stagesByReservationId[reservation.id] != serverStage {
            setStage(serverStage, for: reservation.id)
        }
    }

    public func syncFromServer(_ reservations: [Reservation]) {
        for reservation in reservations {
            syncFromServer(reservation)
        }
    }

    public func stage(for reservation: Reservation) -> FoodPreparationStage {
        if reservation.status == .pickedUp {
            return .handedOver
        }
        if let local = stagesByReservationId[reservation.id] {
            return local
        }
        if let remote = reservation.preparationStage {
            return remote
        }
        return .orderReceived
    }

    public func safetyCheck(for reservationId: String) -> FoodSafetyVisionScanResult? {
        safetyChecksByReservationId[reservationId]
    }

    /// Stores a Step 3 Vision OCR temperature & packaging-seal check result for an order.
    /// If the check passes and the order is still in an earlier stage, automatically promotes
    /// it to `.safetyCheckedAndPacked` with the real OCR-measured temperature logged.
    public func recordSafetyCheck(
        _ result: FoodSafetyVisionScanResult,
        for reservationId: String,
        advanceToSafetyStageIfEarlier: Bool = true
    ) {
        safetyChecksByReservationId[reservationId] = result
        guard result.overallPassed else { return }

        let tempText = result.formattedTemperature ?? ""
        let auditNote = tempText.isEmpty
            ? "Vision OCR safety & tamper-seal verified"
            : "Vision OCR verified · \(tempText) · Seal intact"

        let currentStage = stagesByReservationId[reservationId] ?? .orderReceived
        if advanceToSafetyStageIfEarlier && currentStage.rawValue < FoodPreparationStage.safetyCheckedAndPacked.rawValue {
            setStage(.safetyCheckedAndPacked, for: reservationId, note: auditNote)
        } else {
            var currentLogs = logsByReservationId[reservationId] ?? []
            currentLogs.removeAll(where: { $0.stage == .safetyCheckedAndPacked })
            currentLogs.append(
                PreparationStepLog(
                    stage: .safetyCheckedAndPacked,
                    timestamp: result.scannedAt,
                    noteTh: auditNote
                )
            )
            currentLogs.sort { $0.stage.rawValue < $1.stage.rawValue }
            logsByReservationId[reservationId] = currentLogs
        }
    }

    public func logs(for reservation: Reservation) -> [PreparationStepLog] {
        if let existing = logsByReservationId[reservation.id], !existing.isEmpty {
            return existing
        }
        let current = stage(for: reservation)
        return FoodPreparationStage.allCases
            .filter { $0.rawValue <= current.rawValue }
            .map { st in
                PreparationStepLog(
                    id: "\(reservation.id)_seed_\(st.rawValue)",
                    stage: st,
                    timestamp: reservation.createdAt.addingTimeInterval(Double(st.rawValue) * 180),
                    noteTh: FL.prepStageTitle(st)
                )
            }
    }

    public func setStage(_ stage: FoodPreparationStage, for reservationId: String, note: String? = nil) {
        stagesByReservationId[reservationId] = stage
        var currentLogs = logsByReservationId[reservationId] ?? []
        currentLogs.removeAll(where: { $0.stage.rawValue >= stage.rawValue })
        currentLogs.append(
            PreparationStepLog(
                stage: stage,
                timestamp: Date(),
                noteTh: note ?? FL.prepStageTitle(stage)
            )
        )
        logsByReservationId[reservationId] = currentLogs
        if stage == .handedOver {
            PickupNotificationManager.shared.cancelReminders(forReservationId: reservationId)
        }
        Task { @MainActor in
            await PickupLiveActivityManager.shared.syncStage(stage, for: reservationId)
        }
    }

    @discardableResult
    public func advanceStage(for reservation: Reservation) -> FoodPreparationStage {
        let current = stage(for: reservation)
        guard let next = current.nextStage else { return current }
        setStage(next, for: reservation.id)
        return next
    }

    /// Restores every order recorded in a batch advancement snapshot back to its previous stage.
    @discardableResult
    public func restoreBatchSnapshot(_ snapshot: BatchStageSnapshot) -> Int {
        for entry in snapshot.entries {
            setStage(entry.previousStage, for: entry.reservationId)
        }
        return snapshot.entries.count
    }

    public func reset(reservationId: String) {
        stagesByReservationId[reservationId] = .orderReceived
        safetyChecksByReservationId.removeValue(forKey: reservationId)
        logsByReservationId[reservationId] = [
            PreparationStepLog(stage: .orderReceived, timestamp: Date(), noteTh: FL.prepStageTitle(.orderReceived))
        ]
    }
}

public enum SimulationPerspective: String, CaseIterable, Identifiable, Sendable {
    case seeker
    case merchant

    public var id: String { rawValue }

    @MainActor
    public var localizedTitle: String {
        switch self {
        case .seeker: return FL.t("ผู้รับอาหาร", "Diner")
        case .merchant: return FL.t("ร้านค้า", "Merchant")
        }
    }
}

// MARK: - Inline Live Preparation Tracker Card (Compact Reusable Component)

public struct LivePreparationTrackerCard: View {
    let reservation: Reservation
    let onOpenSimulation: () -> Void

    @State private var simStore = FoodPreparationSimulationStore.shared

    public init(reservation: Reservation, onOpenSimulation: @escaping () -> Void) {
        self.reservation = reservation
        self.onOpenSimulation = onOpenSimulation
    }

    private var currentStage: FoodPreparationStage {
        simStore.stage(for: reservation)
    }

    private func microLabel(for step: FoodPreparationStage) -> String {
        switch step {
        case .orderReceived: return FL.t("รับจอง", "Order")
        case .preparingInKitchen: return FL.t("เตรียม", "Prep")
        case .safetyCheckedAndPacked: return FL.t("ตรวจ", "Safety")
        case .readyAtCounter: return FL.t("พร้อมรับ", "Ready")
        case .handedOver: return FL.t("รับแล้ว", "Done")
        }
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    PulsingLiveDot(color: currentStage == .handedOver ? FoodLoopColors.forest : FoodLoopColors.leaf, size: 7)
                        .frame(width: 12, height: 12)
                    Text(FL.t("สถานะคำสั่งจอง", "Live Order Status"))
                        .font(.caption.weight(.heavy))
                        .foregroundStyle(FoodLoopColors.forest)
                }

                Spacer()

                Text(FL.prepStageBadge(currentStage))
                    .flScaledFont(size: 10.5, weight: .bold)
                    .foregroundStyle(currentStage == .readyAtCounter || currentStage == .handedOver ? .white : FoodLoopColors.forest)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(currentStage == .readyAtCounter || currentStage == .handedOver ? FoodLoopColors.forest : FoodLoopColors.mint)
                    .clipShape(Capsule())
            }

            HStack(alignment: .top, spacing: 0) {
                ForEach(FoodPreparationStage.allCases) { step in
                    let isReached = step.rawValue <= currentStage.rawValue
                    let isCurrent = step == currentStage
                    VStack(spacing: 5) {
                        ZStack {
                            Circle()
                                .fill(isReached ? FoodLoopColors.forest : FoodLoopColors.canvas)
                                .frame(width: isCurrent ? 30 : 24, height: isCurrent ? 30 : 24)
                                .overlay(
                                    Circle()
                                        .stroke(isCurrent ? FoodLoopColors.leaf.opacity(0.45) : FoodLoopColors.border, lineWidth: isCurrent ? 3 : 1)
                                )
                            Image(systemName: step.systemImage)
                                .flScaledFont(size: isCurrent ? 12 : 10, weight: .bold)
                                .foregroundStyle(isReached ? .white : FoodLoopColors.mutedInk)
                        }
                        .frame(height: 30)

                        Text(microLabel(for: step))
                            .flScaledFont(size: 9.5, weight: isCurrent ? .bold : .medium)
                            .foregroundStyle(isCurrent ? FoodLoopColors.forest : FoodLoopColors.inkSecondary)
                            .lineLimit(1)
                    }
                    .frame(minWidth: 38)

                    if step.rawValue < FoodPreparationStage.handedOver.rawValue {
                        Rectangle()
                            .fill(step.rawValue < currentStage.rawValue ? FoodLoopColors.leaf : FoodLoopColors.border)
                            .frame(height: 2.5)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 14)
                    }
                }
            }
            .animation(FoodLoopSpring.snappy, value: currentStage)

            Button {
                FoodLoopHaptics.mediumTap()
                onOpenSimulation()
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.subheadline.bold())
                    Text(FL.t("ติดตามรายละเอียดสถานะคำสั่งจอง", "Track Live Order Progress"))
                        .font(.caption.weight(.bold))
                        .lineLimit(1)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption2.bold())
                }
                .foregroundStyle(FoodLoopColors.forest)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(FoodLoopColors.mint.opacity(0.85))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(TactilePressButtonStyle(pressedScale: 0.97, enableHaptic: false))
        }
        .padding(16)
        .background(FoodLoopColors.surface)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(FoodLoopColors.border, lineWidth: 1))
        .shadow(color: FoodLoopColors.forest.opacity(0.06), radius: 10, y: 4)
    }
}

// MARK: - Redesigned Realistic Live Order Status & Handover Sheet (GrabFood / Apple Pickup Aesthetic)

public struct FoodHandoverSimulationSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let reservation: Reservation
    let rawPickupToken: String?
    let fallbackStorageMethod: StorageMethod
    let initialPerspective: SimulationPerspective
    let listingRepository: (any ListingRepository)?
    let userCoordinate: GeoCoordinate?
    let fallbackZoneId: String?
    let onCommitRealHandover: (() async -> PickupVerificationResult?)?
    let onReleaseReservation: (() async -> Reservation?)?

    @State private var simStore = FoodPreparationSimulationStore.shared
    @State private var engagement = DinerEngagementStore.shared
    @State private var paymentManager = PromptPayPaymentManager.shared
    @State private var speechManager = FoodLoopSpeechAccessibilityManager.shared
    @State private var pendingRatingStars: Int = 5
    @State private var pendingRatingTags: Set<StoreRatingTag> = [.fresh]
    @State private var loadedListing: FoodListing?
    @State private var perspective: SimulationPerspective
    @State private var stage: FoodPreparationStage
    @State private var now = Date()
    @State private var isAutoPlaying: Bool = false
    @State private var autoPlayTask: Task<Void, Never>?
    @State private var isCommittingHandover: Bool = false
    @State private var committedResult: PickupVerificationResult?
    @State private var showNavigationOptions = false
    @State private var showReleaseConfirm = false
    @State private var isReleasingReservation = false
    @State private var releasedReservation: Reservation?
    @State private var isScanningSafetyVision = false
    @State private var safetyPhotoPickerItem: PhotosPickerItem?
    @State private var lastScannedSafetyImage: UIImage?
    @State private var liveSafetyResult: FoodSafetyVisionScanResult?

    public init(
        reservation: Reservation,
        rawPickupToken: String? = nil,
        storageMethod: StorageMethod = .hotAbove63C,
        perspective: SimulationPerspective = .seeker,
        listing: FoodListing? = nil,
        listingRepository: (any ListingRepository)? = nil,
        userCoordinate: GeoCoordinate? = nil,
        fallbackZoneId: String? = nil,
        onCommitRealHandover: (() async -> PickupVerificationResult?)? = nil,
        onReleaseReservation: (() async -> Reservation?)? = nil
    ) {
        self.reservation = reservation
        self.rawPickupToken = rawPickupToken
        self.fallbackStorageMethod = storageMethod
        self.initialPerspective = perspective
        self.listingRepository = listingRepository
        self.userCoordinate = userCoordinate
        self.fallbackZoneId = fallbackZoneId
        self.onCommitRealHandover = onCommitRealHandover
        self.onReleaseReservation = onReleaseReservation
        _loadedListing = State(initialValue: listing)
        _perspective = State(initialValue: perspective)
        _stage = State(initialValue: FoodPreparationSimulationStore.shared.stage(for: reservation))
    }

    private var targetCoordinate: GeoCoordinate {
        if let coord = loadedListing?.coordinate { return coord }
        if let cached = OfflinePickupPassCache.shared.cachedPass(forReservationId: reservation.id)?.coordinate {
            return cached
        }
        if let zoneId = loadedListing?.zoneId ?? fallbackZoneId,
           let zone = PilotCity.bangkok.zones.first(where: { $0.id == zoneId })
        {
            return GeoCoordinate(latitude: zone.latitude, longitude: zone.longitude)
        }
        return GeoCoordinate(latitude: 13.7336, longitude: 100.5285)
    }

    private var travelEstimate: PickupTravelEstimate? {
        let fallbackZone = PilotCity.bangkok.zones.first(where: { $0.id == fallbackZoneId })
            ?? PilotCity.bangkok.zones.first(where: { $0.id == "pathumwan" })
        return PickupNavigationService.estimate(
            from: userCoordinate,
            fallbackZone: fallbackZone,
            to: targetCoordinate
        )
    }

    private var effectiveReservationForTiming: Reservation {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--preview-late-risk") {
            return Reservation(
                id: reservation.id,
                referenceCode: reservation.referenceCode,
                listingId: reservation.listingId,
                listingTitle: reservation.listingTitle,
                providerId: reservation.providerId,
                providerOwnerUid: reservation.providerOwnerUid,
                providerName: reservation.providerName,
                pickupAddress: reservation.pickupAddress,
                pickupInstructions: reservation.pickupInstructions,
                seekerUid: reservation.seekerUid,
                quantity: reservation.quantity,
                status: .confirmed,
                priceMode: reservation.priceMode,
                amountDueSatang: reservation.amountDueSatang,
                pickupStartAt: now.addingTimeInterval(-25 * 60),
                pickupEndAt: now.addingTimeInterval(11 * 60),
                requestId: reservation.requestId,
                cancellationReason: nil,
                stockReturned: false,
                createdAt: reservation.createdAt,
                pickedUpAt: nil
            )
        }
        #endif
        return reservation
    }

    private var leaveNowPlan: SmartLeaveNowPlan {
        SmartPickupAssistantEngine.makeLeaveNowPlan(
            reservation: effectiveReservationForTiming,
            stage: stage,
            travelEstimate: travelEstimate,
            now: now
        )
    }

    private var dishCareGuide: DishStorageAndReheatGuide {
        SmartPickupAssistantEngine.makeDishCareGuide(
            listingTitle: reservation.listingTitle,
            category: effectiveCategory,
            storageMethod: effectiveStorageMethod,
            preparedAt: effectivePreparedAt,
            allergenUnknown: loadedListing?.allergenUnknown ?? false
        )
    }

    private var careSpeechId: String { "care-\(reservation.id)" }

    private var effectiveStorageMethod: StorageMethod {
        loadedListing?.storageMethod ?? fallbackStorageMethod
    }

    private var effectiveCategory: FoodCategory {
        loadedListing?.category ?? inferredFoodAsset.category
    }

    private var effectiveImagePath: String {
        loadedListing?.primaryImagePath ?? inferredFoodAsset.imagePath
    }

    private var effectivePreparedAt: Date {
        loadedListing?.preparedAt ?? reservation.createdAt.addingTimeInterval(-35 * 60)
    }

    private var linkedPayment: PromptPayTransaction? {
        paymentManager.transaction(forReservationId: reservation.id)
    }

    private var inferredFoodAsset: (category: FoodCategory, imagePath: String) {
        let t = reservation.listingTitle.lowercased()
        if t.contains("มะม่วง") || t.contains("mango") { return (.bakery, "demo/mango.jpg") }
        if t.contains("กะเพรา") || t.contains("krapow") { return (.cookedMeal, "demo/krapow.jpg") }
        if t.contains("ข้าวมันไก่") { return (.cookedMeal, "demo/khaomangai.jpg") }
        if t.contains("ผัดไทย") { return (.cookedMeal, "demo/padthai.jpg") }
        if t.contains("ชาไทย") { return (.beverage, "demo/thaitea.jpg") }
        if t.contains("มัทฉะ") { return (.beverage, "demo/matcha.jpg") }
        if t.contains("กาแฟ") || t.contains("ลาเต้") { return (.beverage, "demo/coffee.jpg") }
        if t.contains("ครัวซองต์") { return (.bakery, "demo/croissant.jpg") }
        if t.contains("เค้ก") { return (.bakery, "demo/cake.jpg") }
        if t.contains("เบนโตะ") || t.contains("คัตสึ") { return (.cookedMeal, "demo/bento.jpg") }
        if t.contains("สลัด") { return (.freshProduce, "demo/salad.jpg") }
        if t.contains("ผลไม้") { return (.freshProduce, "demo/fruitbox.jpg") }
        if t.contains("แกงเขียวหวาน") { return (.cookedMeal, "demo/greencurry.jpg") }
        if t.contains("ผัดซีอิ๊ว") || t.contains("เส้น") { return (.cookedMeal, "demo/noodle.jpg") }
        if t.contains("แซนด์วิช") { return (.bakery, "demo/sandwich.jpg") }
        return (.mixedBox, "demo/bakerybox.jpg")
    }

    private var effectiveSafetyResult: FoodSafetyVisionScanResult? {
        liveSafetyResult ?? simStore.safetyCheck(for: reservation.id)
    }

    private var temperatureChipText: String {
        if let verified = effectiveSafetyResult, verified.overallPassed, let tempText = verified.formattedTemperature {
            return FL.t("Vision OCR \(tempText)", "Vision OCR \(tempText)")
        }
        switch effectiveStorageMethod {
        case .hotAbove63C: return FL.t("อุ่นร้อน 68.5°C", "Hot-Held 68.5°C")
        case .chilledBelow5C: return FL.t("แช่เย็น 4.2°C", "Chilled 4.2°C")
        case .ambientSealed: return FL.t("ซีลปิดสนิท 24°C", "Sealed 24°C")
        case .frozen: return FL.t("แช่แข็ง -18°C", "Frozen -18°C")
        }
    }

    private var paymentBadgeText: String {
        if let tx = linkedPayment {
            return tx.status == .refunded
                ? FL.t("คืนเงินแล้ว", "Refunded")
                : FL.t("ชำระพร้อมเพย์ \(THBFormatter.format(satang: tx.amountSatang))", "Paid \(THBFormatter.format(satang: tx.amountSatang))")
        }
        if reservation.priceMode == .free {
            return FL.t("แจกฟรี ฿0", "Free ฿0")
        }
        return FL.t("ชำระหน้าร้าน \(THBFormatter.format(satang: reservation.amountDueSatang))", "Pay \(THBFormatter.format(satang: reservation.amountDueSatang))")
    }

    private var shortReferenceCode: String {
        let trimmed = reservation.referenceCode.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count <= 9 { return trimmed }
        if let suffix = trimmed.split(separator: "-").last, !suffix.isEmpty {
            return "#\(suffix)"
        }
        return trimmed
    }

    public var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    // 1. Real Photo-First Order Hero Card (zero duplication, realistic food photography)
                    orderPhotoHeroCard

                    // 2. Single Contextual Smart Card (zero duplication, always above the fold):
                    //    - Diner: Released confirmation / Step 5 Dish Care / Step 4 Late-Risk / Smart Leave Now
                    //    - Merchant: Step 2–3 Vision OCR Temperature & Packaging Seal Verification
                    if let released = releasedReservation {
                        releasedMealConfirmationBanner(released)
                    } else if perspective == .seeker {
                        if stage == .handedOver {
                            postPickupDishCareCard
                        } else if stage == .readyAtCounter && leaveNowPlan.shouldShowReleasePrompt {
                            proactiveLateReleaseCard
                        } else {
                            smartLeaveNowBanner
                        }
                    } else if perspective == .merchant && (stage == .safetyCheckedAndPacked || stage == .preparingInKitchen) {
                        merchantVisionSafetyCard
                    }

                    // 2b. Zero-PII Merchant Quick Preset Note (when store sent a logistics update)
                    if perspective == .seeker, let presetUpdate = engagement.latestPresetUpdate(forReservationId: reservation.id) {
                        merchantPresetUpdateBanner(presetUpdate)
                    }

                    // 3. Clean Native Perspective Picker (Diner vs Merchant — subtle, familiar iOS control)
                    Picker(FL.t("มุมมอง", "View"), selection: $perspective) {
                        ForEach(SimulationPerspective.allCases) { mode in
                            Text(mode.localizedTitle).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)

                    // 4. Single Unified Real-World Vertical Order Timeline
                    verticalOrderTimelineCard

                    // 4b. Optional 2-Tap Post-Pickup Store Rating (Step 5 Diner Trust Loop)
                    if perspective == .seeker && stage == .handedOver && releasedReservation == nil {
                        postPickupRatingCard
                    }

                    // 5. Real Verification Result Banner (when merchant commits a live handover)
                    if let result = committedResult {
                        committedOutcomeBanner(result)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 10)
                .padding(.bottom, 22)
            }
            .background(FoodLoopColors.canvas)
            .safeAreaInset(edge: .bottom) {
                cleanContextualFooter
            }
            .navigationTitle(FL.t("ติดตามคำสั่งจอง", "Order Status"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(FL.t("ปิด", "Done")) {
                        stopAutoPlay()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .foregroundStyle(FoodLoopColors.forest)
                }
            }
            .task {
                if loadedListing == nil, let repo = listingRepository {
                    loadedListing = try? await repo.fetchListing(id: reservation.listingId)
                }
                if effectiveReservationForTiming.status == .confirmed {
                    _ = await PickupNotificationManager.shared.scheduleSmartDepartureAndLateCheckAlerts(
                        for: effectiveReservationForTiming,
                        plan: leaveNowPlan
                    )
                }
                #if DEBUG
                let args = ProcessInfo.processInfo.arguments
                if args.contains("--preview-merchant-step3") {
                    perspective = .merchant
                    stage = .safetyCheckedAndPacked
                }
                if args.contains("--preview-sim-stage=0") { stage = .orderReceived }
                else if args.contains("--preview-sim-stage=1") { stage = .preparingInKitchen }
                else if args.contains("--preview-sim-stage=2") { stage = .safetyCheckedAndPacked }
                else if args.contains("--preview-sim-stage=3") { stage = .readyAtCounter }
                else if args.contains("--preview-sim-stage=4") { stage = .handedOver }

                if args.contains("--preview-vision-safety-auto") && effectiveSafetyResult == nil {
                    await runOneTapVisionSafetyScan()
                }
                #endif
            }
            .onChange(of: safetyPhotoPickerItem) { _, newItem in
                guard let newItem else { return }
                Task {
                    if let data = try? await newItem.loadTransferable(type: Data.self),
                       let image = UIImage(data: data)
                    {
                        await runVisionSafetyScan(on: image)
                    }
                }
            }
            .task {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(30))
                    now = Date()
                }
            }
            .onDisappear {
                stopAutoPlay()
                speechManager.stop()
            }
            .confirmationDialog(
                FL.t("นำทางไปยัง \(reservation.providerName)", "Directions to \(FL.providerName(reservation.providerName))"),
                isPresented: $showNavigationOptions,
                titleVisibility: .visible
            ) {
                let walkEta = travelEstimate.map {
                    FL.t($0.walkingETAText, "~\($0.walkingMinutes) min walk")
                } ?? FL.t("เดิน", "Walk")
                let driveEta = travelEstimate.map {
                    FL.t($0.drivingETAText, "~\($0.drivingMinutes) min ride")
                } ?? FL.t("ขับรถ", "Drive")
                let storeName = FL.providerName(reservation.providerName)
                Button(FL.t("Apple Maps · เดินเท้า (\(walkEta))", "Apple Maps · Walk (\(walkEta))")) {
                    PickupNavigationService.openInAppleMaps(
                        coordinate: targetCoordinate,
                        placeName: storeName,
                        address: reservation.pickupAddress,
                        walking: true
                    )
                }
                Button(FL.t("Apple Maps · ขับรถ/มอเตอร์ไซค์ (\(driveEta))", "Apple Maps · Drive / Ride (\(driveEta))")) {
                    PickupNavigationService.openInAppleMaps(
                        coordinate: targetCoordinate,
                        placeName: storeName,
                        address: reservation.pickupAddress,
                        walking: false
                    )
                }
                Button(FL.t("เปิดใน Google Maps", "Open in Google Maps")) {
                    PickupNavigationService.openInGoogleMaps(
                        coordinate: targetCoordinate,
                        walking: travelEstimate?.prefersWalking ?? true
                    )
                }
                Button(FL.t("ยกเลิก", "Cancel"), role: .cancel) {}
            } message: {
                Text(reservation.pickupAddress)
            }
            .alert(
                FL.t("ปล่อยสิทธิ์อาหารให้ผู้อื่นรับแทน?", "Release Meal for Someone Nearby?"),
                isPresented: $showReleaseConfirm
            ) {
                Button(FL.t("ยังมารับเองได้", "I'll Still Make It"), role: .cancel) {}
                Button(FL.t("ปล่อยสิทธิ์ตอนนี้", "Release Meal Now"), role: .destructive) {
                    Task { await performMealRelease() }
                }
            } message: {
                Text(
                    FL.t(
                        "การปล่อยสิทธิ์จะคืน \(reservation.listingTitle) (\(reservation.quantity) ชุด) ให้คนใกล้ร้านสามารถจองรับแทนก่อนปิดร้านเพื่อไม่ให้อาหารเสียเปล่า",
                        "Releasing this order lets a nearby neighbor rescue \(FL.listingTitle(reservation.listingTitle)) before closing so it won't go to waste."
                    )
                )
            }
        }
        .presentationDetents([.large])
    }

    // MARK: - 1. Realistic Photo-First Order Hero Card

    private var orderPhotoHeroCard: some View {
        ZStack(alignment: .bottomLeading) {
            // Appetizing real dish photograph
            FoodListingImageView(
                category: effectiveCategory,
                imagePath: effectiveImagePath,
                height: 172
            )
            .frame(maxWidth: .infinity)
            .frame(height: 172)
            .clipped()

            // Rich, natural editorial gradient scrim for crisp white typography
            LinearGradient(
                colors: [
                    Color.black.opacity(0.32),
                    Color.black.opacity(0.08),
                    Color(hex: 0x092416).opacity(0.88)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            // Overlay Content: Top Status & Deadline Pills + Bottom Order Identity
            VStack(alignment: .leading) {
                HStack(spacing: 8) {
                    // Live Stage Pill
                    HStack(spacing: 6) {
                        if stage == .handedOver {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.caption2.bold())
                                .foregroundStyle(Color(hex: 0x6BF58F))
                        } else {
                            PulsingLiveDot(color: Color(hex: 0x6BF58F), size: 7)
                                .frame(width: 11, height: 11)
                        }
                        Text(FL.prepStageBadge(stage))
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(Color(hex: 0x0D3B23).opacity(0.88))
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(Color.white.opacity(0.22), lineWidth: 1))

                    Spacer()

                    // Pickup Deadline Pill
                    HStack(spacing: 4) {
                        Image(systemName: "clock")
                            .font(.caption2.bold())
                        Text(FL.t("รับถึง \(FL.timeString(reservation.pickupEndAt))", "By \(FL.timeString(reservation.pickupEndAt))"))
                            .font(.caption2.weight(.bold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.black.opacity(0.42))
                    .clipShape(Capsule())
                }

                Spacer()

                VStack(alignment: .leading, spacing: 5) {
                    Text(FL.listingTitle(reservation.listingTitle))
                        .font(.title3.weight(.heavy))
                        .foregroundStyle(.white)
                        .lineLimit(2)

                    HStack(spacing: 6) {
                        Text(FL.providerName(reservation.providerName))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.92))
                            .lineLimit(1)

                        Text("·")
                            .foregroundStyle(.white.opacity(0.6))

                        Text(FL.t("\(reservation.quantity) ชุด", "\(reservation.quantity) \(reservation.quantity == 1 ? "set" : "sets")"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.92))

                        Spacer(minLength: 4)

                        Text(paymentBadgeText)
                            .flScaledFont(size: 10.5, weight: .bold)
                            .foregroundStyle(Color(hex: 0x0D3B23))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Color(hex: 0xDCF7E6))
                            .clipShape(Capsule())
                            .fixedSize()
                    }
                }
            }
            .padding(14)
        }
        .frame(height: 172)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(FoodLoopColors.border.opacity(0.85), lineWidth: 1)
        )
        .shadow(color: FoodLoopColors.forest.opacity(0.12), radius: 14, y: 6)
    }

    // MARK: - 2. Single Unified Real-World Vertical Order Timeline

    private var verticalOrderTimelineCard: some View {
        let recordedLogs = Dictionary(
            uniqueKeysWithValues: simStore.logs(for: reservation).map { ($0.stage, $0.timestamp) }
        )

        return VStack(alignment: .leading, spacing: 0) {
            // Card Header: Order Reference + Current Progress Summary
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(FL.t("ความคืบหน้าคำสั่งจอง", "Order Progress"))
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                    Text(FL.t("รหัสอ้างอิง \(reservation.referenceCode)", "Reference \(reservation.referenceCode)"))
                        .font(.caption2.monospaced())
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                }
                Spacer()
                Text("\(stage.rawValue + 1) / \(FoodPreparationStage.allCases.count)")
                    .font(.caption.weight(.heavy).monospacedDigit())
                    .foregroundStyle(FoodLoopColors.forest)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(FoodLoopColors.mint)
                    .clipShape(Capsule())
            }
            .padding(.bottom, 12)

            // 5 Vertical Milestones
            ForEach(FoodPreparationStage.allCases) { step in
                let isCompleted = step.rawValue < stage.rawValue || (step == .handedOver && stage == .handedOver)
                let isCurrent = step == stage && stage != .handedOver
                let isReached = step.rawValue <= stage.rawValue
                let isLast = step == .handedOver
                let stepTime = recordedLogs[step] ?? reservation.createdAt.addingTimeInterval(Double(step.rawValue) * 180)

                Button {
                    stopAutoPlay()
                    FoodLoopHaptics.selectionTick()
                    selectStage(step)
                } label: {
                    HStack(alignment: .top, spacing: 14) {
                        // Left Timeline Node + Connecting Vertical Line
                        VStack(spacing: 0) {
                            ZStack {
                                if isCurrent {
                                    Circle()
                                        .fill(FoodLoopColors.leaf.opacity(0.18))
                                        .frame(width: 34, height: 34)
                                }
                                Circle()
                                    .fill(
                                        isCompleted || isCurrent
                                            ? FoodLoopColors.forest
                                            : Color(hex: 0xEEF2EE)
                                    )
                                    .frame(width: 24, height: 24)
                                if isCompleted {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 11, weight: .black))
                                        .foregroundStyle(.white)
                                } else if isCurrent {
                                    Image(systemName: step.systemImage)
                                        .font(.system(size: 10.5, weight: .bold))
                                        .foregroundStyle(.white)
                                } else {
                                    Circle()
                                        .fill(FoodLoopColors.border)
                                        .frame(width: 7, height: 7)
                                }
                            }
                            .frame(width: 34, height: 34)

                            if !isLast {
                                Rectangle()
                                    .fill(step.rawValue < stage.rawValue ? FoodLoopColors.leaf : FoodLoopColors.border.opacity(0.85))
                                    .frame(width: 2.5)
                                    .frame(minHeight: isCurrent ? 44 : 20, maxHeight: .infinity)
                                    .padding(.vertical, 2)
                            }
                        }

                        // Right Milestone Content
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(humanStepTitle(for: step))
                                    .font(.subheadline.weight(isCurrent || (step == .handedOver && stage == .handedOver) ? .bold : (isReached ? .semibold : .medium)))
                                    .foregroundStyle(isReached ? FoodLoopColors.inkPrimary : FoodLoopColors.mutedInk)

                                Spacer(minLength: 4)

                                if isReached {
                                    Text(FL.timeString(stepTime))
                                        .font(.caption2.monospacedDigit())
                                        .foregroundStyle(isCurrent ? FoodLoopColors.forest : FoodLoopColors.inkSecondary)
                                }
                            }

                            if isCurrent || (step == .handedOver && stage == .handedOver) {
                                Text(humanStepSubtitle(for: step))
                                    .font(.caption)
                                    .foregroundStyle(FoodLoopColors.inkSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .padding(.top, 1)

                                // Contextual natural pill (temperature on safety step, counter on ready step, impact on done step)
                                stepContextualPill(for: step)
                                    .padding(.top, 4)
                            } else if isCompleted {
                                Text(completedSummaryNote(for: step))
                                    .font(.caption2)
                                    .foregroundStyle(FoodLoopColors.inkSecondary)
                                    .lineLimit(1)
                            }
                        }
                        .padding(.top, 4)
                        .padding(.bottom, isLast ? 2 : (isCurrent ? 12 : 8))
                        .padding(.horizontal, isCurrent ? 12 : 0)
                        .padding(.vertical, isCurrent ? 8 : 0)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(isCurrent ? Color(hex: 0xF3FAF6) : Color.clear)
                        )
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(18)
        .background(FoodLoopColors.surface)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(FoodLoopColors.border.opacity(0.9), lineWidth: 1)
        )
        .shadow(color: FoodLoopColors.forest.opacity(0.05), radius: 12, y: 4)
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : FoodLoopSpring.snappy, value: stage)
    }

    @ViewBuilder
    private func stepContextualPill(for step: FoodPreparationStage) -> some View {
        switch step {
        case .orderReceived:
            infoPill(
                icon: "checkmark.seal.fill",
                text: FL.t("กันสิทธิ์อาหาร \(reservation.quantity) ชุดเรียบร้อย", "\(reservation.quantity) \(reservation.quantity == 1 ? "portion" : "portions") reserved"),
                tint: FoodLoopColors.forest,
                bg: FoodLoopColors.mint
            )
        case .preparingInKitchen:
            infoPill(
                icon: "clock.fill",
                text: FL.t("ปรุงสดใหม่เมื่อ \(FL.timeString(effectivePreparedAt))", "Freshly prepared at \(FL.timeString(effectivePreparedAt))"),
                tint: FoodLoopColors.accentDeep,
                bg: FoodLoopColors.cream
            )
        case .safetyCheckedAndPacked:
            infoPill(
                icon: effectiveStorageMethod == .chilledBelow5C ? "snowflake" : "thermometer.medium",
                text: "\(temperatureChipText) · \(FL.t("ติดซีลปลอดภัยแล้ว", "Safety Sealed"))",
                tint: effectiveStorageMethod == .chilledBelow5C ? Color(hex: 0x0277BD) : FoodLoopColors.forest,
                bg: effectiveStorageMethod == .chilledBelow5C ? Color(hex: 0xEBF6FC) : FoodLoopColors.mint
            )
        case .readyAtCounter:
            if !reservation.pickupInstructions.isEmpty {
                infoPill(
                    icon: "mappin.and.ellipse",
                    text: reservation.pickupInstructions,
                    tint: FoodLoopColors.forest,
                    bg: FoodLoopColors.mint
                )
            }
        case .handedOver:
            infoPill(
                icon: "leaf.fill",
                text: FL.t("ช่วยลดอาหารเหลือทิ้ง +\(reservation.quantity) ชุดแล้ว", "+\(reservation.quantity) surplus \(reservation.quantity == 1 ? "meal" : "meals") rescued"),
                tint: FoodLoopColors.forest,
                bg: FoodLoopColors.mint
            )
        }
    }

    // MARK: - Feature 1: Smart "Leave Now" Optimal Departure Card

    private var smartLeaveNowBanner: some View {
        let isUrgent = leaveNowPlan.isAtRiskOfMissing
        let accentTint: Color = isUrgent ? FoodLoopColors.accentDeep : FoodLoopColors.forest
        let iconBg: Color = isUrgent ? FoodLoopColors.cream : FoodLoopColors.mint

        return HStack(spacing: 11) {
            ZStack {
                Circle()
                    .fill(iconBg)
                    .frame(width: 38, height: 38)
                Image(systemName: isUrgent ? "clock.badge.exclamationmark" : leaveNowPlan.travelSymbolName)
                    .font(.subheadline.bold())
                    .foregroundStyle(accentTint)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(leaveNowPlan.headlineText)
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(isUrgent ? FoodLoopColors.accentDeep : FoodLoopColors.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(leaveNowPlan.subtitleText)
                    .font(.caption2)
                    .foregroundStyle(FoodLoopColors.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                FoodLoopHaptics.mediumTap()
                showNavigationOptions = true
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "location.north.fill")
                        .flScaledFont(size: 10, weight: .bold)
                    Text(FL.t("นำทาง", "Go"))
                        .font(.caption2.weight(.bold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(accentTint)
                .clipShape(Capsule())
                .fixedSize()
            }
            .buttonStyle(TactilePressButtonStyle(pressedScale: 0.94, enableHaptic: false))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(isUrgent ? Color(hex: 0xFFFBF2) : Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(isUrgent ? FoodLoopColors.accent.opacity(0.38) : FoodLoopColors.border.opacity(0.9), lineWidth: 1)
        )
        .shadow(color: FoodLoopColors.forest.opacity(0.05), radius: 8, y: 3)
    }

    // MARK: - Feature 2: Step 4 Proactive Late-Risk Meal Release Card

    private var proactiveLateReleaseCard: some View {
        let minsLeft = max(1, leaveNowPlan.minutesUntilCutoff)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 9) {
                ZStack {
                    Circle()
                        .fill(FoodLoopColors.cream)
                        .frame(width: 34, height: 34)
                    Image(systemName: "clock.badge.exclamationmark.fill")
                        .font(.subheadline.bold())
                        .foregroundStyle(FoodLoopColors.accentDeep)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(
                        leaveNowPlan.urgency == .missedWindow
                            ? FL.t("เลยเวลารับแล้ว — ปล่อยสิทธิ์คืนระบบไหม?", "Pickup window passed — release order?")
                            : FL.t("เสี่ยงมาไม่ทันรอบรับใช่ไหม?", "At risk of missing pickup?")
                    )
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(FoodLoopColors.accentDeep)
                    .fixedSize(horizontal: false, vertical: true)

                    Text(
                        leaveNowPlan.urgency == .missedWindow
                            ? FL.t("ปล่อยสิทธิ์เพื่ออัปเดตสถานะให้ร้านและชุมชน", "Release so the store can update stock")
                            : FL.t(
                                "เหลือเวลาอีก \(minsLeft) นาที · เดินทาง ~\(leaveNowPlan.travelMinutes) นาที",
                                "\(minsLeft) min left before cutoff · ~\(leaveNowPlan.travelMinutes) min away"
                            )
                    )
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(FoodLoopColors.inkSecondary)
                }

                Spacer(minLength: 0)
            }

            Text(
                FL.t(
                    "หากติดธุระ ปล่อยสิทธิ์ตอนนี้เพื่อให้คนใกล้ร้านจองรับแทนก่อนปิดร้าน ไม่ให้อาหารเสียเปล่า",
                    "Can't make it in time? Release this meal now so someone nearby can rescue it before closing."
                )
            )
            .font(.caption)
            .foregroundStyle(FoodLoopColors.inkSecondary)
            .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                Button {
                    FoodLoopHaptics.mediumTap()
                    showNavigationOptions = true
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "location.north.fill")
                            .flScaledFont(size: 10.5, weight: .bold)
                        Text(FL.t("กำลังไป (~\(leaveNowPlan.travelMinutes) น.)", "On My Way (~\(leaveNowPlan.travelMinutes)m)"))
                            .font(.caption.weight(.bold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    .foregroundStyle(FoodLoopColors.forest)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(FoodLoopColors.surface)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(FoodLoopColors.forest.opacity(0.28), lineWidth: 1))
                }
                .buttonStyle(TactilePressButtonStyle(pressedScale: 0.96, enableHaptic: false))

                Button {
                    FoodLoopHaptics.lightTap()
                    showReleaseConfirm = true
                } label: {
                    HStack(spacing: 5) {
                        if isReleasingReservation {
                            ProgressView()
                                .scaleEffect(0.75)
                                .tint(.white)
                        } else {
                            Image(systemName: "arrow.uturn.backward.circle.fill")
                                .flScaledFont(size: 11.5, weight: .bold)
                        }
                        Text(FL.t("ปล่อยสิทธิ์ให้ผู้อื่น", "Release Meal"))
                            .font(.caption.weight(.heavy))
                            .lineLimit(1)
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(FoodLoopColors.accentDeep)
                    .clipShape(Capsule())
                }
                .disabled(isReleasingReservation)
                .buttonStyle(TactilePressButtonStyle(pressedScale: 0.96, enableHaptic: false))
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(hex: 0xFFFBF2))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(FoodLoopColors.accent.opacity(0.42), lineWidth: 1)
        )
        .shadow(color: FoodLoopColors.accentDeep.opacity(0.08), radius: 10, y: 4)
    }

    private func releasedMealConfirmationBanner(_ released: Reservation) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "heart.circle.fill")
                .font(.title3)
                .foregroundStyle(FoodLoopColors.forest)
            VStack(alignment: .leading, spacing: 2) {
                Text(FL.t("ปล่อยสิทธิ์คืนให้ชุมชนเรียบร้อยแล้ว", "Meal Released Back to Community"))
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(FoodLoopColors.forest)
                Text(
                    released.stockReturned
                        ? FL.t("คืนจำนวนอาหารให้ร้านและดำเนินการคืนสิทธิ์/พร้อมเพย์อัตโนมัติแล้ว ขอบคุณที่ช่วยลดขยะอาหาร 🌿", "Stock returned so someone nearby can rescue it. Thank you for preventing food waste 🌿")
                        : FL.t("อัปเดตสถานะการจองเรียบร้อยแล้ว ขอบคุณที่แจ้งให้ร้านทราบล่วงหน้า 🌿", "Booking updated — thank you for letting the store know early 🌿")
                )
                .font(.caption2)
                .foregroundStyle(FoodLoopColors.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(FoodLoopColors.mint.opacity(0.85))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(FoodLoopColors.forest.opacity(0.22), lineWidth: 1))
    }

    // MARK: - Feature 3: Step 5 Dish-Specific Storage & Reheating Guide Card

    private var postPickupDishCareCard: some View {
        let guide = dishCareGuide

        return VStack(alignment: .leading, spacing: 11) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Image(systemName: "sparkles")
                            .font(.caption.bold())
                            .foregroundStyle(FoodLoopColors.forest)
                        Text(FL.t("วิธีเก็บรักษา & อุ่นทาน", "Storage & Reheating Guide"))
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(FoodLoopColors.inkPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Text(guide.consumeWithinText)
                        .flScaledFont(size: 10.5, weight: .bold)
                        .foregroundStyle(FoodLoopColors.forest)
                        .padding(.horizontal, 8.5)
                        .padding(.vertical, 3)
                        .background(FoodLoopColors.mint)
                        .clipShape(Capsule())
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 6)
            }

            Divider()
                .overlay(FoodLoopColors.border.opacity(0.6))

            // Storage instruction row
            HStack(alignment: .top, spacing: 9) {
                Image(systemName: effectiveStorageMethod == .chilledBelow5C || effectiveStorageMethod == .frozen ? "snowflake" : "archivebox.fill")
                    .font(.caption.bold())
                    .foregroundStyle(Color(hex: 0x0277BD))
                    .frame(width: 20, height: 20)
                    .background(Color(hex: 0xEBF6FC))
                    .clipShape(Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(FL.t("การเก็บรักษา", "Storage"))
                        .font(.caption.weight(.bold))
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                    Text(guide.storageInstruction)
                        .font(.caption)
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            // Serving / Reheating instruction row
            HStack(alignment: .top, spacing: 9) {
                Image(systemName: guide.needsReheating ? "flame.fill" : "fork.knife")
                    .font(.caption.bold())
                    .foregroundStyle(guide.needsReheating ? FoodLoopColors.accentDeep : FoodLoopColors.forest)
                    .frame(width: 20, height: 20)
                    .background(guide.needsReheating ? FoodLoopColors.cream : FoodLoopColors.mint)
                    .clipShape(Circle())
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(guide.needsReheating ? FL.t("วิธีอุ่นทาน", "Reheating") : FL.t("วิธีรับประทาน", "Serving"))
                            .font(.caption.weight(.bold))
                            .foregroundStyle(FoodLoopColors.inkPrimary)
                        Text(guide.reheatBadge)
                            .flScaledFont(size: 10, weight: .bold)
                            .foregroundStyle(guide.needsReheating ? FoodLoopColors.accentDeep : FoodLoopColors.forest)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(guide.needsReheating ? FoodLoopColors.cream : FoodLoopColors.mint.opacity(0.8))
                            .clipShape(Capsule())
                    }
                    Text(guide.reheatInstruction)
                        .font(.caption)
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if let safetyNote = guide.safetyNote {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .flScaledFont(size: 10.5, weight: .bold)
                        .foregroundStyle(FoodLoopColors.accentDeep)
                        .padding(.top, 1)
                    Text(safetyNote)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(FoodLoopColors.accentDeep)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 2)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(FoodLoopColors.surface)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(FoodLoopColors.forest.opacity(0.24), lineWidth: 1)
        )
        .shadow(color: FoodLoopColors.forest.opacity(0.06), radius: 10, y: 4)
    }

    // MARK: - Merchant Feature 1: Step 3 1-Tap Vision OCR Temperature & Packaging Seal Verification

    private var merchantVisionSafetyCard: some View {
        let threshold = FoodSafetyThreshold.standard(for: effectiveStorageMethod)
        let result = effectiveSafetyResult
        let isPassed = result?.overallPassed == true
        let isFailed = result != nil && !isPassed

        let borderTint: Color = isPassed
            ? FoodLoopColors.forest.opacity(0.32)
            : (isFailed ? FoodLoopColors.accent.opacity(0.45) : FoodLoopColors.border.opacity(0.95))
        let cardBg: Color = isFailed ? Color(hex: 0xFFFBF2) : Color.white

        return VStack(alignment: .leading, spacing: 11) {
            // Card Header
            HStack(alignment: .center, spacing: 9) {
                ZStack {
                    Circle()
                        .fill(isPassed ? FoodLoopColors.mint : (isFailed ? FoodLoopColors.cream : Color(hex: 0xEBF6FC)))
                        .frame(width: 34, height: 34)
                    Image(systemName: isPassed ? "checkmark.seal.fill" : (isFailed ? "exclamationmark.triangle.fill" : "camera.viewfinder"))
                        .font(.subheadline.bold())
                        .foregroundStyle(isPassed ? FoodLoopColors.forest : (isFailed ? FoodLoopColors.accentDeep : Color(hex: 0x0277BD)))
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(FL.t("ตรวจอุณหภูมิ & ซีลด้วย Vision OCR", "Vision OCR Temp & Seal Check"))
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(threshold.localizedRequirementLabel)
                        .flScaledFont(size: 10.5, weight: .bold)
                        .foregroundStyle(isPassed ? FoodLoopColors.forest : FoodLoopColors.inkSecondary)
                }

                Spacer(minLength: 4)

                if isScanningSafetyVision {
                    ProgressView()
                        .controlSize(.small)
                        .tint(FoodLoopColors.forest)
                } else if isPassed {
                    Text(FL.t("ผ่านเกณฑ์ ✓", "Passed ✓"))
                        .flScaledFont(size: 10, weight: .heavy)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(FoodLoopColors.forest)
                        .clipShape(Capsule())
                        .fixedSize()
                }
            }

            if let result {
                Divider()
                    .overlay(FoodLoopColors.border.opacity(0.6))

                // Verified / Flagged OCR Result Body
                HStack(alignment: .top, spacing: 11) {
                    if let thumb = lastScannedSafetyImage {
                        Image(uiImage: thumb)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 78, height: 50)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(isPassed ? FoodLoopColors.forest.opacity(0.45) : FoodLoopColors.accent, lineWidth: 1.5)
                            )
                    }

                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            if let tempText = result.formattedTemperature {
                                HStack(spacing: 3) {
                                    Image(systemName: result.temperaturePassed ? "thermometer.medium" : "thermometer.high")
                                        .flScaledFont(size: 10, weight: .bold)
                                    Text(tempText)
                                        .flScaledFont(size: 11, weight: .heavy)
                                        .monospacedDigit()
                                }
                                .foregroundStyle(result.temperaturePassed ? FoodLoopColors.forest : FoodLoopColors.accentDeep)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3.5)
                                .background(result.temperaturePassed ? FoodLoopColors.mint : FoodLoopColors.cream)
                                .clipShape(Capsule())
                            }

                            HStack(spacing: 3) {
                                Image(systemName: result.sealDetected ? "lock.shield.fill" : "exclamationmark.shield.fill")
                                    .flScaledFont(size: 10, weight: .bold)
                                Text(
                                    result.sealDetected
                                        ? FL.t("ปิดผนึก \(Int((result.sealConfidence * 100).rounded()))%", "Sealed \(Int((result.sealConfidence * 100).rounded()))%")
                                        : FL.t("ไม่พบซีล", "No Seal")
                                )
                                .flScaledFont(size: 10.5, weight: .bold)
                            }
                            .foregroundStyle(result.sealDetected ? Color(hex: 0x0277BD) : FoodLoopColors.accentDeep)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3.5)
                            .background(result.sealDetected ? Color(hex: 0xEBF6FC) : FoodLoopColors.cream)
                            .clipShape(Capsule())
                        }

                        Text(result.localizedGuidance)
                            .font(.caption2)
                            .foregroundStyle(FoodLoopColors.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                HStack(spacing: 8) {
                    let scanPhotoLabel = FL.t("ตรวจจากรูปถ่ายจริง", "Scan Photo")
                    Button {
                        FoodLoopHaptics.mediumTap()
                        Task { await runOneTapVisionSafetyScan() }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.clockwise")
                                .flScaledFont(size: 10, weight: .bold)
                            Text(FL.t("สแกนใหม่", "Rescan"))
                                .font(.caption.weight(.bold))
                        }
                        .foregroundStyle(FoodLoopColors.forest)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(FoodLoopColors.mint.opacity(0.85))
                        .clipShape(Capsule())
                    }
                    .disabled(isScanningSafetyVision)
                    .buttonStyle(TactilePressButtonStyle(pressedScale: 0.96, enableHaptic: false))

                    PhotosPicker(selection: $safetyPhotoPickerItem, matching: .images) {
                        HStack(spacing: 5) {
                            Image(systemName: "photo.on.rectangle")
                                .flScaledFont(size: 10, weight: .bold)
                            Text(scanPhotoLabel)
                                .font(.caption.weight(.semibold))
                        }
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(FoodLoopColors.canvas)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(FoodLoopColors.border, lineWidth: 1))
                    }
                    .disabled(isScanningSafetyVision)
                }
            } else {
                Text(
                    FL.t(
                        "แตะครั้งเดียวเพื่ออ่านค่าอุณหภูมิจากเทอร์โมมิเตอร์และตรวจสติกเกอร์ปิดผนึกด้วย Apple Vision OCR",
                        "One tap to read thermometer temperature and verify the tamper-evident seal with on-device Vision OCR."
                    )
                )
                .font(.caption)
                .foregroundStyle(FoodLoopColors.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 8) {
                    Button {
                        FoodLoopHaptics.mediumTap()
                        Task { await runOneTapVisionSafetyScan() }
                    } label: {
                        HStack(spacing: 6) {
                            if isScanningSafetyVision {
                                ProgressView()
                                    .scaleEffect(0.75)
                                    .tint(.white)
                            } else {
                                Image(systemName: "viewfinder")
                                    .font(.caption.bold())
                            }
                            Text(
                                isScanningSafetyVision
                                    ? FL.t("กำลังอ่านค่า Vision OCR...", "Scanning with Vision...")
                                    : FL.t("สแกนอุณหภูมิ & ซีล (1 แตะ)", "1-Tap Vision Temp & Seal Scan")
                            )
                            .font(.caption.weight(.bold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(FoodLoopColors.forest)
                        .clipShape(Capsule())
                    }
                    .disabled(isScanningSafetyVision)
                    .buttonStyle(TactilePressButtonStyle(pressedScale: 0.96, enableHaptic: false))

                    PhotosPicker(selection: $safetyPhotoPickerItem, matching: .images) {
                        Image(systemName: "photo.on.rectangle")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(FoodLoopColors.forest)
                            .frame(width: 40, height: 38)
                            .background(FoodLoopColors.mint)
                            .clipShape(Capsule())
                    }
                    .disabled(isScanningSafetyVision)
                    .accessibilityLabel(FL.t("เลือกรูปเทอร์โมมิเตอร์และบรรจุภัณฑ์", "Pick thermometer and seal photo"))
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBg)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(borderTint, lineWidth: 1)
        )
        .shadow(color: FoodLoopColors.forest.opacity(0.06), radius: 10, y: 4)
    }

    private func runOneTapVisionSafetyScan() async {
        let capture = SmartFoodSafetyVisionScanner.makeThermometerAndSealLabelImage(
            storageMethod: effectiveStorageMethod,
            referenceCode: reservation.referenceCode
        )
        await runVisionSafetyScan(on: capture)
    }

    private func runVisionSafetyScan(on image: UIImage) async {
        isScanningSafetyVision = true
        lastScannedSafetyImage = image
        let result = await SmartFoodSafetyVisionScanner.analyze(
            image: image,
            storageMethod: effectiveStorageMethod
        )
        isScanningSafetyVision = false

        simStore.recordSafetyCheck(
            result,
            for: reservation.id,
            advanceToSafetyStageIfEarlier: true
        )

        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : FoodLoopSpring.snappy) {
            liveSafetyResult = result
            if result.overallPassed && stage.rawValue < FoodPreparationStage.safetyCheckedAndPacked.rawValue {
                stage = .safetyCheckedAndPacked
            }
        }

        if result.overallPassed {
            FoodLoopHaptics.successBurst()
        } else {
            FoodLoopHaptics.warningBuzz()
        }
    }

    private func performMealRelease() async {
        isReleasingReservation = true
        defer { isReleasingReservation = false }

        if let onReleaseReservation, let updated = await onReleaseReservation() {
            withAnimation(FoodLoopSpring.snappy) {
                releasedReservation = updated
            }
        } else {
            // Graceful fallback when opened in standalone preview without a repository callback
            var fallbackCancelled = reservation
            fallbackCancelled.status = .cancelledBySeeker
            fallbackCancelled.stockReturned = true
            OfflinePickupPassCache.shared.remove(reservationId: reservation.id)
            PickupNotificationManager.shared.cancelReminders(forReservationId: reservation.id)
            await PickupLiveActivityManager.shared.endActivity(
                forReservationId: reservation.id,
                finalStatus: .cancelled,
                immediate: true
            )
            withAnimation(FoodLoopSpring.snappy) {
                releasedReservation = fallbackCancelled
            }
        }
        // Close the waste-prevention loop: immediately notify any waitlisted diner when stock returns
        _ = await engagement.notifyWaitlistIfStockReturned(
            listingId: reservation.listingId,
            listingTitle: reservation.listingTitle,
            providerName: reservation.providerName
        )
        FoodLoopHaptics.successBurst()
    }

    private func merchantPresetUpdateBanner(_ update: MerchantPresetUpdate) -> some View {
        HStack(spacing: 10) {
            Image(systemName: update.preset.systemImage)
                .font(.subheadline.bold())
                .foregroundStyle(Color(hex: 0x165E8A))
                .frame(width: 30, height: 30)
                .background(Color(hex: 0xEBF6FC))
                .clipShape(Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(FL.t("ข้อความจากร้านค้า · \(FL.timeString(update.sentAt))", "Update from Store · \(FL.timeString(update.sentAt))"))
                    .flScaledFont(size: 10.5, weight: .bold)
                    .foregroundStyle(Color(hex: 0x165E8A))
                Text(update.preset.localizedMessage)
                    .font(.caption)
                    .foregroundStyle(FoodLoopColors.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(hex: 0xF5FAFD))
        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(Color(hex: 0x165E8A).opacity(0.20), lineWidth: 1))
    }

    private var postPickupRatingCard: some View {
        let submitted = engagement.rating(forReservationId: reservation.id)
        return VStack(alignment: .leading, spacing: 11) {
            if let submitted {
                HStack(spacing: 10) {
                    Image(systemName: "star.circle.fill")
                        .font(.title3)
                        .foregroundStyle(Color(hex: 0xF2A900))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(FL.t("ขอบคุณที่ให้คะแนน \(submitted.stars) ★ ให้ร้าน \(reservation.providerName)", "Thanks for rating \(FL.providerName(reservation.providerName)) \(submitted.stars) ★"))
                            .font(.caption.weight(.bold))
                            .foregroundStyle(FoodLoopColors.inkPrimary)
                        Text(FL.t("คะแนนของคุณช่วยให้ชุมชน FoodLoop มั่นใจคุณภาพร้านพันธมิตรมากขึ้น", "Your quick feedback helps neighbors discover trusted stores."))
                            .font(.caption2)
                            .foregroundStyle(FoodLoopColors.inkSecondary)
                    }
                }
            } else {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(FL.t("ประทับใจการรับอาหารครั้งนี้ไหม?", "How was your pickup?"))
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(FoodLoopColors.inkPrimary)
                        Text(FL.t("แตะให้คะแนนและจุดเด่นสั้นๆ เพื่อเป็นกำลังใจให้ร้าน", "Quick 2-tap feedback builds community trust"))
                            .font(.caption2)
                            .foregroundStyle(FoodLoopColors.inkSecondary)
                    }
                    Spacer()
                }

                // 5-Star Selector
                HStack(spacing: 8) {
                    ForEach(1...5, id: \.self) { star in
                        Button {
                            FoodLoopHaptics.selectionTick()
                            withAnimation(FoodLoopSpring.snappy) {
                                pendingRatingStars = star
                            }
                        } label: {
                            Image(systemName: star <= pendingRatingStars ? "star.fill" : "star")
                                .font(.title3)
                                .foregroundStyle(star <= pendingRatingStars ? Color(hex: 0xF2A900) : FoodLoopColors.border)
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer()
                    Text("\(pendingRatingStars)/5")
                        .font(.caption.weight(.heavy).monospacedDigit())
                        .foregroundStyle(FoodLoopColors.forest)
                }

                // Quick Positive Tags
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 7) {
                        ForEach(StoreRatingTag.allCases) { tag in
                            let isChosen = pendingRatingTags.contains(tag)
                            Button {
                                FoodLoopHaptics.selectionTick()
                                withAnimation(FoodLoopSpring.snappy) {
                                    if isChosen { pendingRatingTags.remove(tag) }
                                    else { pendingRatingTags.insert(tag) }
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: tag.systemImage)
                                        .flScaledFont(size: 10, weight: .bold)
                                    Text(tag.localizedTitle)
                                        .font(.caption2.weight(.bold))
                                }
                                .foregroundStyle(isChosen ? .white : FoodLoopColors.forest)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(isChosen ? FoodLoopColors.forest : FoodLoopColors.mint.opacity(0.75))
                                .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Button {
                    FoodLoopHaptics.successBurst()
                    withAnimation(FoodLoopSpring.snappy) {
                        _ = engagement.submitRating(
                            reservationId: reservation.id,
                            providerId: reservation.providerId,
                            stars: pendingRatingStars,
                            tags: Array(pendingRatingTags)
                        )
                    }
                } label: {
                    Text(FL.t("ส่งคะแนนให้ร้านพันธมิตร", "Submit Rating"))
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(FoodLoopColors.forest)
                        .clipShape(Capsule())
                }
                .buttonStyle(TactilePressButtonStyle(pressedScale: 0.97, enableHaptic: false))
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(FoodLoopColors.surface)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(FoodLoopColors.border.opacity(0.9), lineWidth: 1))
        .shadow(color: FoodLoopColors.forest.opacity(0.05), radius: 8, y: 3)
    }

    private func infoPill(icon: String, text: String, tint: Color, bg: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.caption2.bold())
            Text(text)
                .font(.caption2.weight(.semibold))
                .lineLimit(2)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(bg)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    // MARK: - 3. Single Clear Contextual Bottom Footer (Zero Duplicate Reset Buttons)

    private var cleanContextualFooter: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: 10) {
                if perspective == .merchant {
                    merchantPrimaryAction
                } else {
                    dinerPrimaryAction
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .padding(.bottom, 12)
            .background(FoodLoopColors.surface.opacity(0.97))
        }
    }

    @ViewBuilder
    private var merchantPrimaryAction: some View {
        if stage == .handedOver {
            if reservation.status == .confirmed && committedResult == nil, let onCommitRealHandover {
                FoodLoopPrimaryButton(
                    FL.t("ยืนยันส่งมอบอาหารจริง (\(shortReferenceCode))", "Confirm Handover (\(shortReferenceCode))"),
                    icon: "checkmark.seal.fill",
                    tone: FoodLoopColors.forest,
                    isLoading: isCommittingHandover
                ) {
                    Task { await runRealHandover(onCommitRealHandover) }
                }
            } else {
                Button {
                    FoodLoopHaptics.lightTap()
                    dismiss()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.circle.fill")
                        Text(FL.t("ส่งมอบอาหารเรียบร้อยแล้ว · ปิดหน้านี้", "Handover Complete · Close"))
                            .font(.subheadline.weight(.bold))
                    }
                    .foregroundStyle(FoodLoopColors.forest)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(FoodLoopColors.mint)
                    .clipShape(Capsule())
                }
                .buttonStyle(TactilePressButtonStyle(pressedScale: 0.97, enableHaptic: false))
            }
        } else if stage == .readyAtCounter, reservation.status == .confirmed, committedResult == nil, let onCommitRealHandover {
            FoodLoopPrimaryButton(
                FL.t("ยืนยันสแกน QR และส่งมอบอาหาร", "Confirm QR & Complete Handover"),
                icon: "qrcode.viewfinder",
                tone: FoodLoopColors.forest,
                isLoading: isCommittingHandover
            ) {
                Task {
                    selectStage(.handedOver)
                    await runRealHandover(onCommitRealHandover)
                }
            }
        } else {
            FoodLoopPrimaryButton(
                FL.prepStageAction(stage),
                icon: "arrow.right",
                tone: FoodLoopColors.forest
            ) {
                FoodLoopHaptics.mediumTap()
                if let next = stage.nextStage {
                    selectStage(next)
                }
            }
        }
    }

    @ViewBuilder
    private var dinerPrimaryAction: some View {
        if stage == .handedOver {
            Button {
                FoodLoopHaptics.lightTap()
                stopAutoPlay()
                selectStage(.orderReceived)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.caption.bold())
                    Text(FL.t("ดูขั้นตอนอีกครั้ง", "Replay"))
                        .font(.subheadline.weight(.bold))
                }
                .foregroundStyle(FoodLoopColors.forest)
                .padding(.horizontal, 18)
                .frame(height: 50)
                .background(FoodLoopColors.mint)
                .clipShape(Capsule())
            }
            .buttonStyle(TactilePressButtonStyle(pressedScale: 0.96, enableHaptic: false))

            Button {
                FoodLoopHaptics.lightTap()
                dismiss()
            } label: {
                Text(FL.t("เสร็จสิ้น", "Done"))
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(FoodLoopColors.forest)
                    .clipShape(Capsule())
            }
            .buttonStyle(TactilePressButtonStyle(pressedScale: 0.97, enableHaptic: false))
        } else {
            // Subtle auto-play toggle pill + single clear "Next Step" CTA
            Button {
                FoodLoopHaptics.lightTap()
                toggleAutoPlay()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: isAutoPlaying ? "pause.fill" : "play.fill")
                        .font(.caption.bold())
                    Text(isAutoPlaying ? FL.t("หยุด", "Pause") : FL.t("อัตโนมัติ", "Auto"))
                        .font(.caption.weight(.bold))
                }
                .foregroundStyle(isAutoPlaying ? FoodLoopColors.accentDeep : FoodLoopColors.forest)
                .padding(.horizontal, 16)
                .frame(height: 50)
                .background(isAutoPlaying ? FoodLoopColors.cream : FoodLoopColors.mint)
                .clipShape(Capsule())
            }
            .buttonStyle(TactilePressButtonStyle(pressedScale: 0.95, enableHaptic: false))

            Button {
                stopAutoPlay()
                FoodLoopHaptics.mediumTap()
                if let next = stage.nextStage {
                    selectStage(next)
                }
            } label: {
                HStack(spacing: 6) {
                    Text(nextDinerButtonTitle)
                        .font(.subheadline.weight(.bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    Image(systemName: "arrow.right")
                        .font(.caption.bold())
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background(
                    LinearGradient(
                        colors: [FoodLoopColors.forest, FoodLoopColors.leaf],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .clipShape(Capsule())
                .shadow(color: FoodLoopColors.forest.opacity(0.22), radius: 8, y: 4)
            }
            .buttonStyle(TactilePressButtonStyle(pressedScale: 0.97, enableHaptic: false))
        }
    }

    private var nextDinerButtonTitle: String {
        switch stage {
        case .orderReceived: return FL.t("ขั้นตอนถัดไป · กำลังจัดเตรียม", "Next · Preparing")
        case .preparingInKitchen: return FL.t("ขั้นตอนถัดไป · ตรวจและแพ็ก", "Next · Quality Check")
        case .safetyCheckedAndPacked: return FL.t("ขั้นตอนถัดไป · พร้อมรับหน้าร้าน", "Next · Ready at Counter")
        case .readyAtCounter: return FL.t("ขั้นตอนถัดไป · รับอาหารสำเร็จ", "Next · Complete Pickup")
        case .handedOver: return FL.t("เสร็จสิ้น", "Done")
        }
    }

    // MARK: - Human, Calm Copy (Zero Technical / SHA-256 / Atomic Jargon)

    private func humanStepTitle(for step: FoodPreparationStage) -> String {
        switch step {
        case .orderReceived: return FL.t("ร้านรับคำสั่งจองแล้ว", "Order Confirmed")
        case .preparingInKitchen: return FL.t("กำลังจัดเตรียมอาหาร", "Preparing Your Meal")
        case .safetyCheckedAndPacked: return FL.t("ตรวจคุณภาพและแพ็กปิดผนึก", "Quality Checked & Sealed")
        case .readyAtCounter: return FL.t("พร้อมรับที่เคาน์เตอร์หน้าร้าน", "Ready for Pickup")
        case .handedOver: return FL.t("รับอาหารเรียบร้อยแล้ว", "Meal Picked Up")
        }
    }

    private func completedSummaryNote(for step: FoodPreparationStage) -> String {
        switch step {
        case .orderReceived: return FL.t("ร้านยืนยันออเดอร์เรียบร้อย", "Confirmed by partner store")
        case .preparingInKitchen: return FL.t("บรรจุลงภาชนะสะอาดเรียบร้อย", "Packed in clean container")
        case .safetyCheckedAndPacked: return temperatureChipText
        case .readyAtCounter: return FL.t("วางรอที่จุดรับอาหารแล้ว", "Staged at pickup counter")
        case .handedOver: return FL.t("ส่งมอบถึงมือเรียบร้อย", "Handed over successfully")
        }
    }

    private func humanStepSubtitle(for step: FoodPreparationStage) -> String {
        let storeName = FL.providerName(reservation.providerName)
        switch (perspective, step) {
        case (.seeker, .orderReceived):
            return FL.t(
                "\(reservation.providerName) ได้รับการจองของคุณและกันสิทธิ์อาหารไว้เรียบร้อยแล้ว",
                "\(storeName) confirmed your reservation and set your meal aside."
            )
        case (.merchant, .orderReceived):
            return FL.t(
                "ได้รับคำสั่งจอง \(shortReferenceCode) จำนวน \(reservation.quantity) ชุด กดเริ่มจัดเตรียมเมื่อพร้อม",
                "Order \(shortReferenceCode) (\(reservation.quantity) set) received. Start packing when ready."
            )
        case (.seeker, .preparingInKitchen):
            return FL.t(
                "พนักงานกำลังบรรจุอาหารลงภาชนะสะอาดเตรียมพร้อมสำหรับรอบรับของคุณ",
                "Staff are packing your surplus meal into a clean food-grade container."
            )
        case (.merchant, .preparingInKitchen):
            return FL.t(
                "บรรจุอาหารส่วนเกินคุณภาพดีลงภาชนะสะอาดและเตรียมตรวจอุณหภูมิก่อนซีล",
                "Portion freshly prepared surplus food and verify holding temperature before sealing."
            )
        case (.seeker, .safetyCheckedAndPacked):
            return FL.t(
                "ผ่านการตรวจอุณหภูมิและติดสติกเกอร์ปิดผนึก FoodLoop พร้อมฉลากสารก่อภูมิแพ้แล้ว",
                "Temperature verified with tamper-evident FoodLoop seal and allergen label attached."
            )
        case (.merchant, .safetyCheckedAndPacked):
            return FL.t(
                "ตรวจอุณหภูมิผ่านมาตรฐานและปิดผนึกถุงเรียบร้อย พร้อมนำไปวางที่จุดรับหน้าร้าน",
                "Temperature passed and bag sealed. Place on the front pickup counter to notify the diner."
            )
        case (.seeker, .readyAtCounter):
            return FL.t(
                "อาหารของคุณพร้อมแล้ว! เดินไปรับที่หน้าร้านและแสดงบัตร QR Code ให้พนักงานสแกนได้เลย",
                "Your order is waiting at the counter. Head over and show your pickup QR pass."
            )
        case (.merchant, .readyAtCounter):
            return FL.t(
                "แจ้งเตือนลูกค้าแล้วว่าอาหารพร้อมรับ รอสแกนบัตร QR Code ของลูกค้าที่หน้าร้าน",
                "Diner has been notified. Scan their pickup QR pass when they arrive at the counter."
            )
        case (.seeker, .handedOver):
            return FL.t(
                "ขอบคุณที่มารับอาหารกับ FoodLoop คุณได้ช่วยลดอาหารเหลือทิ้งอีก +\(reservation.quantity) ชุด!",
                "Thank you for picking up with FoodLoop — you just rescued +\(reservation.quantity) surplus \(reservation.quantity == 1 ? "meal" : "meals")!"
            )
        case (.merchant, .handedOver):
            return FL.t(
                "ยืนยันการส่งมอบสำเร็จและบันทึกสถิติการช่วยลดอาหารเหลือทิ้งของร้านเรียบร้อยแล้ว",
                "Handover verified and your store's rescued meal count has been updated."
            )
        }
    }

    private func committedOutcomeBanner(_ result: PickupVerificationResult) -> some View {
        HStack(spacing: 10) {
            Image(systemName: result.outcome == .valid ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                .font(.title3)
                .foregroundStyle(result.outcome == .valid ? FoodLoopColors.forest : FoodLoopColors.accentDeep)
            VStack(alignment: .leading, spacing: 2) {
                Text(
                    result.outcome == .valid
                        ? FL.t("ยืนยันการส่งมอบอาหารสำเร็จ", "Handover Confirmed")
                        : FL.t("ตรวจสอบสถานะ: \(result.outcome.rawValue)", "Status: \(result.outcome.rawValue)")
                )
                .font(.subheadline.bold())
                .foregroundStyle(FoodLoopColors.inkPrimary)
                Text(localizedVerificationMessage(for: result))
                    .font(.caption)
                    .foregroundStyle(FoodLoopColors.inkSecondary)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(result.outcome == .valid ? FoodLoopColors.mint : FoodLoopColors.cream)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func localizedVerificationMessage(for result: PickupVerificationResult) -> String {
        guard FL.isEnglish else { return result.message }
        switch result.outcome {
        case .valid: return "Pickup handover verified and store impact stats updated."
        case .alreadyUsed: return "This single-use QR pass has already been redeemed."
        case .expired: return "The pickup window for this reservation has expired."
        case .invalid: return "This QR code or reference is invalid for this store."
        }
    }

    // MARK: - Actions

    private func selectStage(_ newStage: FoodPreparationStage) {
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : FoodLoopSpring.snappy) {
            stage = newStage
        }
        simStore.setStage(newStage, for: reservation.id)
    }

    private func stopAutoPlay() {
        autoPlayTask?.cancel()
        autoPlayTask = nil
        isAutoPlaying = false
    }

    private func toggleAutoPlay() {
        if isAutoPlaying {
            stopAutoPlay()
            return
        }
        isAutoPlaying = true
        autoPlayTask = Task {
            if stage == .handedOver {
                selectStage(.orderReceived)
                try? await Task.sleep(for: .milliseconds(900))
            }
            while !Task.isCancelled, let next = stage.nextStage {
                try? await Task.sleep(for: .milliseconds(1600))
                guard !Task.isCancelled else { break }
                FoodLoopHaptics.selectionTick()
                selectStage(next)
            }
            if !Task.isCancelled {
                FoodLoopHaptics.successBurst()
            }
            isAutoPlaying = false
        }
    }

    private func runRealHandover(_ action: @escaping () async -> PickupVerificationResult?) async {
        isCommittingHandover = true
        defer { isCommittingHandover = false }
        if let result = await action() {
            withAnimation(FoodLoopSpring.bouncy) {
                committedResult = result
            }
            if result.outcome == .valid {
                FoodLoopHaptics.successBurst()
            } else {
                FoodLoopHaptics.warningBuzz()
            }
        }
    }
}
