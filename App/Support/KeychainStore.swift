import Foundation
import LightSlotsCore
import Security

/// Keeps the Wi-Fi password in the login keychain.
struct KeychainStore: SecretStore {
    private var query: [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: "org.lightslots.app.wifi", kSecAttrAccount: "wifi"]
    }

    func load() -> String? {
        var query = query
        query[kSecReturnData] = true
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess, let data = item as? Data else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    func save(_ secret: String?) {
        SecItemDelete(query as CFDictionary)
        guard let secret else { return }
        var query = query
        query[kSecValueData] = Data(secret.utf8)
        SecItemAdd(query as CFDictionary, nil)
    }
}
