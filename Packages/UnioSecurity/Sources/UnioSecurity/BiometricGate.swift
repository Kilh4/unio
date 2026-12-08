import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
#if canImport(LocalAuthentication)
import LocalAuthentication
#endif

/// Face ID / Touch ID gate for opening the app and for silent SIS re-login.
public protocol BiometricGate: Sendable {
    var isAvailable: Bool { get }
    func authenticate(reason: String) async -> Bool
}

public struct AlwaysAllowBiometricGate: BiometricGate {
    public init() {}
    public var isAvailable: Bool { true }
    public func authenticate(reason: String) async -> Bool { true }
}

#if canImport(LocalAuthentication)
public struct LocalBiometricGate: BiometricGate {
    public init() {}

    public var isAvailable: Bool {
        LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
    }

    public func authenticate(reason: String) async -> Bool {
        let context = LAContext()
        context.localizedFallbackTitle = nil
        do {
            // Falls back to the device passcode, never to an app-specific password.
            return try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
        } catch {
            return false
        }
    }
}
#endif

/// Wipes every secret and every local record on logout.
public struct SecureEraser: Sendable {
    private let store: any CredentialStore
    private let eraseData: @Sendable () async throws -> Void

    public init(store: any CredentialStore, eraseData: @escaping @Sendable () async throws -> Void) {
        self.store = store
        self.eraseData = eraseData
    }

    public func eraseEverything() async throws {
        try store.removeAll()
        try await eraseData()
        #if canImport(FoundationNetworking) || os(iOS) || os(macOS)
        HTTPCookieStorage.shared.cookies?.forEach(HTTPCookieStorage.shared.deleteCookie)
        #endif
    }
}
