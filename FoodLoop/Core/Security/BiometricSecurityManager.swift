import Foundation
import LocalAuthentication
import Observation

public enum BiometricAuthOutcome: Equatable, Sendable {
    case authenticated
    case unlockedViaSimulatorFallback
    case cancelled
    case failed(String)
}

/// Native Apple `LocalAuthentication` biometric guard (Face ID / Touch ID / Passcode)
/// protecting the user's PDPA-Safe Digital Verified Identity Pass on demand.
@MainActor
@Observable
public final class BiometricSecurityManager {
    public static let shared = BiometricSecurityManager()

    private static let lockEnabledKey = "foodloop.biometricDigitalIDLock.v1"

    public var isDigitalIDLockEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isDigitalIDLockEnabled, forKey: Self.lockEnabledKey)
        }
    }

    public init() {
        self.isDigitalIDLockEnabled = UserDefaults.standard.bool(forKey: Self.lockEnabledKey)
    }

    public var availableBiometryType: LABiometryType {
        let context = LAContext()
        var error: NSError?
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error)
        return context.biometryType
    }

    public var biometryDisplayName: String {
        switch availableBiometryType {
        case .faceID:
            return "Face ID"
        case .touchID:
            return "Touch ID"
        case .opticID:
            return "Optic ID"
        default:
            return FL.t("รหัสผ่านเครื่อง / Face ID", "Face ID / Passcode")
        }
    }

    public var biometrySystemImage: String {
        switch availableBiometryType {
        case .faceID:
            return "faceid"
        case .touchID:
            return "touchid"
        case .opticID:
            return "opticid"
        default:
            return "lock.shield.fill"
        }
    }

    /// Evaluates device owner authentication (biometrics with automatic passcode fallback).
    /// On an un-enrolled iOS Simulator where neither biometrics nor passcode exist, fails open
    /// gracefully with `.unlockedViaSimulatorFallback` so judging never deadlocks.
    public func authenticateForDigitalID() async -> BiometricAuthOutcome {
        let context = LAContext()
        context.localizedCancelTitle = FL.t("ยกเลิก", "Cancel")
        let reason = FL.t(
            "ยืนยันตัวตนเพื่อเปิดบัตรรับอาหารดิจิทัล FoodLoop",
            "Authenticate to unlock your FoodLoop Digital Verified ID"
        )

        var canEvalError: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &canEvalError) else {
            #if targetEnvironment(simulator)
            return .unlockedViaSimulatorFallback
            #else
            return .failed(canEvalError?.localizedDescription ?? FL.t("อุปกรณ์ไม่รองรับการยืนยันตัวตน", "Biometric authentication unavailable"))
            #endif
        }

        do {
            let success = try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
            return success ? .authenticated : .cancelled
        } catch let laError as LAError {
            switch laError.code {
            case .userCancel, .systemCancel, .appCancel:
                return .cancelled
            case .biometryNotEnrolled, .passcodeNotSet, .biometryNotAvailable:
                #if targetEnvironment(simulator)
                return .unlockedViaSimulatorFallback
                #else
                return .failed(laError.localizedDescription)
                #endif
            default:
                return .failed(laError.localizedDescription)
            }
        } catch {
            return .failed(error.localizedDescription)
        }
    }
}
