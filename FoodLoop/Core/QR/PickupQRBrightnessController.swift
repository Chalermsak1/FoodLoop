import Foundation
import Observation
import UIKit

/// Minimal abstraction over iOS screen brightness so QR brightness boosting can be unit-tested cleanly.
@MainActor
public protocol ScreenBrightnessAdjusting: AnyObject {
    var brightness: CGFloat { get set }
}

/// Resolves the active `UIWindowScene.screen` without using deprecated `UIScreen.main` APIs.
@MainActor
public final class ActiveWindowScreenBrightnessAdapter: ScreenBrightnessAdjusting {
    public init() {}

    private var activeScreen: UIScreen? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.first(where: { $0.activationState == .foregroundActive })?.screen
            ?? scenes.first?.screen
    }

    public var brightness: CGFloat {
        get { activeScreen?.brightness ?? 0.5 }
        set { activeScreen?.brightness = min(max(newValue, 0.0), 1.0) }
    }
}

/// Lifecycle-safe screen brightness controller for Pickup QR passes:
/// boosts display brightness for reliable counter scanning (even outdoors or in Low Power Mode)
/// and guarantees restoring the user's prior brightness on dismiss, pickup completion, or app backgrounding.
@MainActor
@Observable
public final class PickupQRBrightnessController {
    private let adapter: any ScreenBrightnessAdjusting
    public private(set) var savedOriginalBrightness: CGFloat?
    public private(set) var isBoosted: Bool = false

    public init(adapter: (any ScreenBrightnessAdjusting)? = nil) {
        self.adapter = adapter ?? ActiveWindowScreenBrightnessAdapter()
    }

    /// Boosts screen brightness to at least `targetLevel` (never dimming if the user's screen is already brighter).
    public func boostForQR(targetLevel: CGFloat = 0.92) {
        let clampedTarget = min(max(targetLevel, 0.1), 1.0)
        let current = adapter.brightness
        if savedOriginalBrightness == nil {
            savedOriginalBrightness = current
        }
        if current < clampedTarget {
            adapter.brightness = clampedTarget
        }
        isBoosted = true
    }

    /// Boosts display to maximum brightness when the diner expands the full-screen zoomed QR modal.
    public func boostForZoomedQR() {
        boostForQR(targetLevel: 1.0)
    }

    /// Restores the saved pre-QR brightness level cleanly.
    public func restoreIfNeeded() {
        guard let original = savedOriginalBrightness else {
            isBoosted = false
            return
        }
        adapter.brightness = original
        savedOriginalBrightness = nil
        isBoosted = false
    }
}
