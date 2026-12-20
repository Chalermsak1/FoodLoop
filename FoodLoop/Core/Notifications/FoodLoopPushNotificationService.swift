import Foundation
import Observation
import UIKit
import UserNotifications

/// Typed deep-link target parsed from local notification taps.
public enum PushDeepLinkTarget: Equatable, Sendable {
    case reservation(id: String)
    case listing(id: String)
}

/// Manages local notifications (`UserNotifications`), foreground banner presentation,
/// and notification tap deep-link routing 100% on-device with zero external network calls.
@MainActor
@Observable
public final class FoodLoopPushNotificationService: NSObject {
    public static let shared = FoodLoopPushNotificationService()

    public private(set) var apnsDeviceTokenHex: String?
    public private(set) var fcmRegistrationToken: String?
    public private(set) var isRegisteredWithBackend: Bool = false
    public private(set) var lastSyncedUid: String?
    public private(set) var lastSyncError: String?

    /// Invoked on `@MainActor` when the user taps a notification carrying a reservation or listing payload.
    public var onDeepLinkTarget: ((PushDeepLinkTarget) -> Void)?

    private let defaults: UserDefaults
    private let deviceIdStorageKey = "foodloop.push.device.id.v1"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        super.init()
    }

    /// Stable, privacy-preserving per-install identifier (zero IDFA / hardware fingerprinting).
    public var deviceId: String {
        if let existing = defaults.string(forKey: deviceIdStorageKey), !existing.isEmpty {
            return existing
        }
        let fresh = "ios_\(UUID().uuidString.lowercased())"
        defaults.set(fresh, forKey: deviceIdStorageKey)
        return fresh
    }

    private var canAccessSystemNotificationAPIs: Bool {
        Bundle.main.bundleIdentifier != nil
            && !ProcessInfo.processInfo.environment.keys.contains("XCTestConfigurationFilePath")
    }

    /// Must be invoked once from `AppDelegate.application(_:didFinishLaunchingWithOptions:)`.
    public func configureAtLaunch() {
        guard canAccessSystemNotificationAPIs else { return }
        UNUserNotificationCenter.current().delegate = self
    }

    /// Requests local notification authorization for pickup countdowns and ready alerts.
    @discardableResult
    public func requestAuthorizationAndRegister() async -> Bool {
        guard canAccessSystemNotificationAPIs else { return false }
        return await PickupNotificationManager.shared.requestPermissionIfNeeded()
    }

    public func didRegisterForRemoteNotifications(deviceToken: Data) {
        apnsDeviceTokenHex = Self.hexString(from: deviceToken)
    }

    public func didFailToRegisterForRemoteNotifications(error: Error) {
        lastSyncError = error.localizedDescription
    }

    public func didReceiveFCMToken(_ token: String?) {
        guard let token, !token.isEmpty else { return }
        fcmRegistrationToken = token
    }

    public func syncDeviceRegistration(forUid uid: String) async {
        lastSyncedUid = uid
        if canAccessSystemNotificationAPIs {
            await PickupNotificationManager.shared.refreshAuthorizationStatus()
        }
        isRegisteredWithBackend = false
    }

    public func unregisterDevice(forUid uid: String?) async {
        _ = uid
        lastSyncedUid = nil
        isRegisteredWithBackend = false
    }

    // MARK: - Store Drop Topic Helpers

    public nonisolated static func storeDropTopicName(forProviderId providerId: String) -> String {
        let sanitized = providerId.filter { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" }
        return "store_drop_\(sanitized.isEmpty ? "default" : sanitized)"
    }

    public func subscribeToStoreDropTopic(providerId: String) {
        _ = Self.storeDropTopicName(forProviderId: providerId)
    }

    public func unsubscribeFromStoreDropTopic(providerId: String) {
        _ = Self.storeDropTopicName(forProviderId: providerId)
    }

    // MARK: - Pure Testable Helpers

    public nonisolated static func hexString(from deviceToken: Data) -> String {
        deviceToken.map { String(format: "%02x", $0) }.joined()
    }

    public nonisolated static func parseDeepLinkPayload(
        from userInfo: [AnyHashable: Any]
    ) -> PushDeepLinkTarget? {
        if let reservationId = userInfo["reservationId"] as? String, !reservationId.isEmpty {
            return .reservation(id: reservationId)
        }
        if let listingId = userInfo["listingId"] as? String, !listingId.isEmpty {
            return .listing(id: listingId)
        }
        if let urlString = userInfo["deepLink"] as? String,
           let url = URL(string: urlString),
           let reservationId = PickupLiveActivityManager.parseDeepLinkReservationId(from: url)
        {
            return .reservation(id: reservationId)
        }
        return nil
    }
}

extension FoodLoopPushNotificationService: UNUserNotificationCenterDelegate {
    nonisolated public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound, .badge]
    }

    nonisolated public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let userInfo = response.notification.request.content.userInfo
        guard let target = Self.parseDeepLinkPayload(from: userInfo) else { return }
        await MainActor.run {
            self.onDeepLinkTarget?(target)
        }
    }
}
