import Foundation
import PhraseBankUpdates
import TradeCVsBundled

// MARK: - Cryptography in memory

/// A stand-in for P-256: the package has no library for it. A signature depends on every byte of the message and of the
/// key, so a changed byte and another key fail as they do with the real one. SHA-256 is real. No key here is one.
struct StandInCryptography: BankCryptography {
    func isOnCurve(_ publicKey: Data) -> Bool { publicKey.last != 0xFF }

    func isValid(signature: Data, of message: Data, by publicKey: Data) -> Bool {
        signature == Self.sign(message, with: publicKey)
    }

    func sha256(_ bytes: Data) -> Data {
        let digits = Array(SHA256.hex(bytes).utf8).map { $0 < 0x3A ? $0 - 0x30 : $0 - 0x57 }
        return Data(stride(from: 0, to: 64, by: 2).map { digits[$0] << 4 | digits[$0 + 1] })
    }

    static func sign(_ message: Data, with publicKey: Data) -> Data {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in Array(publicKey) + Array(message) { hash = (hash ^ UInt64(byte)) &* 0x100_0000_01b3 }
        return Data((0..<64).map { UInt8(truncatingIfNeeded: (hash &+ UInt64($0 / 8)) >> UInt64($0 % 8 * 8)) })
    }
}

/// A key of the tests, told apart by its number.
struct Signer {
    let publicKey: Data
    let key: BankKey

    init(_ number: UInt8) throws {
        publicKey = Data([0x04] + [UInt8](repeating: number, count: 64))
        key = try BankKey(publicKey: publicKey, cryptography: StandInCryptography())
    }

    /// The envelope of a payload signed as `name`, the first line of the signed bytes.
    func envelope(_ payload: String, as name: String, label: String? = nil) -> Data {
        let signature = StandInCryptography.sign(Data((name + "\n" + payload).utf8), with: publicKey)
        return Data("""
            {"payload":\(quoted(payload)),"key":"\(label ?? key.id)","signature":"\(signature.base64EncodedString())"}
            """.utf8)
    }

    func manifest(_ payload: String) -> Data { envelope(payload, as: "PrestoCV phrase bank v1") }
    func root(_ payload: String) -> Data { envelope(payload, as: "PrestoCV phrase bank root v1") }
}

func quoted(_ text: String) -> String {
    let escaped = text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        .replacingOccurrences(of: "\n", with: "\\n")
    return "\"" + escaped + "\""
}

// MARK: - Payloads

/// A hash of the tests, told apart by its number.
func hash(_ number: Int) -> String {
    let digits = String(number, radix: 16)
    return String(repeating: "0", count: 64 - digits.count) + digits
}

/// An entry of a manifest as it is written.
struct WrittenEntry {
    var market = "it-IT"
    var part = "curated"
    var revision = 1
    var schema = 1
    var sha256 = hash(1)
    var bytes = 100

    var json: String {
        """
        {"market":"\(market)","part":"\(part)","revision":\(revision),"schema":\(schema),\
        "sha256":"\(sha256)","bytes":\(bytes)}
        """
    }
}

enum Payload {
    static let source = String(repeating: "a", count: 40)

    static func manifest(epoch: Int, version: Int, _ files: [WrittenEntry]) -> String {
        let previous = version == 1 ? "null" : "\"\(hash(0xABC))\""
        let list = files.map(\.json).joined(separator: ",")
        return """
            {"format":1,"epoch":\(epoch),"version":\(version),"previous":\(previous),"source":"\(source)",\
            "files":[\(list)]}
            """
    }

    /// A manifest of the Italian curated part whose files are the given hashes, newest first.
    static func manifest(epoch: Int, version: Int, hashes: [Int]) -> String {
        manifest(epoch: epoch, version: version, hashes.enumerated().map { index, number in
            WrittenEntry(revision: hashes.count - index, sha256: hash(number))
        })
    }

    static func key(epoch: Int, _ signer: Signer) -> String {
        """
        {"format":1,"epoch":\(epoch),"action":"key","key":{"id":"\(signer.key.id)",\
        "publicKey":"\(signer.publicKey.base64EncodedString())"}}
        """
    }

    static func stop(epoch: Int, approved: [Int]) -> String {
        let hashes = approved.map { "\"\(hash($0))\"" }.joined(separator: ",")
        return "{\"format\":1,\"epoch\":\(epoch),\"action\":\"stop\",\"approved\":[\(hashes)]}"
    }
}

// MARK: - Files

/// A small file of the bank, told apart by its text.
func bankFile(
    _ text: String = "Preparazione dei piatti", market: String = "it-IT", part: String = "curated", build: Int = 7
) -> Data {
    Data("""
        {"schema":1,"market":"\(market)","part":"\(part)","minimumBuild":\(build),
         "trades":[{"id":"cook","names":{"shown":"Cuoco/a","aliases":[]},"occupations":[],"qualifications":[],
          "lines":["l1"]}],
         "lines":[{"id":"l1","section":"duty","texts":["\(text)"],"source":"prestocv"}]}
        """.utf8)
}
