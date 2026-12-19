import Foundation
import Testing
import TradeCVPage
import TradeCVs

/// SHA-256 of some bytes, as lowercase hexadecimal: the fixtures' list is checked with it, on Linux too.
enum SHA256 {
    static func hex(of data: Data) -> String {
        let k: [UInt32] = [
            0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5, 0xd807aa98, 0x12835b01,
            0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc,
            0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da, 0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147,
            0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
            0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070, 0x19a4c116, 0x1e376c08,
            0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3, 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
            0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
        ]
        var h: [UInt32] = [0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19]
        var bytes = [UInt8](data)
        let bits = UInt64(bytes.count) * 8
        bytes.append(0x80)
        while bytes.count % 64 != 56 { bytes.append(0) }
        for shift in stride(from: 56, through: 0, by: -8) { bytes.append(UInt8((bits >> UInt64(shift)) & 0xff)) }
        func rotated(_ x: UInt32, _ n: UInt32) -> UInt32 { (x >> n) | (x << (32 - n)) }
        for chunk in stride(from: 0, to: bytes.count, by: 64) {
            var w = [UInt32](repeating: 0, count: 64)
            for i in 0..<16 {
                let b = chunk + i * 4
                w[i] = UInt32(bytes[b]) << 24 | UInt32(bytes[b + 1]) << 16 | UInt32(bytes[b + 2]) << 8 | UInt32(bytes[b + 3])
            }
            for i in 16..<64 {
                let s0 = rotated(w[i - 15], 7) ^ rotated(w[i - 15], 18) ^ (w[i - 15] >> 3)
                let s1 = rotated(w[i - 2], 17) ^ rotated(w[i - 2], 19) ^ (w[i - 2] >> 10)
                w[i] = w[i - 16] &+ s0 &+ w[i - 7] &+ s1
            }
            var v = h
            for i in 0..<64 {
                let s1 = rotated(v[4], 6) ^ rotated(v[4], 11) ^ rotated(v[4], 25)
                let choice = (v[4] & v[5]) ^ (~v[4] & v[6])
                let t1 = v[7] &+ s1 &+ choice &+ k[i] &+ w[i]
                let s0 = rotated(v[0], 2) ^ rotated(v[0], 13) ^ rotated(v[0], 22)
                let majority = (v[0] & v[1]) ^ (v[0] & v[2]) ^ (v[1] & v[2])
                let t2 = s0 &+ majority
                v = [t1 &+ t2, v[0], v[1], v[2], v[3] &+ t1, v[4], v[5], v[6]]
            }
            for i in 0..<8 { h[i] = h[i] &+ v[i] }
        }
        return h.map { String(format: "%08x", $0) }.joined()
    }
}

/// The invented people kept in the repository.
enum PeopleFiles {
    static let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().appendingPathComponent("Fixtures/people")

    static func paths() throws -> [String] {
        try FileManager.default.subpathsOfDirectory(atPath: folder.path).filter { $0.hasSuffix(".json") }.sorted()
    }
}

@Suite("The invented people of the pilot")
struct FixtureTests {
    @Test("SHA-256 gives the known digests")
    func knownDigests() {
        #expect(SHA256.hex(of: Data()) == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
        #expect(SHA256.hex(of: Data("abc".utf8)) == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    }

    @Test("The list of SHA-256 names every fixture once, with the digest of its bytes")
    func listMatches() throws {
        let list = try String(contentsOf: PeopleFiles.folder.appendingPathComponent("SHA256SUMS"), encoding: .utf8)
        let listed = list.split(separator: "\n").map { line -> (digest: String, path: String) in
            let parts = line.components(separatedBy: "  ")
            return (parts[0], parts[1])
        }
        let paths = try PeopleFiles.paths()

        #expect(listed.map(\.path) == paths, "the list has each fixture, in order, and no other file")
        for entry in listed {
            let data = try Data(contentsOf: PeopleFiles.folder.appendingPathComponent(entry.path))
            #expect(SHA256.hex(of: data) == entry.digest, "\(entry.path) is changed")
        }
    }

    @Test("Each pilot trade has twelve invented people covering the cases the owner reads")
    func coverage() throws {
        let trades = ["administrative-clerk", "cook", "maintenance-technician"]
        let paths = try PeopleFiles.paths()
        #expect(Set(paths.map { String($0.split(separator: "/")[0]) }) == Set(trades))

        for trade in trades {
            let people = try paths.filter { $0.hasPrefix(trade + "/") }.map {
                try TradeAnswers.decoded(from: Data(contentsOf: PeopleFiles.folder.appendingPathComponent($0)))
            }
            #expect(people.count == 12, "\(trade) has twelve people")
            #expect(Set(people.compactMap(\.band)) == Set(Band.allCases), "\(trade): every band")
            #expect(people.contains { $0.gender == .masculine } && people.contains { $0.gender == .feminine })
            #expect(people.contains { $0.gender == nil }, "\(trade): someone who gave no gender")
            #expect(people.contains { $0.flags.isEmpty && $0.slots["employer"] == nil }, "\(trade): optional answers left out")
            #expect(people.contains { !$0.flags.isEmpty && $0.slots["employer"] != nil }, "\(trade): optional answers given")
            #expect(
                people.contains { $0.trade == trade && $0.employerTypes.isEmpty },
                "\(trade): someone who named no kind of employer, whose CV says only what holds in any workplace")
            #expect(people.allSatisfy { ($0.slots["name"] ?? "").hasPrefix("Invented Person ") }, "\(trade): visibly invented names")
            #expect(people.compactMap { $0.slots["employer"] }.allSatisfy { $0.hasPrefix("Invented Works ") }, "\(trade): invented employers")
        }
    }

    @Test("Each trade has one person who picked another trade and answered its form, and everyone else picked the folder's")
    func wrongTradePerson() throws {
        let trades = ["administrative-clerk", "cook", "maintenance-technician"]
        func answers(_ path: String) throws -> TradeAnswers {
            try TradeAnswers.decoded(from: Data(contentsOf: PeopleFiles.folder.appendingPathComponent(path)))
        }
        for trade in trades {
            for number in 1...11 {
                let own = try answers("\(trade)/invented-\(trade)-\(String(format: "%02d", number)).json")
                #expect(own.trade == trade, "\(trade) \(number) picked the trade of the folder")
            }
            let person = try answers("\(trade)/invented-\(trade)-12.json")
            let own = try answers("\(trade)/invented-\(trade)-01.json")
            #expect(trades.contains(person.trade) && person.trade != trade, "\(trade): twelve picked another of the pilot's trades")
            #expect(person.flags.isDisjoint(with: own.flags) && !person.flags.isEmpty, "\(trade): twelve states other flags than the trade's own")
            let theirs = try answers("\(person.trade)/invented-\(person.trade)-01.json")
            #expect(person.flags.isSubset(of: theirs.flags),
                    "\(trade): twelve answers the form of the trade they picked")
        }
    }
}
