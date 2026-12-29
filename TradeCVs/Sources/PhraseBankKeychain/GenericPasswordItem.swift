#if canImport(Security)   // outbound adapter: platform code is allowed here (R11)
import Foundation
import Security

/// The floor's item in the keychain that both platforms share, the data protection one. It is readable once the device
/// has been unlocked after a start, stays on this device and is never synchronised.
struct GenericPasswordItem: KeychainItem {
    let service: String
    static let account = "floor"

    /// What tells the item from every other: with the service and the account, there is at most one.
    private var identity: [CFString: Any] {
        [
            kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: Self.account,
            kSecAttrSynchronizable: false, kSecUseDataProtectionKeychain: true,
        ]
    }

    func read() -> (status: Int32, value: Data?) {
        var query = identity
        query[kSecReturnData] = true
        query[kSecMatchLimit] = kSecMatchLimitOne
        var value: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &value)
        return (status, value as? Data)
    }

    func add(_ value: Data) -> Int32 {
        var item = identity
        item[kSecValueData] = value
        item[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(item as CFDictionary, nil)
    }

    func update(_ value: Data) -> Int32 {
        SecItemUpdate(identity as CFDictionary, [kSecValueData: value] as CFDictionary)
    }
}

extension KeychainBankFloors {
    /// - Parameter service: the name of the item, the app's own. Another name is another floor.
    public init(service: String) {
        self.init(item: GenericPasswordItem(service: service))
    }
}
#endif
