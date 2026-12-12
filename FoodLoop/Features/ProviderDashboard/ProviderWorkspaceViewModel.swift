import Foundation
import Observation

/// Shared @MainActor ViewModel powering BOTH iPhone Merchant and iPad FoodLoop Hub
/// (Spec Section 8.4: single shared business logic across iPhone & iPad).
@MainActor
@Observable
public final class ProviderWorkspaceViewModel {
    private let listingRepository: any ListingRepository
    private let reservationRepository: any ReservationRepository
    private let impactRepository: any ImpactRepository
    private let publishListingUseCase: PublishListingUseCase
    private let verifyPickupUseCase: VerifyPickupUseCase

    public private(set) var listings: [FoodListing] = []
    public private(set) var reservations: [Reservation] = []
    public private(set) var impact: ImpactSummary = .empty
    public private(set) var isLoading: Bool = false
    public private(set) var errorMessage: String?

    public struct KDSBatchAdvancementResult: Equatable, Sendable {
        public let updatedCount: Int
        public let notifiedReadyCount: Int
        public let targetStage: FoodPreparationStage?
        public let snapshot: FoodPreparationSimulationStore.BatchStageSnapshot

        public init(
            updatedCount: Int,
            notifiedReadyCount: Int,
            targetStage: FoodPreparationStage?,
            snapshot: FoodPreparationSimulationStore.BatchStageSnapshot
        ) {
            self.updatedCount = updatedCount
            self.notifiedReadyCount = notifiedReadyCount
            self.targetStage = targetStage
            self.snapshot = snapshot
        }
    }

    public private(set) var lastVerificationResult: PickupVerificationResult?
    public private(set) var isVerifyingPickup: Bool = false
    public private(set) var lastBatchSnapshot: FoodPreparationSimulationStore.BatchStageSnapshot?

    public init(dependencies: FoodLoopDependencies) {
        self.listingRepository = dependencies.listingRepository
        self.reservationRepository = dependencies.reservationRepository
        self.impactRepository = dependencies.impactRepository
        self.publishListingUseCase = dependencies.publishListingUseCase
        self.verifyPickupUseCase = dependencies.verifyPickupUseCase
    }

    public var activeListings: [FoodListing] {
        listings.filter { $0.derivedState() == .available }
    }

    public var pendingReservations: [Reservation] {
        reservations.filter { $0.status == .confirmed }
    }

    public var completedReservations: [Reservation] {
        reservations.filter { $0.status == .pickedUp }
    }

    public var totalReservedUnitsToday: Int {
        reservations
            .filter { $0.status == .confirmed || $0.status == .pickedUp }
            .reduce(0) { $0 + $1.quantity }
    }

    public var completionRatePercent: Int {
        let confirmedOrCompleted = reservations.filter { $0.status == .confirmed || $0.status == .pickedUp }.count
        guard confirmedOrCompleted > 0 else { return 0 }
        return Int((Double(completedReservations.count) / Double(confirmedOrCompleted) * 100.0).rounded())
    }

    public func observeWorkspace(ownerUid: String, providerId: String) async {
        isLoading = listings.isEmpty
        errorMessage = nil

        await withTaskGroup(of: Void.self) { group in
            group.addTask { @MainActor in
                do {
                    for try await items in self.listingRepository.observeProviderListings(ownerUid: ownerUid) {
                        self.listings = items
                        self.isLoading = false
                    }
                } catch is CancellationError {
                } catch {
                    self.errorMessage = FirebaseBootstrap.mapError(error).localizedDescription
                    self.isLoading = false
                }
            }

            group.addTask { @MainActor in
                do {
                    for try await queue in self.reservationRepository.observeProviderReservations(ownerUid: ownerUid) {
                        FoodPreparationSimulationStore.shared.syncFromServer(queue)
                        self.reservations = queue
                        await self.refreshImpact(providerId: providerId)
                    }
                } catch is CancellationError {
                } catch {
                    self.errorMessage = FirebaseBootstrap.mapError(error).localizedDescription
                }
            }
        }
    }

    /// One-shot pull-to-refresh sync for Merchant Dashboard and Live KDS boards.
    public func refreshWorkspace(ownerUid: String, providerId: String) async {
        errorMessage = nil
        let listingRepo = listingRepository
        let resRepo = reservationRepository

        async let listingsFetch: [FoodListing]? = {
            do {
                for try await items in listingRepo.observeProviderListings(ownerUid: ownerUid) {
                    return items
                }
            } catch {}
            return nil
        }()
        async let reservationsFetch: [Reservation]? = {
            do {
                for try await queue in resRepo.observeProviderReservations(ownerUid: ownerUid) {
                    return queue
                }
            } catch {}
            return nil
        }()
        async let impactRefresh: Void = refreshImpact(providerId: providerId)

        let (fetchedListings, fetchedReservations, _) = await (listingsFetch, reservationsFetch, impactRefresh)
        if let fetchedListings {
            self.listings = fetchedListings
            self.isLoading = false
        }
        if let fetchedReservations {
            FoodPreparationSimulationStore.shared.syncFromServer(fetchedReservations)
            self.reservations = fetchedReservations
        }
    }

