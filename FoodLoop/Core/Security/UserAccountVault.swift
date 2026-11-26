import CommonCrypto
import Foundation
import Security

// MARK: - Password Credential Model & Strength Evaluator

/// Salted PBKDF2-HMAC-SHA256 password hash record.
/// Plaintext passwords are NEVER stored on disk or in memory.
public struct HashedPasswordCredential: Codable, Hashable, Sendable {
    public let saltHex: String
    public let derivedKeyHex: String
    public let iterations: Int
    public let updatedAt: Date

    public init(saltHex: String, derivedKeyHex: String, iterations: Int, updatedAt: Date = Date()) {
        self.saltHex = saltHex
        self.derivedKeyHex = derivedKeyHex
        self.iterations = iterations
        self.updatedAt = updatedAt
    }
}

public enum PasswordStrengthLevel: Int, Sendable {
    case tooShort = 0
    case weak = 1
    case good = 2
    case strong = 3

    @MainActor
    public var localizedLabel: String {
        switch self {
        case .tooShort: return FL.t("ต้องมีอย่างน้อย 6 ตัวอักษร", "At least 6 characters")
        case .weak: return FL.t("ความปลอดภัยพื้นฐาน", "Basic strength")
        case .good: return FL.t("ความปลอดภัยดี", "Good strength")
        case .strong: return FL.t("ปลอดภัยสูง", "Strong password")
        }
    }
}

/// Cryptographic password hashing & verification using Apple CommonCrypto PBKDF2-HMAC-SHA256.
public enum PasswordHasher {
    public static let defaultIterations: Int = 100_000
    private static let saltByteCount: Int = 16
    private static let keyByteCount: Int = 32

