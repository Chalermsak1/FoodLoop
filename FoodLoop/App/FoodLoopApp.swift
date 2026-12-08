import SwiftUI
import TipKit

@main
public struct FoodLoopApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var session: AppSessionViewModel

    public init() {
        let coldStart = FoodLoopPerfMonitor.begin("AppColdStart")
        // Strictly configure Firebase BEFORE constructing repositories or ViewModels.
        FirebaseBootstrap.configureIfAvailable()
        let dependencies = FoodLoopDependencies.makeLiveOrPilot()
        _session = State(initialValue: AppSessionViewModel(dependencies: dependencies))
        FoodLoopPerfMonitor.end("AppColdStart", coldStart)
    }

    public var body: some Scene {
        WindowGroup {
            AppRouter(session: session)
                .tint(FoodLoopColors.forest)
                .preferredColorScheme(FoodLoopAppearanceManager.shared.effectiveColorScheme)
                .environment(\.locale, FoodLoopLanguageManager.shared.language.locale)
                .task(priority: .utility) {
                    // Defer non-critical TipKit configuration until after the first frame paints.
                    FoodLoopTipKitManager.configureIfNeeded()
                }
                .onOpenURL { url in
                    session.handleIncomingURL(url)
                }
        }
    }
}
