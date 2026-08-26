import Foundation
import Security

/// Stores the administrator password in the user's login keychain so display
/// renames do not need a password prompt for every operation.
///
/// Security shape: the item lives in the encrypted login keychain and is
/// readable only while the user is logged in. The binary that saves the item
/// (the CLI or the app) is trusted automatically; the other surface triggers
/// the standard macOS keychain confirmation the first time it reads the item,
/// where "Always Allow" grants permanent access. `moniker auth forget` removes
/// the secret immediately.
public enum AdminAuthorization {
    public enum AuthorizationError: Error, LocalizedError {
        case unexpectedStatus(OSStatus)

        public var errorDescription: String? {
            switch self {
            case let .unexpectedStatus(status):
                return "Keychain operation failed (OSStatus \(status))."
            }
        }
    }

    public static let service = "com.moniker.admin"
    static let account = "administrator"

    public static var isStored: Bool {
        storedPassword() != nil
    }

    /// Saves (or replaces) the stored administrator password.
    public static func save(password: String) throws {
        let data = Data(password.utf8)

        let updateStatus = SecItemUpdate(
            query() as CFDictionary,
            [kSecValueData as String: data] as CFDictionary
        )
        if updateStatus == errSecSuccess { return }
        guard updateStatus == errSecItemNotFound else {
            throw AuthorizationError.unexpectedStatus(updateStatus)
        }

        var addQuery = query()
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly

        let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
        guard addStatus == errSecSuccess else {
            throw AuthorizationError.unexpectedStatus(addStatus)
        }
    }

    /// The stored password, or nil when none is saved (or the keychain denied
    /// access without interaction).
    public static func storedPassword() -> String? {
        var searchQuery = query()
        searchQuery[kSecReturnData as String] = true
        searchQuery[kSecMatchLimit as String] = kSecMatchLimitOne

        var item: CFTypeRef?
        let status = SecItemCopyMatching(searchQuery as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    /// Removes the stored password. Returns true when an item was deleted.
    @discardableResult
    public static func forget() -> Bool {
        SecItemDelete(query() as CFDictionary) == errSecSuccess
    }

    private static func query() -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }
}
