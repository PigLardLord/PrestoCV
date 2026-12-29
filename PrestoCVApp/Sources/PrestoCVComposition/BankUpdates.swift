import DiagnosticLogging
import Foundation
import PhraseBankDisk
import PhraseBankKeychain
import PhraseBankSite
import PhraseBankUpdates
import PrestoCVApplication
import PrestoCVCoachFiles
import TradeCVsBundled

/// What turns on the updates of the phrase bank from our site (ADR 0048): the pins, and what they are used with. An app
/// without it reads the bundled files alone, asks the site for nothing, and makes no folder and no keychain item.
struct BankUpdates: Sendable {
    /// The keys and the epoch of the release, which every message of the site is checked against
    let pins: BankPins
    let cryptography: any BankCryptography
    let site: any BankSite
    let floors: any BankFloorStore
    /// The signed manifest and the files that ship with the app
    let baseline: any BankBaseline

    /// The updates of the app as it ships: none, because the project has made no key yet. It becomes
    /// `onDevice(pins:site:)` with the public keys the owner made and the site's address, in the change that also
    /// ships the signed `manifest.json` beside the bundled files: without that manifest the coach would have no ready line.
    static var shipped: BankUpdates? { nil }

    /// The updates over the device's own adapters. Making them asks for nothing and writes nothing. Nil when the address
    /// is not one of `https` and a host alone.
    static func onDevice(pins: BankPins, site: URL) -> BankUpdates? {
        guard let site = HTTPBankSite(site, generation: pins.generation) else { return nil }
        return BankUpdates(
            pins: pins, cryptography: CryptoKitBankCryptography(), site: site,
            floors: KeychainBankFloors(service: "com.PigLardLord.prestocv.phrase-bank"),
            baseline: BundledBankBaseline(banks: BundledPhraseBanks()))
    }
}

/// The phrase bank with its updates on: one keeper of the trust state, one set of stores and one refresh, which the
/// reading and the refresh share (ADR 0048, section 3). A process has one, as it has one composition.
struct UpdatedBank: Sendable {
    /// The lines the coach reads
    let banks: UpdatedCoachBanks
    /// The refresh at a start of the coach, and the erasure of what it downloaded
    let updates: CoachBankUpdates

    /// - Parameters:
    ///   - folder: Where the stores keep what they download, made at the first write.
    ///   - build: The app's own build number, as its bundle writes it. One that is not a whole number counts as 1, the
    ///     lowest, so that a file for a newer build waits.
    init(_ given: BankUpdates, folder: URL, clock: any TimeSource, build: String, logger: any DiagnosticLogger) {
        let protection = SystemBankFolderProtection()
        let files = DownloadedBankFiles(folder: folder, protection: protection)
        let build = Int(build) ?? 1
        let keeper = BankTrustKeeper(
            pins: given.pins, fileLimit: BundledPhraseBanks.fileLimit, baseline: given.baseline,
            states: BankStateFiles(folder: folder, protection: protection), floors: given.floors, site: given.site,
            cryptography: given.cryptography)
        banks = UpdatedCoachBanks(
            reader: PhraseBankReader(
                keeper: keeper, files: files, baseline: given.baseline, build: build, cryptography: given.cryptography),
            logger: logger)
        updates = CoachBankUpdates(
            refresher: PhraseBankRefresher(
                keeper: keeper, site: given.site, files: files,
                records: BankRecordFile(folder: folder, protection: protection), baseline: given.baseline,
                clock: BankTime(source: clock), build: build, cryptography: given.cryptography),
            logger: logger)
    }
}

/// The app's clock, as the updates' `BankClock`.
private struct BankTime: BankClock {
    let source: any TimeSource
    func now() -> Date { source.now() }
}
