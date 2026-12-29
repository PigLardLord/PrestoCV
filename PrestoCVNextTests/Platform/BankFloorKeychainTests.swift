import PhraseBankKeychain
import PhraseBankUpdates
import Security
import SwiftUI
import Testing

/// The floor of the phrase bank's updates in the real keychain (#868; ADR 0048, section 6). The data protection
/// keychain takes only a signed process with an application identifier, which `swift test` has not, so the package's
/// own tests of it are not run there: these run in the app, under a service name of their own that is removed at the end.
@Suite("The phrase bank's floor in the app's keychain")
struct BankFloorKeychainTests {
    private let service = "test.\(UUID().uuidString)"

    private func query(_ more: [CFString: Any] = [:]) -> CFDictionary {
        let own: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecUseDataProtectionKeychain: true,
            kSecAttrSynchronizable: kSecAttrSynchronizableAny,
        ]
        return own.merging(more) { $1 } as CFDictionary
    }

    private func remove() { SecItemDelete(query()) }

    private func floor(_ version: Int) throws -> KeptBankFloor {
        let hash = BankHash(String(repeating: "0a", count: 32))
        return KeptBankFloor(
            generation: 1, floor: try #require(BankFloor(epoch: 2, version: version, fingerprint: hash)))
    }

    @Test("A floor is written, read by another store and written over in place")
    func roundTrip() async throws {
        defer { remove() }
        let floors = KeychainBankFloors(service: service)
        #expect(try await floors.load() == nil)
        try await floors.save(try floor(1))
        try await floors.save(try floor(2))
        let kept = try floor(2)
        #expect(try await KeychainBankFloors(service: service).load() == .kept(kept))
        #expect(try await KeychainBankFloors(service: service + ".other").load() == nil)
    }

    @Test("There is one item, which stays on this device and opens after the first unlock")
    func attributes() async throws {
        defer { remove() }
        let floors = KeychainBankFloors(service: service)
        try await floors.save(try floor(1))
        try await floors.save(try floor(2))
        var found: CFTypeRef?
        let status = SecItemCopyMatching(
            query([kSecReturnAttributes: true, kSecMatchLimit: kSecMatchLimitAll]), &found)
        #expect(status == errSecSuccess)
        let items = try #require(found as? [[String: Any]])
        #expect(items.count == 1)
        let item = try #require(items.first)
        let accessible = item[kSecAttrAccessible as String] as? String
        #expect(accessible == kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly as String)
        let isSynchronised = item[kSecAttrSynchronizable as String] as? Bool
        #expect(isSynchronised != true)
    }

    @Test("A damaged item is told and written over")
    func damaged() async throws {
        defer { remove() }
        let floors = KeychainBankFloors(service: service)
        try await floors.save(try floor(1))
        let damage = [kSecValueData: Data("damaged".utf8)] as CFDictionary
        #expect(SecItemUpdate(query(), damage) == errSecSuccess)
        #expect(try await floors.load() == .damaged)
        try await floors.save(try floor(3))
        let kept = try floor(3)
        #expect(try await floors.load() == .kept(kept))
    }
}
