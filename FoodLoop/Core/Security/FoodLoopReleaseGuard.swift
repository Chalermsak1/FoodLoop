import Foundation

/// Centralized compile-time and runtime guardrails ensuring debug-only pilot/demo helpers
/// (instant demo portal login, client-side role quick-switching across seeded demo accounts,
/// and UI screenshot launch arguments) can NEVER execute in App Store Release builds.
public enum FoodLoopReleaseGuard {
    /// True only when compiled with `-D DEBUG`. Strictly `false` in Release / App Store builds.
    public static var isDebugBuild: Bool {
        #if DEBUG
        return true
        #else
        return false
        #endif
    }

    /// Permits 1-tap switching across seeded pilot accounts (Seeker ↔ Merchant ↔ Admin)
    /// strictly inside DEBUG builds running the local in-memory pilot engine.
    /// In Release builds, only server-verified providers (`hasServerVerifiedProviderAccess == true`)
    /// may switch between their own Seeker browsing view and approved Merchant store view.
    public static func canQuickSwitchWorkspace(
        isUsingLocalPilotEngine: Bool,
        hasServerVerifiedProviderAccess: Bool,
        isDebugBuild: Bool = Self.isDebugBuild
    ) -> Bool {
        if hasServerVerifiedProviderAccess {
            return true
        }
        return isDebugBuild && isUsingLocalPilotEngine
    }

    /// Permits 1-tap "Instant Demo" / "Merchant Demo" launch from WelcomeView
    /// strictly inside DEBUG builds running without live Firebase.
    public static func canLaunchInstantDemo(
        isUsingLocalPilotEngine: Bool,
        isDebugBuild: Bool = Self.isDebugBuild
    ) -> Bool {
        isDebugBuild && isUsingLocalPilotEngine
    }

    /// Permits pilot role elevation inside `quickSwitchWorkspace(to:)`.
    /// Never true in Release builds regardless of repository mode.
    public static func canSwitchToSeededPilotAccount(
        isUsingLocalPilotEngine: Bool,
        isDebugBuild: Bool = Self.isDebugBuild
    ) -> Bool {
        isDebugBuild && isUsingLocalPilotEngine
    }
}
