#if canImport(Security)
import Foundation
@testable import PhraseBankKeychain
import PhraseBankUpdates
import Security
import Testing

/// The real keychain, under a service name of the test's own, removed at its end.
///
/// The data protection keychain takes only a signed process with an application identifier. Without one (`swift test`
/// on a Mac) it refuses a write, which `refusal` checks, and the rest is not run: only a test hosted by the signed app
/// proves it.
@Suite("Phrase bank keychain - the real item")
struct GenericPasswordItemTests {
    private static let isRefused: Bool = {
        let probe = GenericPasswordItemTests()
        defer { probe.remove() }
        return GenericPasswordItem(service: probe.service).add(Data()) == errSecMissingEntitlement
    }()

    private let service = "test.\(UUID().uuidString)"

    private func query(_ more: [CFString: Any] = [:]) -> CFDictionary {
        let own: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecUseDataProtectionKeychain: true,
            kSecAttrSynchronizable: kSecAttrSynchronizableAny,
        ]
        return own.merging(more) { $1 } as CFDictionary
    }

    private func remove() { SecItemDelete(query()) }

    @Test("The codes are those of the Security framework")
    func codes() {
        #expect(KeychainStatus.success == errSecSuccess)
        #expect(KeychainStatus.notFound == errSecItemNotFound)
        #expect(KeychainStatus.interactionNotAllowed == errSecInteractionNotAllowed)
        #expect(KeychainStatus.decode == errSecDecode)
    }

    @Test("In a process that may not use the keychain a write throws the keychain's code", .enabled(if: isRefused))
    func refusal() async throws {
        let floors = KeychainBankFloors(service: service)
        await #expect(throws: BankKeychainFailure.refused(errSecMissingEntitlement)) {
            try await floors.save(try floor(1))
        }
    }

    @Test("A floor is written, read by another store and written over in place", .disabled(if: isRefused))
    func roundTrip() async throws {
        defer { remove() }
        let floors = KeychainBankFloors(service: service)
        #expect(try await floors.load() == nil)
        try await floors.save(try floor(1))
        try await floors.save(try floor(2))
        #expect(try await KeychainBankFloors(service: service).load() == .kept(try floor(2)))
        #expect(try await KeychainBankFloors(service: service + ".other").load() == nil)
    }

    @Test("There is one item, which stays on this device and opens after the first unlock", .disabled(if: isRefused))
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

    @Test("A damaged item is told and written over", .disabled(if: isRefused))
    func damaged() async throws {
        defer { remove() }
        #expect(GenericPasswordItem(service: service).add(Data("damaged".utf8)) == errSecSuccess)
        let floors = KeychainBankFloors(service: service)
        #expect(try await floors.load() == .damaged)
        try await floors.save(try floor(3))
        #expect(try await floors.load() == .kept(try floor(3)))
    }
}
#endif
