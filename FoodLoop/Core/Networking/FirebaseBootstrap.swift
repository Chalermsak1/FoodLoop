import Foundation
import Observation

/// Unified domain errors surfaced to ViewModels and UI.
public enum FoodLoopError: LocalizedError, Equatable, Sendable {
    case unauthenticated
    case permissionDenied(String)
    case invalidInput(String)
    case preconditionFailed(String)
    case notFound(String)
    case offline
    case unexpected(String)

    public var errorDescription: String? {
        switch self {
        case .unauthenticated:
            return "Please sign in before performing this action."
        case .permissionDenied(let msg),
             .invalidInput(let msg),
             .preconditionFailed(let msg),
             .notFound(let msg),
             .unexpected(let msg):
            return msg
        case .offline:
            return "Running in offline on-device mode."
        }
    }
}

/// Offline-first native bootstrap container for the Student App Challenge build.
/// Runs 100% on-device with zero external network or third-party SDK dependencies.
public enum FirebaseBootstrap {
    public private(set) static var isFirebaseConfigured: Bool = false

    public static func configureIfAvailable() {
        isFirebaseConfigured = false
    }

    public static func mapError(_ error: Error) -> FoodLoopError {
        if let fl = error as? FoodLoopError {
            return fl
        }
        return .unexpected(error.localizedDescription)
    }
}

/// Local connectivity status container.
/// In the 100% offline Student App Challenge build, all operations execute natively on-device,
/// so `isConnected` always stays ready and never opens network sockets or blocks user actions.
@MainActor
@Observable
public final class NetworkMonitor {
    public private(set) var isConnected: Bool = true

    public init() {}
}
