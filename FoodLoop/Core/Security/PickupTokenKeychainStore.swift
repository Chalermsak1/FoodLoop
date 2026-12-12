import Foundation
import Security

/// Hardware-encrypted Apple Keychain vault for FoodLoop single-use 256-bit QR pickup tokens.
/// Replaces plaintext `UserDefaults` and volatile RAM-only caches so active pickup passes
/// remain both encrypted at rest (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`) and
/// available offline after app termination.
public final class PickupTokenKeychainStore: @unchecked Sendable {
    public static let shared = PickupTokenKeychainStore()

    private let service: String
    private let useKeychain: Bool
    private let lock = NSLock()
    private var memoryFallback: [String: String] = [:]

    public init(
        service: String = "com.foodloop.app.pickup-tokens.v1",
        useKeychain: Bool = true
    ) {
        self.service = service
        self.useKeychain = useKeychain
    }

    /// Saves or updates a raw single-use pickup token scoped to `(userId, reservationId)`.
    public func save(token: String, for reservationId: String, userId: String? = nil) {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !reservationId.isEmpty else { return }
        let account = scopedAccount(reservationId: reservationId, userId: userId)

        lock.lock()
        memoryFallback[account] = trimmed
        lock.unlock()

        guard useKeychain, let data = trimmed.data(using: .utf8) else { return }

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]

        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            var addQuery = query
            addQuery[kSecValueData as String] = data
            addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            _ = SecItemAdd(addQuery as CFDictionary, nil)
        }
    }

    /// Retrieves a stored raw single-use pickup token for `(userId, reservationId)`.
    public func token(for reservationId: String, userId: String? = nil) -> String? {
        guard !reservationId.isEmpty else { return nil }
        let account = scopedAccount(reservationId: reservationId, userId: userId)

        if useKeychain {
            let query: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: service,
                kSecAttrAccount as String: account,
                kSecReturnData as String: true,
                kSecMatchLimit as String: kSecMatchLimitOne
            ]
            var result: AnyObject?
            if SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
               let data = result as? Data,
               let decoded = String(data: data, encoding: .utf8),
               !decoded.isEmpty
            {
                return decoded
            }
        }

        lock.lock()
        let fallback = memoryFallback[account]
        lock.unlock()
        return fallback
    }

    /// Deletes a single pickup token after handover, cancellation, or expiration.
    public func remove(for reservationId: String, userId: String? = nil) {
        guard !reservationId.isEmpty else { return }
        let account = scopedAccount(reservationId: reservationId, userId: userId)

        lock.lock()
        memoryFallback.removeValue(forKey: account)
        lock.unlock()

        guard useKeychain else { return }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }

    /// Clears all stored pickup tokens for this service (e.g. sign-out or account erasure).
    public func clearAll() {
        lock.lock()
        memoryFallback.removeAll()
        lock.unlock()

        guard useKeychain else { return }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service
        ]
        SecItemDelete(query as CFDictionary)
    }

    private func scopedAccount(reservationId: String, userId: String?) -> String {
        let scope = (userId?.isEmpty == false) ? userId! : "shared"
        return "\(scope)::\(reservationId)"
    }
}