    public nonisolated static func normalizeEmail(_ email: String) -> String {
        email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    public nonisolated static func isValidEmail(_ email: String) -> Bool {
        let trimmed = normalizeEmail(email)
        let parts = trimmed.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2,
              !parts[0].isEmpty,
              parts[1].contains("."),
              !parts[1].hasPrefix("."),
              !parts[1].hasSuffix("."),
              !trimmed.contains(" ")
        else { return false }
        return true
    }

    public nonisolated static func evaluateStrength(_ password: String) -> PasswordStrengthLevel {
        guard password.count >= 6 else { return .tooShort }
        var score = 0
        if password.count >= 8 { score += 1 }
        if password.contains(where: \.isNumber) { score += 1 }
        if password.contains(where: \.isUppercase) && password.contains(where: \.isLowercase) { score += 1 }
        if password.contains(where: { !$0.isLetter && !$0.isNumber }) { score += 1 }

        switch score {
        case 0...1: return .weak
        case 2: return .good
        default: return .strong
        }
    }

    public nonisolated static func hash(
        password: String,
        iterations: Int = defaultIterations
    ) -> HashedPasswordCredential {
        let salt = generateRandomBytes(count: saltByteCount)
        let derived = deriveKey(password: password, salt: salt, iterations: iterations)
        return HashedPasswordCredential(
            saltHex: hexString(from: salt),
            derivedKeyHex: hexString(from: derived),
            iterations: iterations,
            updatedAt: Date()
        )
    }

    public nonisolated static func verify(
        password: String,
        against credential: HashedPasswordCredential
    ) -> Bool {
        guard let salt = data(fromHex: credential.saltHex),
              let expected = data(fromHex: credential.derivedKeyHex),
              credential.iterations > 0
        else { return false }

        let candidate = deriveKey(password: password, salt: salt, iterations: credential.iterations)
        return constantTimeEquals(candidate, expected)
    }

    private nonisolated static func generateRandomBytes(count: Int) -> Data {
        var bytes = [UInt8](repeating: 0, count: count)
        let status = SecRandomCopyBytes(kSecRandomDefault, count, &bytes)
        if status == errSecSuccess {
            return Data(bytes)
        }
        // Fallback using Swift's cryptographic SystemRandomNumberGenerator
        var rng = SystemRandomNumberGenerator()
        for i in 0..<count {
            bytes[i] = UInt8.random(in: 0...UInt8.max, using: &rng)
        }
        return Data(bytes)
    }

    private nonisolated static func deriveKey(password: String, salt: Data, iterations: Int) -> Data {
        let passwordData = Data(password.utf8)
        var derivedBytes = [UInt8](repeating: 0, count: keyByteCount)

        let status = derivedBytes.withUnsafeMutableBytes { derivedPtr in
            salt.withUnsafeBytes { saltPtr in
                passwordData.withUnsafeBytes { passPtr in
                    CCKeyDerivationPBKDF(
                        CCPBKDFAlgorithm(kCCPBKDF2),
                        passPtr.baseAddress?.assumingMemoryBound(to: Int8.self),
                        passwordData.count,
                        saltPtr.baseAddress?.assumingMemoryBound(to: UInt8.self),
                        salt.count,
                        CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                        UInt32(max(1, iterations)),
                        derivedPtr.baseAddress?.assumingMemoryBound(to: UInt8.self),
                        keyByteCount
                    )
                }
            }
        }

        guard status == kCCSuccess else {
            return Data()
        }
        return Data(derivedBytes)
    }

    private nonisolated static func constantTimeEquals(_ lhs: Data, _ rhs: Data) -> Bool {
        guard lhs.count == rhs.count, !lhs.isEmpty else { return false }
        var diff: UInt8 = 0
        for (a, b) in zip(lhs, rhs) {
            diff |= (a ^ b)
        }
        return diff == 0
    }

    private nonisolated static func hexString(from data: Data) -> String {
        data.map { String(format: "%02x", $0) }.joined()
    }

    private nonisolated static func data(fromHex hex: String) -> Data? {
        let count = hex.count
        guard count % 2 == 0 else { return nil }
        var bytes: [UInt8] = []
        bytes.reserveCapacity(count / 2)
        var index = hex.startIndex
        while index < hex.endIndex {
            let nextIndex = hex.index(index, offsetBy: 2)
            guard let byte = UInt8(hex[index..<nextIndex], radix: 16) else { return nil }
            bytes.append(byte)
            index = nextIndex
        }
        return Data(bytes)
    }
}

// MARK: - Persistent Per-User Data Snapshot

public struct PersistedImpactCounter: Codable, Hashable, Sendable {
    public var free: Int
    public var discounted: Int
    public var pickups: Int

    public init(free: Int, discounted: Int, pickups: Int) {
        self.free = free
        self.discounted = discounted
        self.pickups = pickups
    }
}

/// Complete serializable snapshot of all registered user accounts and user-owned records
/// persisted locally across app launches (strictly separated from Keychain password hashes).
public struct PersistedUserAccountSnapshot: Codable, Sendable {
    public var activeUserId: String?
    public var users: [String: UserProfile]
    public var userSubmittedProviders: [String: ProviderProfile]
    public var reservations: [String: Reservation]
    public var tokenHashes: [String: String]
    public var tokenConsumed: [String]
    public var rawTokensCache: [String: String]
    public var seekerImpactUnits: [String: PersistedImpactCounter]

    public init(
        activeUserId: String? = nil,
        users: [String: UserProfile] = [:],
        userSubmittedProviders: [String: ProviderProfile] = [:],
        reservations: [String: Reservation] = [:],
        tokenHashes: [String: String] = [:],
        tokenConsumed: [String] = [],
        rawTokensCache: [String: String] = [:],
        seekerImpactUnits: [String: PersistedImpactCounter] = [:]
    ) {
        self.activeUserId = activeUserId
        self.users = users
        self.userSubmittedProviders = userSubmittedProviders
        self.reservations = reservations
        self.tokenHashes = tokenHashes
        self.tokenConsumed = tokenConsumed
        self.rawTokensCache = rawTokensCache
        self.seekerImpactUnits = seekerImpactUnits
    }
}

// MARK: - Keychain + Sandboxed File Persistence Store

/// Persists salted PBKDF2 password credentials in Apple Keychain and user-linked domain records
/// (profile, allergies, identity verification, reservations, pickup QR tokens, rescued impact)
/// in an atomic, data-protected Application Support JSON vault.
public struct LocalUserAccountPersistenceStore: Sendable {
    private let directoryURL: URL
    private let useKeychain: Bool
    private let keychainService: String
    private let keychainAccount: String

