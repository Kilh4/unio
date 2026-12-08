import Foundation
#if canImport(Security)
import Security
#endif

/// The ONLY component allowed to touch secrets. No other module may import Security or read the Keychain.
public protocol CredentialStore: Sendable {
    func set(_ data: Data, for key: CredentialKey) throws
    func data(for key: CredentialKey) throws -> Data?
    func remove(_ key: CredentialKey) throws
    func removeAll() throws
}

public enum CredentialKey: String, Sendable, CaseIterable {
    /// Serialized SIS session cookies (MoodleSession, MOODLEID1_).
    case sisSessionCookies = "sis.session.cookies"
    /// Optional Moodle web-service token (strategy A), never the password.
    case moodleToken = "sis.moodle.token"
    /// Optional, biometric-protected SIS password for silent re-login (user opt-in, ADR 0002).
    case sisPassword = "sis.password.biometric"
    case googleRefreshToken = "google.refresh"
    case notionToken = "notion.token"
    /// Unio Hub (Supabase) session JSON. Separate identity from the SIS.
    case hubSession = "hub.session"
}

public enum CredentialError: Error, Sendable, Equatable {
    case keychain(status: Int32)
    case unavailable
}

public final class InMemoryCredentialStore: CredentialStore, @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [CredentialKey: Data] = [:]

    public init() {}
    public func set(_ data: Data, for key: CredentialKey) throws { lock.withLock { storage[key] = data } }
    public func data(for key: CredentialKey) throws -> Data? { lock.withLock { storage[key] } }
    public func remove(_ key: CredentialKey) throws { _ = lock.withLock { storage.removeValue(forKey: key) } }
    public func removeAll() throws { lock.withLock { storage.removeAll() } }
}

#if canImport(Security)
/// Keychain-backed store: `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`, never synced to iCloud.
/// The password item additionally requires current biometry.
public struct KeychainCredentialStore: CredentialStore {
    private let service: String
    private let accessGroup: String?

    public init(service: String = "app.unio.ios", accessGroup: String? = nil) {
        self.service = service
        self.accessGroup = accessGroup
    }

    private func baseQuery(_ key: CredentialKey) -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key.rawValue,
            kSecAttrSynchronizable as String: kCFBooleanFalse as Any,
        ]
        if let accessGroup { query[kSecAttrAccessGroup as String] = accessGroup }
        return query
    }

    public func set(_ data: Data, for key: CredentialKey) throws {
        try? remove(key)
        var query = baseQuery(key)
        query[kSecValueData as String] = data
        if key == .sisPassword {
            var error: Unmanaged<CFError>?
            guard let access = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly,
                                                               .biometryCurrentSet, &error) else {
                throw CredentialError.unavailable
            }
            query[kSecAttrAccessControl as String] = access
        } else {
            query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        }
        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else { throw CredentialError.keychain(status: status) }
    }

    public func data(for key: CredentialKey) throws -> Data? {
        var query = baseQuery(key)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw CredentialError.keychain(status: status) }
        return result as? Data
    }

    public func remove(_ key: CredentialKey) throws {
        let status = SecItemDelete(baseQuery(key) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw CredentialError.keychain(status: status) }
    }

    public func removeAll() throws {
        for key in CredentialKey.allCases { try remove(key) }
    }
}
#endif
