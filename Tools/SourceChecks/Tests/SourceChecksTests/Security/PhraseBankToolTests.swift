import Foundation
import Testing

/// The publishing tool of the phrase bank runs where agents and scripts run, so it holds, reads and makes no private
/// key and has no command that signs (ADR 0048, section 8).
@Suite("The phrase bank's publishing tool")
struct PhraseBankToolTests {
    /// The names by which Swift code reaches a private key or a signature of one: CryptoKit's and swift-crypto's types,
    /// their signing call, the Security framework's calls, and a command that would do it.
    static func signing(in text: String) -> [String] {
        text.matches(of: /PrivateKey|SecureEnclave|\.signature\s*\(\s*for\b|SecKeyCreate|openssl/.ignoresCase())
            .map { String($0.0) }
    }

    @Test("Each way to a private key is found, and verifying is none", arguments: [
        ("let key = P256.Signing.PrivateKey()", true), ("Curve25519.Signing.PrivateKey(rawRepresentation: x)", true),
        ("SecureEnclave.P256.Signing.self", true), ("try key.signature(for: message)", true),
        ("try key.signature( for: message)", true), ("SecKeyCreateSignature(key, a, b, nil)", true),
        (#"process.arguments = ["openssl", "dgst"]"#, true),
        ("P256.Signing.PublicKey(x963Representation: x).isValidSignature(s, for: m)", false),
        ("message.envelope(signature: signature, by: key, cryptography: c)", false),
    ])
    func reader(_ text: String, _ isFound: Bool) {
        #expect(!Self.signing(in: text).isEmpty == isFound)
    }

    @Test("No source of the tool, or of the rules it runs, reaches a private key or signs")
    func sourcesSignNothing() throws {
        let folders = ["Tools/PhraseBankTool/Sources/", "TradeCVs/Sources/"]
        let files = try Repository.trackedFiles().filter { path in
            path.hasSuffix(".swift") && folders.contains { path.hasPrefix($0) }
        }
        #expect(files.contains("Tools/PhraseBankTool/Sources/PhraseBankEdge/SwiftCryptoBankCryptography.swift"))
        #expect(files.contains("TradeCVs/Sources/PhraseBankUpdates/UnsignedBankMessage.swift"))
        for file in files {
            let found = Self.signing(in: SwiftCode(try Repository.text(file)).code.joined(separator: "\n"))
            #expect(found.isEmpty, "\(file): \(found)")
        }
    }
}