    private var snapshotFileURL: URL {
        directoryURL.appendingPathComponent("user_accounts_v1.json")
    }

    private var fallbackCredentialsFileURL: URL {
        directoryURL.appendingPathComponent("credentials_v1.json")
    }

    public init(
        directoryURL: URL,
        useKeychain: Bool = true,
        keychainService: String = "com.foodloop.auth.credentials.v1",
        keychainAccount: String = "registered_password_hashes"
    ) {
        self.directoryURL = directoryURL
        self.useKeychain = useKeychain
        self.keychainService = keychainService
        self.keychainAccount = keychainAccount
    }

    /// Standard live on-device vault stored in Application Support + Apple Keychain.
    public static func liveShared() -> LocalUserAccountPersistenceStore {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("FoodLoopAccountVault", isDirectory: true)
        return LocalUserAccountPersistenceStore(directoryURL: dir, useKeychain: true)
    }

    // MARK: Snapshot Read / Write

    public func loadSnapshot() -> PersistedUserAccountSnapshot? {
        guard let data = try? Data(contentsOf: snapshotFileURL) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(PersistedUserAccountSnapshot.self, from: data)
    }

    public func saveSnapshot(_ snapshot: PersistedUserAccountSnapshot) {
        ensureDirectoryExists()
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(snapshot) else { return }
        try? data.write(to: snapshotFileURL, options: [.atomic, .completeFileProtectionUnlessOpen])
    }

    // MARK: Password Credential Vault (Keychain Primary)

    public func loadCredentials() -> [String: HashedPasswordCredential] {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        if useKeychain, let keychainData = readKeychainData(),
           let decoded = try? decoder.decode([String: HashedPasswordCredential].self, from: keychainData)
        {
            return decoded
        }

        if let fileData = try? Data(contentsOf: fallbackCredentialsFileURL),
           let decoded = try? decoder.decode([String: HashedPasswordCredential].self, from: fileData)
        {
            return decoded
        }

        return [:]
    }

    public func saveCredentials(_ credentials: [String: HashedPasswordCredential]) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(credentials) else { return }

        if useKeychain && writeKeychainData(data) {
            // Remove any fallback file if Keychain succeeded
            try? FileManager.default.removeItem(at: fallbackCredentialsFileURL)
            return
        }

        ensureDirectoryExists()
        try? data.write(to: fallbackCredentialsFileURL, options: [.atomic, .completeFileProtectionUnlessOpen])
    }

    public func resetAll() {
        try? FileManager.default.removeItem(at: snapshotFileURL)
        try? FileManager.default.removeItem(at: fallbackCredentialsFileURL)
        if useKeychain {
            let query: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: keychainService,
                kSecAttrAccount as String: keychainAccount
            ]
            SecItemDelete(query as CFDictionary)
        }
    }

    private func ensureDirectoryExists() {
        try? FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
    }

    private func readKeychainData() -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else {
            return nil
        }
        return data
    }

    private func writeKeychainData(_ data: Data) -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount
        ]
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]

        let updateStatus = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecSuccess {
            return true
        }
        if updateStatus == errSecItemNotFound {
            var addQuery = query
            addQuery[kSecValueData as String] = data
            addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            return SecItemAdd(addQuery as CFDictionary, nil) == errSecSuccess
        }
        return false
    }
}
