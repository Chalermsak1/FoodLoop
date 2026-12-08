import FirebaseFirestore
import Foundation
import Observation
import UIKit
import UserNotifications

#if canImport(FirebaseMessaging)
import FirebaseMessaging
#endif

/// Typed deep-link target parsed from remote push (APNs / FCM) or local notification taps.
public enum PushDeepLinkTarget: Equatable, Sendable {
    case reservation(id: String)
    case listing(id: String)
}

/// Manages remote push notifications (APNs + optional Firebase Cloud Messaging SDK bridge),
/// foreground notification presentation, notification tap deep-link routing, and Firestore
/// device-token persistence at `users/{uid}/devices/{deviceId}` (strictly owner-scoped).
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
        #if canImport(FirebaseMessaging)
        if FirebaseBootstrap.isFirebaseConfigured {
            Messaging.messaging().delegate = self
        }
        #endif
    }

    /// Requests notification authorization and registers with APNs so live push alerts work.
    @discardableResult
    public func requestAuthorizationAndRegister() async -> Bool {
        guard canAccessSystemNotificationAPIs else { return false }
        let granted = await PickupNotificationManager.shared.requestPermissionIfNeeded()
        if granted {
            UIApplication.shared.registerForRemoteNotifications()
        }
        return granted
    }

    /// Called by `AppDelegate.application(_:didRegisterForRemoteNotificationsWithDeviceToken:)`.
    public func didRegisterForRemoteNotifications(deviceToken: Data) {
        let hex = Self.hexString(from: deviceToken)
        apnsDeviceTokenHex = hex

        #if canImport(FirebaseMessaging)
        if FirebaseBootstrap.isFirebaseConfigured {
            Messaging.messaging().apnsToken = deviceToken
        }
        #endif

        if let uid = lastSyncedUid {
            Task { await persistDeviceDocument(forUid: uid) }
        }
    }

    /// Called by `AppDelegate.application(_:didFailToRegisterForRemoteNotificationsWithError:)`.
    public func didFailToRegisterForRemoteNotifications(error: Error) {
        lastSyncError = error.localizedDescription
    }

    /// Called when FirebaseMessaging issues or refreshes an FCM registration token.
    public func didReceiveFCMToken(_ token: String?) {
        guard let token, !token.isEmpty else { return }
        fcmRegistrationToken = token
        if let uid = lastSyncedUid {
            Task { await persistDeviceDocument(forUid: uid) }
        }
    }

    /// Synchronizes the current user's push token registration with Firestore (`users/{uid}/devices/{deviceId}`).
    /// Safe no-op in Pilot mode (when `GoogleService-Info.plist` is not configured).
    public func syncDeviceRegistration(forUid uid: String) async {
        lastSyncedUid = uid

        if canAccessSystemNotificationAPIs {
            await PickupNotificationManager.shared.refreshAuthorizationStatus()
            if PickupNotificationManager.shared.isAuthorized {
                UIApplication.shared.registerForRemoteNotifications()
            }
            #if canImport(FirebaseMessaging)
            if FirebaseBootstrap.isFirebaseConfigured {
                if let token = try? await Messaging.messaging().token(), !token.isEmpty {
                    fcmRegistrationToken = token
                }
            }
            #endif
        }

        await persistDeviceDocument(forUid: uid)
    }

    /// Removes the device token record on sign-out or account deletion so no stale pushes fire.
    public func unregisterDevice(forUid uid: String?) async {
        let targetUid = uid ?? lastSyncedUid
        lastSyncedUid = nil
        isRegisteredWithBackend = false

        guard let targetUid,
              !targetUid.isEmpty,
              FirebaseBootstrap.isFirebaseConfigured
        else { return }

        do {
            try await Firestore.firestore()
                .collection("users")
                .document(targetUid)
                .collection("devices")
                .document(deviceId)
                .delete()
        } catch {
            // Non-fatal: account deletion Cloud Function also sweeps devices subcollection server-side.
            lastSyncError = error.localizedDescription
        }
    }

    private func persistDeviceDocument(forUid uid: String) async {
        guard FirebaseBootstrap.isFirebaseConfigured else {
            isRegisteredWithBackend = false
            return
        }

        let notificationsEnabled = PickupNotificationManager.shared.isAuthorized
        let hasToken = (fcmRegistrationToken != nil) || (apnsDeviceTokenHex != nil)
        // Only write to Firestore when we have a real token or are recording an explicit opt-out.
        guard hasToken || !notificationsEnabled else { return }

        let platform = UIDevice.current.userInterfaceIdiom == .pad ? "ipados" : "ios"
        let appVersion = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0"
        let locale = FoodLoopLanguageManager.shared.language == .english ? "en" : "th"

        var payload: [String: Any] = [
            "deviceId": deviceId,
            "platform": platform,
            "appVersion": String(appVersion.prefix(40)),
            "locale": locale,
            "notificationsEnabled": notificationsEnabled && hasToken,
            "updatedAt": FieldValue.serverTimestamp()
        ]
        payload["fcmToken"] = fcmRegistrationToken ?? NSNull()
        payload["apnsToken"] = apnsDeviceTokenHex ?? NSNull()

        do {
            try await Firestore.firestore()
                .collection("users")
                .document(uid)
                .collection("devices")
                .document(deviceId)
                .setData(payload, merge: false)
            isRegisteredWithBackend = true
            lastSyncError = nil
        } catch {
            isRegisteredWithBackend = false
            lastSyncError = error.localizedDescription
        }
    }

    // MARK: - Store Fresh-Drop FCM Topic Subscriptions

    public nonisolated static func storeDropTopicName(forProviderId providerId: String) -> String {
        let sanitized = providerId.filter { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" }
        return "store_drop_\(sanitized.isEmpty ? "default" : sanitized)"
    }

    public func subscribeToStoreDropTopic(providerId: String) {
        let topic = Self.storeDropTopicName(forProviderId: providerId)
        #if canImport(FirebaseMessaging)
        if canAccessSystemNotificationAPIs && FirebaseBootstrap.isFirebaseConfigured {
            Messaging.messaging().subscribe(toTopic: topic) { _ in }
        }
        #else
        _ = topic
        #endif
    }

    public func unsubscribeFromStoreDropTopic(providerId: String) {
        let topic = Self.storeDropTopicName(forProviderId: providerId)
        #if canImport(FirebaseMessaging)
        if canAccessSystemNotificationAPIs && FirebaseBootstrap.isFirebaseConfigured {
            Messaging.messaging().unsubscribe(fromTopic: topic) { _ in }
        }
        #else
        _ = topic
        #endif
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

#if canImport(FirebaseMessaging)
extension FoodLoopPushNotificationService: MessagingDelegate {
    nonisolated public func messaging(
        _ messaging: Messaging,
        didReceiveRegistrationToken fcmToken: String?
    ) {
        Task { @MainActor in
            self.didReceiveFCMToken(fcmToken)
        }
    }
}
#endif