    public func refreshImpact(providerId: String) async {
        if let summary = try? await impactRepository.fetchProviderImpact(providerId: providerId) {
            self.impact = summary
        }
    }

    public func togglePauseListing(_ listing: FoodListing) async {
        let nextStatus: ListingStatus = listing.status == .paused ? .published : .paused
        do {
            _ = try await listingRepository.updateListing(
                id: listing.id,
                totalQuantity: nil,
                status: nextStatus,
                reason: nextStatus == .paused ? "ร้านค้าหยุดพักรายการชั่วคราว" : "เปิดรับรายการอีกครั้ง"
            )
        } catch {
            errorMessage = FirebaseBootstrap.mapError(error).localizedDescription
        }
    }

    public func updateListingQuantity(_ listing: FoodListing, newTotal: Int) async {
        do {
            _ = try await listingRepository.updateListing(
                id: listing.id,
                totalQuantity: newTotal,
                status: nil,
                reason: "ปรับจำนวนอาหารโดยร้านค้า"
            )
        } catch {
            errorMessage = FirebaseBootstrap.mapError(error).localizedDescription
        }
    }

    public func verifyScannedPayload(_ payload: String, providerId: String) async {
        guard !isVerifyingPickup else { return }
        isVerifyingPickup = true
        defer { isVerifyingPickup = false }

        do {
            let result = try await verifyPickupUseCase.verifyScannedPayload(payload)
            lastVerificationResult = result
            if result.outcome == .valid {
                if let receipt = result.receipt {
                    FoodPreparationSimulationStore.shared.setStage(.handedOver, for: receipt.reservationId)
                    await PickupLiveActivityManager.shared.markPickedUp(reservationId: receipt.reservationId)
                }
                await refreshImpact(providerId: providerId)
            }
        } catch {
            lastVerificationResult = PickupVerificationResult(
                outcome: .invalid,
                message: FirebaseBootstrap.mapError(error).localizedDescription,
                receipt: nil
            )
        }
    }

    public func verifyManualReference(_ referenceCode: String, providerId: String) async {
        guard !isVerifyingPickup else { return }
        isVerifyingPickup = true
        defer { isVerifyingPickup = false }

        do {
            let result = try await verifyPickupUseCase.verifyManualReference(referenceCode)
            lastVerificationResult = result
            if result.outcome == .valid {
                if let receipt = result.receipt {
                    FoodPreparationSimulationStore.shared.setStage(.handedOver, for: receipt.reservationId)
                    await PickupLiveActivityManager.shared.markPickedUp(reservationId: receipt.reservationId)
                }
                await refreshImpact(providerId: providerId)
            }
        } catch {
            lastVerificationResult = PickupVerificationResult(
                outcome: .invalid,
                message: FirebaseBootstrap.mapError(error).localizedDescription,
                receipt: nil
            )
        }
    }

    public func clearLastVerification() {
        lastVerificationResult = nil
    }

    // MARK: - Phase 2: Quick-Post Templates, Surprise Bags & Live KDS Operations

    @discardableResult
    public func quickPublishFromTemplate(
        _ template: MerchantListingTemplate,
        providerId: String,
        quantity: Int,
        pickupWindowMinutes: Int,
        storageAttestation: Bool,
        templateStore: MerchantTemplateStore? = nil
    ) async throws -> FoodListing {
        let store = templateStore ?? .shared
        let input = template.makeFreshPublishInput(
            providerId: providerId,
            quantityOverride: quantity,
            pickupWindowMinutesOverride: pickupWindowMinutes,
            storageAttestation: storageAttestation
        )
        let published = try await publishListingUseCase.execute(input)
        store.recordPublished(template: template)
        return published
    }

    /// Advances a confirmed order to the next kitchen KDS stage and triggers a local ready-at-counter
    /// alert when the order reaches `.readyAtCounter`.
    @discardableResult
    public func advanceKDSStage(
        for reservation: Reservation,
        simStore: FoodPreparationSimulationStore? = nil,
        notificationManager: PickupNotificationManager? = nil
    ) async -> FoodPreparationStage {
        let resolvedSimStore = simStore ?? .shared
        let resolvedNotifications = notificationManager ?? .shared
        let next = resolvedSimStore.advanceStage(for: reservation)
        let repo = self.reservationRepository
        Task {
            try? await repo.updateReservationPrepStage(
                reservationId: reservation.id,
                stageKey: next.backendStageKey,
                note: nil
            )
        }
        if next == .readyAtCounter {
            _ = await resolvedNotifications.sendInstantReadyPreviewAlert(for: reservation)
        }
        return next
    }

