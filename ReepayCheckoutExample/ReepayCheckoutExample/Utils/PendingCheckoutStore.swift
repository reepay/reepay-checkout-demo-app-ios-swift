import Foundation
import Security

final class PendingCheckoutStore {
    private let key: [String: Any]

    #if CHECKOUT_STAGING
    private static let serviceName = "com.reepay.demo.pending-checkout.staging"
    #else
    private static let serviceName = "com.reepay.demo.pending-checkout"
    #endif

    init(service: String = PendingCheckoutStore.serviceName) {
        key = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: "wallet-return"
        ]
    }

    func save(_ sessionID: String) -> Bool {
        clear()
        guard WalletReturnPolicy.validSession(sessionID) else { return false }
        var entry = key
        entry[kSecValueData as String] = Data(sessionID.utf8)
        entry[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        return SecItemAdd(entry as CFDictionary, nil) == errSecSuccess
    }

    func consumeCallback(_ url: URL) -> (sessionID: String, returnURL: URL)? {
        guard let sessionID = load(),
              let returnURL = WalletReturnPolicy.callback(url, sessionID: sessionID),
              clear() else { return nil }
        return (sessionID, returnURL)
    }

    func load() -> String? {
        var query = key
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data, let id = String(data: data, encoding: .utf8),
              WalletReturnPolicy.validSession(id) else { return nil }
        return id
    }

    @discardableResult
    func clear() -> Bool {
        let status = SecItemDelete(key as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }
}
