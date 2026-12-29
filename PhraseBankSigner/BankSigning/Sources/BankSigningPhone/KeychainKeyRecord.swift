#if canImport(Security)   // outbound adapter: platform code is allowed here (R11)
import BankSigning
import Foundation
import Security

/// Why the keychain did not do what it was asked, with its code.
public struct KeychainRefusal: Error, Sendable, Equatable {
    public let status: Int32
}

/// The adapter of `KeyRecordItem`: one item, there only while the phone has a passcode, on this phone alone, in no
/// backup that another device can read, never synchronised (ADR 0048, section 8). An actor, so that its calls take
/// turns.
public actor KeychainKeyRecord: KeyRecordItem {
    private let service: String

    /// - Parameter service: the name of the item. Another name is another item.
    public init(service: String) {
        self.service = service
    }

    private var identity: [CFString: Any] {
        [
            kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: "signing-key",
            kSecAttrSynchronizable: false, kSecUseDataProtectionKeychain: true,
        ]
    }

    public func load() async throws -> Data? {
        var query = identity
        query[kSecReturnData] = true
        query[kSecMatchLimit] = kSecMatchLimitOne
        var value: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &value)
        switch status {
        // An item with no value is there and is no record.
        case errSecSuccess: return value as? Data ?? Data()
        case errSecItemNotFound: return nil
        default: throw KeychainRefusal(status: status)
        }
    }

    public func save(_ bytes: Data) async throws {
        var status = SecItemUpdate(identity as CFDictionary, [kSecValueData: bytes] as CFDictionary)
        if status == errSecItemNotFound {
            var item = identity
            item[kSecValueData] = bytes
            item[kSecAttrAccessible] = kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly
            status = SecItemAdd(item as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw KeychainRefusal(status: status) }
    }
}
#endif
