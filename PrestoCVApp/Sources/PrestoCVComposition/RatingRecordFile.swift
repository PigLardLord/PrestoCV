import Foundation
import PrestoCVWorkflowPorts

/// The rating record (#842): a small file in the app's folder, outside the CV store.
struct RatingRecordFile: RatingRecordKeeping {
    let file: URL

    private struct Stored: Codable {
        let sharedPDFs: Int
        let askedVersion: String?
    }

    @concurrent func record() async -> RatingRecord {
        do {
            let stored = try JSONDecoder().decode(Stored.self, from: Data(contentsOf: file))
            return RatingRecord(sharedPDFs: stored.sharedPDFs, askedVersion: stored.askedVersion)
        } catch {
            return RatingRecord()
        }
    }

    @concurrent func keep(_ record: RatingRecord) async {
        do {
            let stored = Stored(sharedPDFs: record.sharedPDFs, askedVersion: record.askedVersion)
            try JSONEncoder().encode(stored).write(to: file, options: .atomic)
        } catch {
            return
        }
    }
}

/// The record of a launch that must not meet the system's rating window, a UI test's: it says this version has asked.
struct AlreadyAsked: RatingRecordKeeping {
    let version: String

    @concurrent func record() async -> RatingRecord { RatingRecord(askedVersion: version) }
    @concurrent func keep(_ record: RatingRecord) async {}
}
