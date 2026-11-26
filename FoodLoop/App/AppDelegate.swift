import UIKit

public final class AppDelegate: NSObject, UIApplicationDelegate {
    public func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        // Guaranteed to run BEFORE any SwiftUI @State or Firebase service access.
        FirebaseBootstrap.configureIfAvailable()
        FoodLoopPushNotificationService.shared.configureAtLaunch()
        return true
    }

    public func application(
        _ application: UIApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        Task { @MainActor in
            FoodLoopPushNotificationService.shared.didRegisterForRemoteNotifications(deviceToken: deviceToken)
        }
    }

    public func application(
        _ application: UIApplication,
        didFailToRegisterForRemoteNotificationsWithError error: Error
    ) {
        Task { @MainActor in
            FoodLoopPushNotificationService.shared.didFailToRegisterForRemoteNotifications(error: error)
        }
    }
}
