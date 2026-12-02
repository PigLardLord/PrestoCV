import Foundation
@testable import SecretScan
import Testing

/// The rules of the secrets that the repository must not hold (ADR 0041), on samples and on the repository itself.
@Suite("Secret rules")
struct SecretRulesTests {
    // MARK: Contents

    @Test("a secret in a file is reported by its rule", arguments: SecretSamples.secrets)
    func secretTextIsReported(sample: SecretSamples.Text) {
        let findings = SecretScan.findings(path: "Sources/Config.swift", contents: Data(sample.text.utf8))
        #expect(findings.map(\.rule) == [sample.rule].compactMap { $0 })
    }

    @Test("a text one step away from a secret is not reported", arguments: SecretSamples.nearMisses)
    func nearMissIsNotReported(sample: SecretSamples.Text) {
        #expect(SecretScan.findings(path: "Sources/Config.swift", contents: Data(sample.text.utf8)).isEmpty)
    }

    @Test("a secret between bytes that are not UTF-8 is still reported")
    func secretInBinaryIsReported() throws {
        let secret = try #require(SecretSamples.secrets.first { $0.rule == .awsAccessKey })
        let contents = Data([0xFF, 0xFE, 0x00, 0x20]) + Data(secret.text.utf8) + Data([0x20, 0xC3, 0x28])
        #expect(SecretScan.findings(path: "Assets/blob.bin", contents: contents).map(\.rule) == [.awsAccessKey])
    }

    /// Encodings that put zero bytes between the characters of ASCII text; `.utf16` and `.utf32` start with a byte order
    /// mark.
    private static let wideEncodings: [String.Encoding] = [
        .utf16, .utf16LittleEndian, .utf16BigEndian, .utf32, .utf32LittleEndian, .utf32BigEndian,
    ]

    @Test("a secret in UTF-16 or UTF-32 text is reported by its rule", arguments: SecretSamples.secrets)
    func secretInWideTextIsReported(sample: SecretSamples.Text) throws {
        for encoding in Self.wideEncodings {
            let contents = try #require(sample.text.data(using: encoding))
            let rules = SecretScan.findings(path: "Keys/export.txt", contents: contents).map(\.rule)
            #expect(rules == [sample.rule].compactMap { $0 }, "in \(encoding)")
        }
    }

    @Test("a text one step away from a secret is not reported in UTF-16 or UTF-32 either", arguments: SecretSamples.nearMisses)
    func nearMissInWideTextIsNotReported(sample: SecretSamples.Text) throws {
        for encoding in Self.wideEncodings {
            let contents = try #require(sample.text.data(using: encoding))
            #expect(SecretScan.findings(path: "Keys/export.txt", contents: contents).isEmpty, "in \(encoding)")
        }
    }

    @Test("each rule reports a file once, however often its secret appears")
    func ruleReportsOncePerFile() throws {
        let secret = try #require(SecretSamples.secrets.first { $0.rule == .slackToken })
        let contents = Data([secret.text, secret.text, secret.text].joined(separator: "\n").utf8)
        #expect(SecretScan.findings(path: "a.txt", contents: contents).map(\.rule) == [.slackToken])
    }

    @Test("a file with two kinds of secret is reported by both rules, in the order of the rules")
    func twoRulesInOneFile() throws {
        let google = try #require(SecretSamples.secrets.first { $0.rule == .googleAPIKey })
        let github = try #require(SecretSamples.secrets.first { $0.rule == .gitHubToken })
        let contents = Data("\(google.text)\n\(github.text)\n".utf8)
        #expect(SecretScan.findings(path: "a.txt", contents: contents).map(\.rule) == [.gitHubToken, .googleAPIKey])
    }

    // MARK: Paths

    @Test("a file that holds secrets by its kind is reported by its path", arguments: SecretSamples.secretPaths + SecretSamples.upperCasePaths + SecretSamples.trailingDotOrSpacePaths)
    func secretPathIsReported(sample: SecretSamples.Path) {
        #expect(SecretScan.findings(path: sample.path, contents: nil).map(\.rule) == [sample.rule].compactMap { $0 })
    }

    @Test("an ordinary path is not reported", arguments: SecretSamples.ordinaryPaths)
    func ordinaryPathIsNotReported(sample: SecretSamples.Path) {
        #expect(SecretScan.findings(path: sample.path, contents: nil).isEmpty)
    }

    @Test("a secret file is reported by its path even when it is empty")
    func emptySecretFileIsReported() {
        #expect(SecretScan.findings(path: ".env", contents: Data()).map(\.rule) == [.environmentFile])
    }

    // MARK: Coverage and messages

    @Test("every rule has a sample that it reports")
    func everyRuleIsCovered() {
        let covered = Set((SecretSamples.secrets.map(\.rule) + SecretSamples.secretPaths.map(\.rule)).compactMap { $0 })
        #expect(Set(SecretRule.allCases).subtracting(covered).isEmpty)
    }

    @Test("a path rule never reads the contents and a content rule never reads the path")
    func rulesReadTheirTarget() throws {
        let key = try #require(SecretSamples.secrets.first { $0.rule == .privateKeyBlock })
        #expect(SecretScan.findings(path: key.text, contents: nil).isEmpty)
        #expect(SecretScan.findings(path: "notes.txt", contents: Data(".env\nid_rsa\nsigning/dist.p12".utf8)).isEmpty)
    }

    @Test("a finding names the path and the kind of secret, never the value", arguments: SecretSamples.secrets)
    func findingHidesTheValue(sample: SecretSamples.Text) throws {
        let finding = try #require(SecretScan.findings(path: "Sources/Config.swift", contents: Data(sample.text.utf8)).first)
        let line = finding.description
        #expect(line == "Sources/Config.swift: \(finding.rule.summary)")
        for rule in SecretRule.allCases where rule.target == .contents {
            #expect(!rule.matches(line))
        }
    }

    // MARK: The repository

    @Test("no file of the repository holds a secret")
    func repositoryHoldsNoSecret() throws {
        let findings = try Repository.presentFiles().flatMap { path in
            SecretScan.findings(path: path, contents: try Data(contentsOf: Repository.root.appendingPathComponent(path)))
        }
        #expect(findings.isEmpty, "\(findings.map(\.description).joined(separator: "\n"))")
    }

    @Test(".gitignore ignores the secret files and keeps the ordinary ones")
    func gitignoreCoversSecretPaths() throws {
        let scratch = try ScratchRepository()
        defer { scratch.remove() }
        try scratch.write(".gitignore", try Data(contentsOf: Repository.root.appendingPathComponent(".gitignore")))
        let secret = SecretSamples.secretPaths.map(\.path)
        let ordinary = SecretSamples.ordinaryPaths.map(\.path)
        let arguments = ["check-ignore", "--no-index", "--"] + secret + ordinary
        let ignored = Set(try scratch.git(arguments, statuses: [0, 1]).split(separator: "\n").map(String.init))
        #expect(Set(secret).subtracting(ignored).sorted() == [])
        #expect(ignored.intersection(ordinary).sorted() == [])
    }
}
