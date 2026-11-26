import Foundation
import Observation

#if canImport(ActivityKit)
import ActivityKit
#endif

// MARK: - Live Activity Snapshot Model (UI & Test Observable)

public struct TrackedPickupLiveActivity: Identifiable, Equatable, Sendable {
    public var id: String { attributes.reservationId }
    public let activityId: String
    public let attributes: FoodLoopPickupActivityAttributes
    public var state: FoodLoopPickupActivityAttributes.ContentState
    public var isOSLiveActivityRunning: Bool

    public init(
        activityId: String,
        attributes: FoodLoopPickupActivityAttributes,
        state: FoodLoopPickupActivityAttributes.ContentState,
        isOSLiveActivityRunning: Bool
    ) {
        self.activityId = activityId
        self.attributes = attributes
        self.state = state
        self.isOSLiveActivityRunning = isOSLiveActivityRunning
    }
}

// MARK: - Native ActivityKit Coordinator for Lock Screen & Dynamic Island Pickup Tracking

/// Manages real iOS Lock Screen & Dynamic Island Live Activities (`ActivityKit`) for FoodLoop reservations.
/// Strictly Zero-PII: never exposes user identity or raw single-use QR secret tokens to the Lock Screen.
@MainActor
@Observable
public final class PickupLiveActivityManager {
    public static let shared = PickupLiveActivityManager()

    public private(set) var trackedActivities: [String: TrackedPickupLiveActivity] = [:]
    public private(set) var lastStatusNote: String?

    private struct SourceMetadata {
        let reservation: Reservation
        let etaMinutes: Int?
    }

    private var sourceMetadataByReservationId: [String: SourceMetadata] = [:]
    private let useSystemActivityKit: Bool

    public init(useSystemActivityKit: Bool? = nil) {
        if let useSystemActivityKit {
            self.useSystemActivityKit = useSystemActivityKit
        } else {
            self.useSystemActivityKit = Bundle.main.bundleIdentifier != nil
                && !ProcessInfo.processInfo.environment.keys.contains("XCTestConfigurationFilePath")
        }
        if self.useSystemActivityKit {
            reconcileRunningOSActivities()
        }
    }

    /// True when the user's iOS device permits Live Activities in Settings > FoodLoop.
    public var areActivitiesEnabledByOS: Bool {
        #if canImport(ActivityKit)
        if useSystemActivityKit {
            return ActivityAuthorizationInfo().areActivitiesEnabled
        }
        #endif
        return true
    }

    public var activeTrackedCount: Int {
        trackedActivities.values.filter { !$0.state.isCancelledOrExpired && !$0.state.isCompleted }.count
    }

    public func isTracking(reservationId: String) -> Bool {
        guard let item = trackedActivities[reservationId] else { return false }
        return !item.state.isCancelledOrExpired && !item.state.isCompleted
    }

    public func trackedSnapshot(for reservationId: String) -> TrackedPickupLiveActivity? {
        trackedActivities[reservationId]
    }

    // MARK: - Deep Link Parsing (`foodloop://pickup-pass?reservationId=...`)

