import FirebaseAuth
import FirebaseCore
import FirebaseFirestore
import FirebaseFunctions
import FirebaseStorage
import Foundation
import Network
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
        let isEn = FoodLoopLanguageManager.currentLanguageThreadSafe == .english
        switch self {
        case .unauthenticated:
            return isEn ? "Please sign in before performing this action" : "กรุณาเข้าสู่ระบบก่อนทำรายการนี้"
        case .permissionDenied(let msg),
             .invalidInput(let msg),
             .preconditionFailed(let msg),
             .notFound(let msg),
             .unexpected(let msg):
            return msg
        case .offline:
            return isEn ? "Unavailable while offline. Please check your internet connection." : "ไม่สามารถทำรายการได้ขณะออฟไลน์ กรุณาตรวจสอบการเชื่อมต่ออินเทอร์เน็ต"
        }
    }
}

/// Configures Firebase cleanly ONCE before any FirebaseAuth/Firestore/Functions access
/// (strictly following zero inline-initialization rule).
public enum FirebaseBootstrap {
    public private(set) static var isFirebaseConfigured: Bool = false

    public static func configureIfAvailable() {
        guard !isFirebaseConfigured else { return }

        guard Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil else {
            // Running without a Firebase plist: app safely boots into local atomic pilot mode.
            isFirebaseConfigured = false
            return
        }

        if FirebaseApp.app() == nil {
            FirebaseApp.configure()
        }

        // Configure bounded persistent Firestore offline cache (64 MB) for fast warm starts & reduced read volume.
        let settings = Firestore.firestore().settings
        settings.cacheSettings = PersistentCacheSettings(sizeBytes: NSNumber(value: 64 * 1024 * 1024))
        #if DEBUG
        if ProcessInfo.processInfo.environment["FOODLOOP_USE_EMULATORS"] == "1" {
            Auth.auth().useEmulator(withHost: "127.0.0.1", port: 9099)
            settings.host = "127.0.0.1:8080"
            settings.isSSLEnabled = false
            Functions.functions(region: "asia-southeast1").useEmulator(withHost: "127.0.0.1", port: 5001)
            Storage.storage().useEmulator(withHost: "127.0.0.1", port: 9199)
        }
        #endif
        Firestore.firestore().settings = settings

        isFirebaseConfigured = true
    }

    public static func mapError(_ error: Error) -> FoodLoopError {
        if let fl = error as? FoodLoopError {
            return fl
        }
        let nsError = error as NSError
        if nsError.domain == FunctionsErrorDomain {
            let code = FunctionsErrorCode(rawValue: nsError.code)
            let msg = nsError.localizedDescription
            switch code {
            case .unauthenticated: return .unauthenticated
            case .permissionDenied: return .permissionDenied(msg)
            case .invalidArgument: return .invalidInput(msg)
            case .failedPrecondition: return .preconditionFailed(msg)
            case .notFound: return .notFound(msg)
            case .unavailable: return .offline
            default: return .unexpected(msg)
            }
        }
        return .unexpected(error.localizedDescription)
    }
}

/// Live reachability monitor driving Offline UI states (Spec 13.2 & PDF Page 5).
/// Debounces transient `.unsatisfied` path updates (common on iOS Simulator wake & Wi-Fi handoff)
/// so momentary drops never flash false offline warnings.
@MainActor
@Observable
public final class NetworkMonitor {
    public private(set) var isConnected: Bool = true
    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "com.foodloop.network.monitor")
    private var pendingOfflineTask: Task<Void, Never>?

    public init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let satisfied = path.status == .satisfied
            Task { @MainActor [weak self] in
                self?.handleConnectivityUpdate(isSatisfied: satisfied)
            }
        }
        monitor.start(queue: queue)
    }

    private func handleConnectivityUpdate(isSatisfied: Bool) {
        if isSatisfied {
            pendingOfflineTask?.cancel()
            pendingOfflineTask = nil
            isConnected = true
        } else if isConnected, pendingOfflineTask == nil {
            pendingOfflineTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(1500))
                guard !Task.isCancelled else { return }
                self?.isConnected = false
                self?.pendingOfflineTask = nil
            }
        }
    }

    deinit {
        monitor.cancel()
    }
}
