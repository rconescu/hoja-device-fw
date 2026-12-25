import Foundation
import Security

// Keep app tokens out of preferences, logs and HHL configuration backups.
public struct HojaTokenStore {
    private let service = "com.hoja.gcu-r4k.config-token"

    public init() {}

    public func read(for peripheralID: UUID) -> Data? {
        var result: CFTypeRef?
        let status = SecItemCopyMatching([
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: peripheralID.uuidString,
            kSecReturnData: true,
            kSecMatchLimit: kSecMatchLimitOne,
        ] as CFDictionary, &result)
        return status == errSecSuccess ? result as? Data : nil
    }

    @discardableResult
    public func save(_ token: Data, for peripheralID: UUID) -> Bool {
        guard token.count == 16 else { return false }
        let identity: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: peripheralID.uuidString,
        ]
        let attributes: [String: Any] = [
            kSecValueData as String: token,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        let update = SecItemUpdate(identity as CFDictionary, attributes as CFDictionary)
        if update == errSecSuccess { return true }
        guard update == errSecItemNotFound else { return false }
        var insertion = identity
        insertion[kSecValueData as String] = token
        insertion[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(insertion as CFDictionary, nil) == errSecSuccess
    }

    @discardableResult
    public func remove(for peripheralID: UUID) -> Bool {
        let status = SecItemDelete([
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: peripheralID.uuidString,
        ] as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }
}
