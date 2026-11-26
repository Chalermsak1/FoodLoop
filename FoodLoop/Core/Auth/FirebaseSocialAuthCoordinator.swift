import AuthenticationServices
import CryptoKit
import FirebaseAuth
import Foundation
import Security
import UIKit

/// Cryptographically secure nonce generator & SHA-256 digester required by Sign in with Apple
/// when federating ID tokens into Firebase Authentication.
public enum SocialAuthNonceGenerator {
    private static let charset: [Character] = Array(
        "0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._"
    )

    public static func randomNonceString(length: Int = 32) -> String {
        precondition(length > 0)
        var result = ""
        result.reserveCapacity(length)

        var remaining = length
        while remaining > 0 {
            var randomBytes = [UInt8](repeating: 0, count: 16)
            let status = SecRandomCopyBytes(kSecRandomDefault, randomBytes.count, &randomBytes)
            if status != errSecSuccess {
                // Fallback to SystemRandomNumberGenerator if OS CSPRNG returns an error.
                var rng = SystemRandomNumberGenerator()
                for _ in 0..<remaining {
                    result.append(charset[Int.random(in: 0..<charset.count, using: &rng)])
                }
                return result
            }
            for byte in randomBytes where remaining > 0 {
                if Int(byte) < charset.count {
                    result.append(charset[Int(byte)])
                    remaining -= 1
                }
            }
        }
        return result
    }

    public static func sha256(_ input: String) -> String {
        let inputData = Data(input.utf8)
        let hashed = SHA256.hash(data: inputData)
        return hashed.compactMap { String(format: "%02x", $0) }.joined()
    }
}

/// Authenticated payload returned from native Apple or Google sign-in via Firebase Authentication.
public struct FederatedAuthOutcome: Sendable {
    public let uid: String
    public let displayName: String?
    public let email: String?
}

/// Coordinates native iOS Sign in with Apple (`AuthenticationServices`) and Google OAuth
/// (`OAuthProvider(providerID: "google.com")`) against live Firebase Authentication.
@MainActor
public final class FirebaseSocialAuthCoordinator: NSObject {
    public static let shared = FirebaseSocialAuthCoordinator()

    private var appleContinuation: CheckedContinuation<(ASAuthorizationAppleIDCredential, String), Error>?
    private var currentNonce: String?

    private override init() {
        super.init()
    }

    /// Executes native Sign in with Apple with SHA-256 nonce protection and signs in to Firebase Auth.
    public func signInWithApple() async throws -> FederatedAuthOutcome {
        let (appleCredential, rawNonce) = try await performAppleAuthorization()
        guard let identityToken = appleCredential.identityToken,
              let idTokenString = String(data: identityToken, encoding: .utf8)
        else {
            throw FoodLoopError.unexpected(
                FL.t(
                    "ไม่สามารถอ่านโทเค็นยืนยันตัวตนจาก Apple ID ได้",
                    "Unable to read Apple ID identity token."
                )
            )
        }

        let firebaseCredential = OAuthProvider.appleCredential(
            withIDToken: idTokenString,
            rawNonce: rawNonce,
            fullName: appleCredential.fullName
        )

        let authResult = try await Auth.auth().signIn(with: firebaseCredential)
        let formattedName = Self.formatFullName(appleCredential.fullName)
            ?? authResult.user.displayName

        if let formattedName, !formattedName.isEmpty, authResult.user.displayName != formattedName {
            let changeReq = authResult.user.createProfileChangeRequest()
            changeReq.displayName = formattedName
            try? await changeReq.commitChanges()
        }

        return FederatedAuthOutcome(
            uid: authResult.user.uid,
            displayName: formattedName,
            email: appleCredential.email ?? authResult.user.email
        )
    }

    /// Executes Google OAuth via Firebase Auth's native `OAuthProvider` (`ASWebAuthenticationSession` PKCE flow).
    /// Requires Google Sign-In enabled in Firebase Console and URL schemes configured in `GoogleService-Info.plist`.
    public func signInWithGoogle() async throws -> FederatedAuthOutcome {
        let provider = OAuthProvider(providerID: "google.com")
        provider.scopes = ["email", "profile"]
        provider.customParameters = ["prompt": "select_account"]

        let credential: AuthCredential = try await withCheckedThrowingContinuation { continuation in
            provider.getCredentialWith(nil) { credential, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let credential {
                    continuation.resume(returning: credential)
                } else {
                    continuation.resume(
                        throwing: FoodLoopError.unexpected(
                            FL.t(
                                "ไม่สามารถเชื่อมต่อบัญชี Google ได้ในขณะนี้",
                                "Unable to complete Google sign-in right now."
                            )
                        )
                    )
                }
            }
        }

        let authResult = try await Auth.auth().signIn(with: credential)
        return FederatedAuthOutcome(
            uid: authResult.user.uid,
            displayName: authResult.user.displayName,
            email: authResult.user.email
        )
    }

    private func performAppleAuthorization() async throws -> (ASAuthorizationAppleIDCredential, String) {
        let nonce = SocialAuthNonceGenerator.randomNonceString()
        currentNonce = nonce

        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.requestedScopes = [.fullName, .email]
        request.nonce = SocialAuthNonceGenerator.sha256(nonce)

        let controller = ASAuthorizationController(authorizationRequests: [request])
        controller.delegate = self
        controller.presentationContextProvider = self

        return try await withCheckedThrowingContinuation { continuation in
            self.appleContinuation = continuation
            controller.performRequests()
        }
    }

    private static func formatFullName(_ components: PersonNameComponents?) -> String? {
        guard let components else { return nil }
        let formatter = PersonNameComponentsFormatter()
        let formatted = formatter.string(from: components).trimmingCharacters(in: .whitespacesAndNewlines)
        return formatted.isEmpty ? nil : formatted
    }
}

extension FirebaseSocialAuthCoordinator: ASAuthorizationControllerDelegate {
    public func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithAuthorization authorization: ASAuthorization
    ) {
        guard let continuation = appleContinuation else { return }
        appleContinuation = nil
        let nonce = currentNonce ?? ""
        currentNonce = nil

        if let credential = authorization.credential as? ASAuthorizationAppleIDCredential {
            continuation.resume(returning: (credential, nonce))
        } else {
            continuation.resume(
                throwing: FoodLoopError.unexpected(
                    FL.t(
                        "ข้อมูลรับรองจาก Apple ID ไม่ถูกต้อง",
                        "Invalid Apple ID authorization credential."
                    )
                )
            )
        }
    }

    public func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithError error: Error
    ) {
        guard let continuation = appleContinuation else { return }
        appleContinuation = nil
        currentNonce = nil

        if let authError = error as? ASAuthorizationError, authError.code == .canceled {
            continuation.resume(
                throwing: FoodLoopError.invalidInput(
                    FL.t("ยกเลิกการเข้าสู่ระบบด้วย Apple ID", "Sign in with Apple was cancelled.")
                )
            )
            return
        }
        continuation.resume(throwing: error)
    }
}

extension FirebaseSocialAuthCoordinator: ASAuthorizationControllerPresentationContextProviding {
    public func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        if let keyWindow = scenes.flatMap(\.windows).first(where: \.isKeyWindow) {
            return keyWindow
        }
        if let firstWindow = scenes.first?.windows.first {
            return firstWindow
        }
        return ASPresentationAnchor()
    }
}
