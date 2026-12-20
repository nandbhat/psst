import CryptoKit
import Foundation
import Security

// Local ad hoc builds have no provisioned keychain access group. Use the
// login keychain's per-item ACL and never opt into iCloud synchronization.
enum HistoryKey {
    static func load(allowCreation: Bool) throws -> SymmetricKey {
        let item: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            // Existing installations must continue to find the original key.
            kSecAttrService: "local.psst.clipboard.history",
            kSecAttrAccount: "AES-GCM-v1"
        ]
        var query = item
        query[kSecReturnData] = true
        query[kSecMatchLimit] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecSuccess, let data = result as? Data, data.count == 32 {
            return SymmetricKey(data: data)
        }
        guard status == errSecItemNotFound, allowCreation else { throw CocoaError(.fileReadNoPermission) }

        let key = SymmetricKey(size: .bits256)
        var newItem = item
        newItem[kSecAttrLabel] = "CocoPaste encrypted clipboard history"
        newItem[kSecValueData] = key.withUnsafeBytes { Data($0) }
        let added = SecItemAdd(newItem as CFDictionary, nil)
        if added == errSecDuplicateItem { return try load(allowCreation: false) }
        guard added == errSecSuccess else { throw CocoaError(.fileWriteNoPermission) }
        return key
    }
}
