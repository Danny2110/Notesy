import CryptoKit
import Foundation
import Security

/// Legacy home of the machine key: one 256-bit key in the login keychain under
/// `com.notesy.app.storeKey`.
///
/// New libraries keep their key in `StoreKeyFile` instead. This type exists so
/// a library written by an earlier build can still be opened: the key is read
/// once, verified against the store, and copied into the key file. The read is
/// never part of app launch — it only runs from an explicit action, on a
/// background queue, because a keychain approval dialog must never gate start-up.
enum KeychainService {
    private static let service = "com.notesy.app.storeKey"
    private static let account = "notesy-store-key"

    private static func query(interactive: Bool) -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        // `UIFail` answers immediately when macOS would ask the user, instead
        // of blocking the caller until someone clicks. Launch uses this form.
        if !interactive {
            query[kSecUseAuthenticationUI as String] = kSecUseAuthenticationUIFail
        }
        return query
    }

    /// The keychain key without ever asking the user. Returns `nil` when the
    /// item is missing or macOS wants authorization first.
    static func readWithoutInteraction() -> SymmetricKey? {
        read(query(interactive: false))
    }

    /// The keychain key, allowed to raise the system approval dialog. Only call
    /// this off the main thread.
    static func readWithInteraction() -> SymmetricKey? {
        read(query(interactive: true))
    }

    private static func read(_ query: [String: Any]) -> SymmetricKey? {
        var item: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data, data.count == 32 else { return nil }
        return SymmetricKey(data: data)
    }
}