    /// Batch-accepts all newly received incoming orders into the kitchen prep stage.
    @discardableResult
    public func acceptAllIncomingKDSOrders(
        simStore: FoodPreparationSimulationStore? = nil
    ) -> Int {
        let resolvedSimStore = simStore ?? .shared
        var entries: [FoodPreparationSimulationStore.BatchStageEntry] = []
        for res in pendingReservations where resolvedSimStore.stage(for: res) == .orderReceived {
            entries.append(.init(reservationId: res.id, previousStage: .orderReceived))
            resolvedSimStore.setStage(.preparingInKitchen, for: res.id)
            let repo = self.reservationRepository
            let resId = res.id
            Task {
                try? await repo.updateReservationPrepStage(
                    reservationId: resId,
                    stageKey: FoodPreparationStage.preparingInKitchen.backendStageKey,
                    note: "kds_batch_accept"
                )
            }
        }
        if !entries.isEmpty {
            lastBatchSnapshot = .init(entries: entries)
        }
        return entries.count
    }

    /// Peak-hour Batch Advancement: simultaneously updates multiple selected KDS orders either to
    /// their next kitchen stage (`targetStage == nil`) or directly to a specified target stage
    /// (capped at `.readyAtCounter` so final QR handover is never bypassed).
    /// Automatically dispatches ready-for-pickup notifications & Live Activity updates, and
    /// captures an Undo snapshot in `lastBatchSnapshot`.
    @discardableResult
    public func batchAdvanceKDSOrders(
        reservationIds: Set<String>,
        targetStage: FoodPreparationStage? = nil,
        simStore: FoodPreparationSimulationStore? = nil,
        notificationManager: PickupNotificationManager? = nil
    ) async -> KDSBatchAdvancementResult {
        let resolvedSimStore = simStore ?? .shared
        let resolvedNotifications = notificationManager ?? .shared
        let cappedTarget = targetStage.map {
            $0.rawValue > FoodPreparationStage.readyAtCounter.rawValue ? .readyAtCounter : $0
        }

        var entries: [FoodPreparationSimulationStore.BatchStageEntry] = []
        var readyAlerts = 0

        for res in pendingReservations where reservationIds.contains(res.id) {
            let current = resolvedSimStore.stage(for: res)
            guard current.rawValue < FoodPreparationStage.readyAtCounter.rawValue else { continue }

            let destination: FoodPreparationStage
            if let cappedTarget {
                guard cappedTarget.rawValue > current.rawValue else { continue }
                destination = cappedTarget
            } else {
                guard let next = current.nextStage,
                      next.rawValue <= FoodPreparationStage.readyAtCounter.rawValue else { continue }
                destination = next
            }

            entries.append(.init(reservationId: res.id, previousStage: current))
            resolvedSimStore.setStage(destination, for: res.id)
            let repo = self.reservationRepository
            let resId = res.id
            let stageKey = destination.backendStageKey
            Task {
                try? await repo.updateReservationPrepStage(
                    reservationId: resId,
                    stageKey: stageKey,
                    note: "kds_batch_advance"
                )
            }

            if destination == .readyAtCounter {
                _ = await resolvedNotifications.sendInstantReadyPreviewAlert(for: res)
                readyAlerts += 1
            }
        }

        let snapshot = FoodPreparationSimulationStore.BatchStageSnapshot(entries: entries)
        if !entries.isEmpty {
            lastBatchSnapshot = snapshot
        }

        return KDSBatchAdvancementResult(
            updatedCount: entries.count,
            notifiedReadyCount: readyAlerts,
            targetStage: cappedTarget,
            snapshot: snapshot
        )
    }

    /// Peak-hour Stage-Lane Sweep: advances every confirmed order currently in `sourceStage`
    /// directly to `targetStage` (e.g. Preparing → Safety Checked, or Safety Checked → Ready at Counter).
    @discardableResult
    public func batchAdvanceStageGroup(
        from sourceStage: FoodPreparationStage,
        to targetStage: FoodPreparationStage,
        simStore: FoodPreparationSimulationStore? = nil,
        notificationManager: PickupNotificationManager? = nil
    ) async -> KDSBatchAdvancementResult {
        let resolvedSimStore = simStore ?? .shared
        let matchingIds = Set(
            pendingReservations
                .filter { resolvedSimStore.stage(for: $0) == sourceStage }
                .map(\.id)
        )
        return await batchAdvanceKDSOrders(
            reservationIds: matchingIds,
            targetStage: targetStage,
            simStore: resolvedSimStore,
            notificationManager: notificationManager
        )
    }

