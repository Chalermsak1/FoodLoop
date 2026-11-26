import SwiftUI
import TipKit

@main
public struct FoodLoopApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var session: AppSessionViewModel

    public init() {
        // Strictly configure Firebase BEFORE constructing repositories or ViewModels.
        FirebaseBootstrap.configureIfAvailable()
        FoodLoopTipKitManager.configureIfNeeded()
        let dependencies = FoodLoopDependencies.makeLiveOrPilot()
        _session = State(initialValue: AppSessionViewModel(dependencies: dependencies))
    }

    public var body: some Scene {
        WindowGroup {
            AppRouter(session: session)
                .tint(FoodLoopColors.forest)
                .environment(\.locale, FoodLoopLanguageManager.shared.language.locale)
                .onOpenURL { url in
                    session.handleIncomingURL(url)
                }
        }
    }
}
