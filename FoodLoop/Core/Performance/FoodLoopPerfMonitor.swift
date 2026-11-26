import Foundation
import os
import SwiftUI

/// Lightweight `OSSignposter` performance instrumentation for Xcode Instruments
/// (Points of Interest / Signposts) and cold-start / hot-path latency budgets.
public enum FoodLoopPerfMonitor {
    public static let subsystem = "com.foodloop.app"
    public static let logger = Logger(subsystem: subsystem, category: "Performance")
    public static let signposter = OSSignposter(logger: logger)

    public static func begin(_ name: StaticString) -> OSSignpostIntervalState {
        let id = signposter.makeSignpostID()
        return signposter.beginInterval(name, id: id)
    }

    public static func end(_ name: StaticString, _ state: OSSignpostIntervalState) {
        signposter.endInterval(name, state)
    }

    public static func event(_ name: StaticString, message: String = "") {
        if message.isEmpty {
            signposter.emitEvent(name)
        } else {
            signposter.emitEvent(name, "\(message, privacy: .public)")
        }
    }

    @inline(__always)
    public static func measure<T>(_ name: StaticString, _ work: () throws -> T) rethrows -> T {
        let state = begin(name)
        defer { end(name, state) }
        return try work()
    }
}

/// Battery- & visibility-aware frame-rate budget helper for `TimelineView` and 3D `RealityKit` loops.
public enum FoodLoopMotionBudget {
    /// Returns `true` only when the app is actively foregrounded and Reduce Motion is disabled.
    public static func shouldAnimate(scenePhase: ScenePhase, reduceMotion: Bool) -> Bool {
        scenePhase == .active && !reduceMotion
    }

    /// Computes a power-aware minimum animation interval (automatically steps down under Low Power Mode).
    public static func frameInterval(
        standardFPS: Double = 60.0,
        lowPowerFPS: Double = 24.0,
        isLowPowerMode: Bool = ProcessInfo.processInfo.isLowPowerModeEnabled
    ) -> TimeInterval {
        let fps = max(1.0, isLowPowerMode ? lowPowerFPS : standardFPS)
        return 1.0 / fps
    }
}