    public nonisolated static func parseDeepLinkReservationId(from url: URL) -> String? {
        guard url.scheme?.lowercased() == "foodloop" else { return nil }
        let host = url.host?.lowercased() ?? ""
        guard host == "pickup-pass" || host == "pickup" else { return nil }
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return nil
        }
        let id = components.queryItems?
            .first(where: { $0.name == "reservationId" || $0.name == "id" })?
            .value?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let id, !id.isEmpty else { return nil }
        return id
    }

    // MARK: - Zero-PII Attribute & ContentState Builders

    public static func makeAttributes(for reservation: Reservation) -> FoodLoopPickupActivityAttributes {
        FoodLoopPickupActivityAttributes(
            reservationId: reservation.id,
            referenceCode: reservation.referenceCode,
            quantity: reservation.quantity,
            isFreeMeal: reservation.priceMode == .free,
            pickupStartAt: reservation.pickupStartAt,
            pickupEndAt: reservation.pickupEndAt
        )
    }

    public static func makeContentState(
        for reservation: Reservation,
        stage: FoodPreparationStage,
        status: FoodLoopPickupActivityStatus? = nil,
        etaMinutes: Int? = nil,
        language: AppLanguage? = nil,
        now: Date = Date()
    ) -> FoodLoopPickupActivityAttributes.ContentState {
        let activeLang = language ?? FoodLoopLanguageManager.shared.language
        let resolvedStatus: FoodLoopPickupActivityStatus
        if let status {
            resolvedStatus = status
        } else {
            switch reservation.status {
            case .confirmed:
                resolvedStatus = (stage == .handedOver) ? .pickedUp : .active
            case .pickedUp:
                resolvedStatus = .pickedUp
            case .cancelledBySeeker, .cancelledByProvider:
                resolvedStatus = .cancelled
            case .expired, .noShow:
                resolvedStatus = .expired
            }
        }

        let localizedTitle: String
        let localizedProvider: String
        let localizedInstructions: String

        if activeLang == .english {
            localizedTitle = FL.listingTitle(reservation.listingTitle, in: .english)
            localizedProvider = FL.providerName(reservation.providerName, in: .english)
            localizedInstructions = reservation.pickupInstructions.isEmpty
                ? "Pickup Counter"
                : Self.englishShortInstructions(reservation.pickupInstructions)
        } else {
            localizedTitle = reservation.listingTitle
            localizedProvider = reservation.providerName
            localizedInstructions = reservation.pickupInstructions
        }

        let effectiveStage = (resolvedStatus == .pickedUp) ? .handedOver : stage
        return FoodLoopPickupActivityAttributes.ContentState(
            stageRawValue: effectiveStage.rawValue,
            statusRawValue: resolvedStatus.rawValue,
            listingTitle: localizedTitle,
            providerName: localizedProvider,
            pickupInstructions: localizedInstructions,
            etaMinutes: etaMinutes,
            languageCode: activeLang.rawValue,
            updatedAt: now
        )
    }

    private static func englishShortInstructions(_ thaiInstructions: String) -> String {
        let lower = thaiInstructions.lowercased()
        if lower.contains("เคาน์เตอร์") || lower.contains("counter") {
            return "Front Pickup Counter"
        }
        if lower.contains("หน้าร้าน") || lower.contains("ทางเข้า") {
            return "Storefront Pickup Point"
        }
        if lower.contains("ชั้น") {
            return "FoodLoop Pickup Counter"
        }
        return "Show QR at Pickup Counter"
    }

    // MARK: - Start, Update, Complete, and End Lifecycle

    /// Starts a real iOS Live Activity on Dynamic Island & Lock Screen (or updates it in-place if already running).
    @discardableResult
    public func startOrUpdate(
        for reservation: Reservation,
        stage: FoodPreparationStage? = nil,
        etaMinutes: Int? = nil,
        now: Date = Date()
    ) async -> TrackedPickupLiveActivity? {
        guard reservation.status == .confirmed || reservation.status == .pickedUp else {
            await endActivity(forReservationId: reservation.id, finalStatus: .cancelled, immediate: true, now: now)
            return nil
        }

        let resolvedStage = stage ?? FoodPreparationSimulationStore.shared.stage(for: reservation)
        let resolvedETA = etaMinutes ?? sourceMetadataByReservationId[reservation.id]?.etaMinutes
        sourceMetadataByReservationId[reservation.id] = SourceMetadata(
            reservation: reservation,
            etaMinutes: resolvedETA
        )

        let attributes = Self.makeAttributes(for: reservation)
        let contentState = Self.makeContentState(
            for: reservation,
            stage: resolvedStage,
            etaMinutes: resolvedETA,
            now: now
        )
        let staleDate = max(reservation.pickupEndAt.addingTimeInterval(15 * 60), now.addingTimeInterval(60))

        #if canImport(ActivityKit)
        if useSystemActivityKit {
            if let existing = runningOSActivity(for: reservation.id) {
                let content = ActivityContent(state: contentState, staleDate: staleDate)
                await existing.update(content)
                let snapshot = TrackedPickupLiveActivity(
                    activityId: existing.id,
                    attributes: attributes,
                    state: contentState,
                    isOSLiveActivityRunning: true
                )
                trackedActivities[reservation.id] = snapshot
                lastStatusNote = FL.t(
                    "อัปเดต Dynamic Island & หน้าจอล็อกแล้ว",
                    "Dynamic Island & Lock Screen updated"
                )
                return snapshot
            }

            guard ActivityAuthorizationInfo().areActivitiesEnabled else {
                lastStatusNote = FL.t(
                    "กรุณาเปิด Live Activities ใน การตั้งค่า > FoodLoop",
                    "Enable Live Activities in Settings > FoodLoop"
                )
                return nil
            }

            do {
                let content = ActivityContent(state: contentState, staleDate: staleDate)
                let activity = try Activity<FoodLoopPickupActivityAttributes>.request(
                    attributes: attributes,
                    content: content,
                    pushType: nil
                )
                let snapshot = TrackedPickupLiveActivity(
                    activityId: activity.id,
                    attributes: attributes,
                    state: contentState,
                    isOSLiveActivityRunning: true
                )
                trackedActivities[reservation.id] = snapshot
                lastStatusNote = FL.t(
                    "ปักหมุดบน Dynamic Island & หน้าจอล็อกแล้ว ✓",
                    "Pinned to Dynamic Island & Lock Screen ✓"
                )
                return snapshot
            } catch {
                lastStatusNote = FL.t(
                    "เริ่ม Live Activity ไม่สำเร็จ: \(error.localizedDescription)",
                    "Couldn't start Live Activity: \(error.localizedDescription)"
                )
                return nil
            }
        }
        #endif

        // Deterministic in-memory path for XCTest verification
        let existingId = trackedActivities[reservation.id]?.activityId ?? "sim-live-\(reservation.id)"
        let snapshot = TrackedPickupLiveActivity(
            activityId: existingId,
            attributes: attributes,
            state: contentState,
            isOSLiveActivityRunning: true
        )
        trackedActivities[reservation.id] = snapshot
        lastStatusNote = FL.t(
            "ปักหมุดบน Dynamic Island & หน้าจอล็อกแล้ว ✓",
            "Pinned to Dynamic Island & Lock Screen ✓"
        )
        return snapshot
    }

    /// Synchronizes an operational kitchen stage change directly to any active Live Activity for this reservation.
    public func syncStage(
        _ stage: FoodPreparationStage,
        for reservationId: String,
        now: Date = Date()
    ) async {
        guard var current = trackedActivities[reservationId] else {
            #if canImport(ActivityKit)
            if useSystemActivityKit, let existing = runningOSActivity(for: reservationId) {
                var nextState = existing.content.state
                nextState.stageRawValue = stage.rawValue
                nextState.statusRawValue = (stage == .handedOver)
                    ? FoodLoopPickupActivityStatus.pickedUp.rawValue
                    : FoodLoopPickupActivityStatus.active.rawValue
                nextState.updatedAt = now
                let content = ActivityContent(state: nextState, staleDate: existing.attributes.pickupEndAt.addingTimeInterval(15 * 60))
                if stage == .handedOver {
                    await existing.end(content, dismissalPolicy: .immediate)
                } else {
                    await existing.update(content)
                }
            }
            #endif
            return
        }

        if let meta = sourceMetadataByReservationId[reservationId] {
            current.state = Self.makeContentState(
                for: meta.reservation,
                stage: stage,
                status: (stage == .handedOver) ? .pickedUp : .active,
                etaMinutes: meta.etaMinutes,
                now: now
            )
        } else {
            current.state.stageRawValue = stage.rawValue
            current.state.statusRawValue = (stage == .handedOver)
                ? FoodLoopPickupActivityStatus.pickedUp.rawValue
                : FoodLoopPickupActivityStatus.active.rawValue
            current.state.updatedAt = now
        }

        if stage == .handedOver {
            current.isOSLiveActivityRunning = false
        }
        trackedActivities[reservationId] = current

        #if canImport(ActivityKit)
        if useSystemActivityKit, let existing = runningOSActivity(for: reservationId) {
            let content = ActivityContent(
                state: current.state,
                staleDate: max(current.attributes.pickupEndAt.addingTimeInterval(15 * 60), now.addingTimeInterval(60))
            )
            if stage == .handedOver {
                await existing.end(content, dismissalPolicy: .immediate)
            } else {
                await existing.update(content)
            }
        }
        #endif
    }

    /// Transitions the Dynamic Island & Lock Screen tracker to the celebratory QR-Verified Handover state.
    public func markPickedUp(reservationId: String, now: Date = Date()) async {
        await syncStage(.handedOver, for: reservationId, now: now)
        lastStatusNote = FL.t(
            "อัปเดตสถานะรับอาหารสำเร็จบนหน้าจอล็อกแล้ว ✓",
            "Live Activity updated: Meal rescued ✓"
        )
    }

    /// Stops and dismisses a reservation's Live Activity (e.g., cancelled booking or user toggled off).
    public func endActivity(
        forReservationId reservationId: String,
        finalStatus: FoodLoopPickupActivityStatus = .cancelled,
        immediate: Bool = true,
        now: Date = Date()
    ) async {
        #if canImport(ActivityKit)
        if useSystemActivityKit {
            for activity in Activity<FoodLoopPickupActivityAttributes>.activities
                where activity.attributes.reservationId == reservationId
            {
                var finalState = activity.content.state
                finalState.statusRawValue = finalStatus.rawValue
                finalState.updatedAt = now
                let content = ActivityContent(state: finalState, staleDate: nil)
                await activity.end(
                    content,
                    dismissalPolicy: immediate ? .immediate : .after(now.addingTimeInterval(5 * 60))
                )
            }
        }
        #endif

        if immediate {
            trackedActivities.removeValue(forKey: reservationId)
            sourceMetadataByReservationId.removeValue(forKey: reservationId)
        } else if var existing = trackedActivities[reservationId] {
            existing.state.statusRawValue = finalStatus.rawValue
            existing.state.updatedAt = now
            existing.isOSLiveActivityRunning = false
            trackedActivities[reservationId] = existing
        }

        lastStatusNote = FL.t(
            "ปิดการติดตามบน Dynamic Island แล้ว",
            "Dynamic Island tracker stopped"
        )
    }

    /// Immediately ends all Live Activities (e.g., on Sign Out so another account's booking never lingers).
    public func endAllActivities(immediate: Bool = true) async {
        #if canImport(ActivityKit)
        if useSystemActivityKit {
            for activity in Activity<FoodLoopPickupActivityAttributes>.activities {
                await activity.end(nil, dismissalPolicy: immediate ? .immediate : .default)
            }
        }
        #endif
        trackedActivities.removeAll()
        sourceMetadataByReservationId.removeAll()
    }

    /// Re-localizes all active Live Activities immediately whenever the user toggles Thai ↔ English.
    public func refreshLanguageForActiveTrackers(now: Date = Date()) async {
        let activeIds = Array(trackedActivities.keys)
        for reservationId in activeIds {
            guard var snapshot = trackedActivities[reservationId] else { continue }
            if let meta = sourceMetadataByReservationId[reservationId] {
                let currentStage = FoodPreparationStage(rawValue: snapshot.state.stageRawValue) ?? .orderReceived
                snapshot.state = Self.makeContentState(
                    for: meta.reservation,
                    stage: currentStage,
                    status: snapshot.state.status,
                    etaMinutes: meta.etaMinutes,
                    now: now
                )
            } else {
                snapshot.state.languageCode = FoodLoopLanguageManager.shared.language.rawValue
                snapshot.state.updatedAt = now
            }
            trackedActivities[reservationId] = snapshot

            #if canImport(ActivityKit)
            if useSystemActivityKit, let existing = runningOSActivity(for: reservationId) {
                let content = ActivityContent(
                    state: snapshot.state,
                    staleDate: max(snapshot.attributes.pickupEndAt.addingTimeInterval(15 * 60), now.addingTimeInterval(60))
                )
                await existing.update(content)
            }
            #endif
        }
    }

    /// Reconciles already-running OS Live Activities when the app relaunches.
    public func reconcileRunningOSActivities() {
        #if canImport(ActivityKit)
        guard useSystemActivityKit else { return }
        for activity in Activity<FoodLoopPickupActivityAttributes>.activities {
            let id = activity.attributes.reservationId
            if activity.activityState == .active || activity.activityState == .stale {
                trackedActivities[id] = TrackedPickupLiveActivity(
                    activityId: activity.id,
                    attributes: activity.attributes,
                    state: activity.content.state,
                    isOSLiveActivityRunning: true
                )
            }
        }
        #endif
    }

    #if canImport(ActivityKit)
    private func runningOSActivity(for reservationId: String) -> Activity<FoodLoopPickupActivityAttributes>? {
        Activity<FoodLoopPickupActivityAttributes>.activities.first {
            $0.attributes.reservationId == reservationId
                && ($0.activityState == .active || $0.activityState == .stale)
        }
    }
    #endif
}
