import AudioToolbox
import Foundation
import Observation

/// Minimal abstraction over system audio/haptic cues so KDS incoming-order alerts can be unit tested.
@MainActor
public protocol KDSAlertSoundPlaying: AnyObject {
    func playNewOrderChime()
    func playNewOrderHaptic()
}

/// Uses iOS `AudioToolbox` system chimes and tactile haptics so kitchen staff immediately notice
/// new incoming orders even across a noisy Bangkok kitchen counter.
@MainActor
public final class SystemKDSAlertSoundPlayer: KDSAlertSoundPlaying {
    public init() {}

    public func playNewOrderChime() {
        // System tri-tone / bell notification chime (1013 = Bell / 1007 = Tri-tone)
        AudioServicesPlaySystemSound(1013)
    }

    public func playNewOrderHaptic() {
        FoodLoopHaptics.successBurst()
    }
}

/// Tracks seen confirmed reservations across live KDS streams, plays audible chimes & strong haptics
/// whenever genuinely new customer orders arrive, and persists the store's mute preference.
@MainActor
@Observable
public final class KDSOrderAlertAudioManager {
    public static let shared = KDSOrderAlertAudioManager()

    private static let soundEnabledKey = "foodloop_kds_sound_enabled_v1"

    private let soundPlayer: any KDSAlertSoundPlaying
    private let defaults: UserDefaults?
    private var hasSeededInitialSnapshot: Bool = false
    private var seenConfirmedReservationIds: Set<String> = []

    public var isSoundEnabled: Bool {
        didSet {
            defaults?.set(isSoundEnabled, forKey: Self.soundEnabledKey)
        }
    }

    public private(set) var totalAlertsTriggered: Int = 0

    public init(
        soundPlayer: (any KDSAlertSoundPlaying)? = nil,
        defaults: UserDefaults? = .standard
    ) {
        self.soundPlayer = soundPlayer ?? SystemKDSAlertSoundPlayer()
        self.defaults = defaults
        if let defaults, defaults.object(forKey: Self.soundEnabledKey) != nil {
            self.isSoundEnabled = defaults.bool(forKey: Self.soundEnabledKey)
        } else {
            self.isSoundEnabled = true
        }
    }

    /// Resets seen order tracking when switching merchant accounts or signing out.
    public func resetSessionTracking() {
        hasSeededInitialSnapshot = false
        seenConfirmedReservationIds.removeAll()
    }

    /// Processes a live snapshot of provider reservations and returns any newly arrived confirmed orders.
    /// The initial hydration snapshot seeds the baseline silently so opening KDS never triggers false chimes.
    @discardableResult
    public func processReservationsSnapshot(_ reservations: [Reservation]) -> [Reservation] {
        let confirmed = reservations.filter { $0.status == .confirmed }
        if !hasSeededInitialSnapshot {
            seenConfirmedReservationIds = Set(confirmed.map(\.id))
            hasSeededInitialSnapshot = true
            return []
        }

        let newlyArrived = confirmed.filter { !seenConfirmedReservationIds.contains($0.id) }
        for order in confirmed {
            seenConfirmedReservationIds.insert(order.id)
        }

        if !newlyArrived.isEmpty {
            triggerAlertCue()
        }
        return newlyArrived
    }

    /// Plays the kitchen chime (if unmuted) and haptic feedback immediately.
    public func triggerAlertCue() {
        totalAlertsTriggered += 1
        soundPlayer.playNewOrderHaptic()
        if isSoundEnabled {
            soundPlayer.playNewOrderChime()
        }
    }
}
