import UIKit

public final class AppDelegate: NSObject, UIApplicationDelegate {
    public func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        // Guaranteed to run BEFORE any SwiftUI @State or Firebase service access.
        FirebaseBootstrap.configureIfAvailable()
        return true
    }
}