    /// Reverts the most recent batch advancement operation in 1 tap (protects staff against peak-hour mis-taps).
    @discardableResult
    public func undoLastBatchAdvancement(
        simStore: FoodPreparationSimulationStore? = nil
    ) -> Int {
        guard let snapshot = lastBatchSnapshot else { return 0 }
        let resolvedSimStore = simStore ?? .shared
        let restored = resolvedSimStore.restoreBatchSnapshot(snapshot)
        lastBatchSnapshot = nil
        return restored
    }

    public func kdsDetailedStageCounts(
        simStore: FoodPreparationSimulationStore? = nil
    ) -> (incoming: Int, preparing: Int, safetyChecked: Int, ready: Int) {
        let resolvedSimStore = simStore ?? .shared
        var incoming = 0
        var preparing = 0
        var safetyChecked = 0
        var ready = 0
        for res in pendingReservations {
            switch resolvedSimStore.stage(for: res) {
            case .orderReceived:
                incoming += 1
            case .preparingInKitchen:
                preparing += 1
            case .safetyCheckedAndPacked:
                safetyChecked += 1
            case .readyAtCounter, .handedOver:
                ready += 1
            }
        }
        return (incoming, preparing, safetyChecked, ready)
    }

    public func kdsStageCounts(
        simStore: FoodPreparationSimulationStore? = nil
    ) -> (incoming: Int, preparing: Int, ready: Int) {
        let detailed = kdsDetailedStageCounts(simStore: simStore)
        return (detailed.incoming, detailed.preparing + detailed.safetyChecked, detailed.ready)
    }

    /// Marks an uncollected / overdue reservation as No-Show, returns its stock to the live listing,
    /// clears offline QR & Dynamic Island tracking, and triggers Waitlist Rescue Alerts if anyone is waiting.
    @discardableResult
    public func markNoShowAndRelist(
        _ reservation: Reservation,
        providerId: String,
        simStore: FoodPreparationSimulationStore? = nil,
        engagementStore: DinerEngagementStore? = nil,
        notificationManager: PickupNotificationManager? = nil
    ) async -> Reservation? {
        let resolvedSimStore = simStore ?? .shared
        let resolvedEngagement = engagementStore ?? .shared
        let resolvedNotifications = notificationManager ?? .shared

        do {
            let updated = try await reservationRepository.cancelReservation(
                id: reservation.id,
                reason: "ไม่มารับตามเวลา (No-Show · ร้านเปิดรับสิทธิ์ใหม่)",
                requestId: "noshow-\(reservation.id)-\(Int(Date().timeIntervalSince1970))"
            )
            OfflinePickupPassCache.shared.remove(reservationId: reservation.id)
            resolvedNotifications.cancelReminders(forReservationId: reservation.id)
            resolvedSimStore.reset(reservationId: reservation.id)
            await PickupLiveActivityManager.shared.endActivity(
                forReservationId: reservation.id,
                finalStatus: .expired,
                immediate: true
            )
            _ = await resolvedEngagement.notifyWaitlistIfStockReturned(
                listingId: reservation.listingId,
                listingTitle: reservation.listingTitle,
                providerName: reservation.providerName,
                notificationManager: resolvedNotifications
            )
            await refreshImpact(providerId: providerId)
            return updated
        } catch {
            errorMessage = FirebaseBootstrap.mapError(error).localizedDescription
            return nil
        }
    }

    /// Executes a Scheduled Recurring Daily Surplus Drop immediately, marks it triggered,
    /// and dispatches a Fresh Drop alert if the user is following this store.
    @discardableResult
    public func triggerRecurringDrop(
        _ schedule: RecurringDropSchedule,
        providerName: String,
        automationStore: MerchantAutomationStore? = nil,
        engagementStore: DinerEngagementStore? = nil,
        notificationManager: PickupNotificationManager? = nil
    ) async throws -> FoodListing {
        let autoStore = automationStore ?? .shared
        let engStore = engagementStore ?? .shared
        let notifier = notificationManager ?? .shared

        let template = schedule.makeTemplate()
        let published = try await quickPublishFromTemplate(
            template,
            providerId: schedule.providerId,
            quantity: schedule.quantity,
            pickupWindowMinutes: schedule.pickupWindowMinutes,
            storageAttestation: true
        )
        autoStore.markScheduleTriggered(id: schedule.id, providerId: schedule.providerId)
        if engStore.isFollowing(providerId: schedule.providerId) {
            _ = await notifier.sendFollowedStoreDropAlert(
                providerId: schedule.providerId,
                providerName: providerName,
                listingTitle: published.title
            )
        }
        return published
    }
}
