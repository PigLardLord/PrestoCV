import Foundation

/// A kind of secret that never goes into the repository ([ADR 0041]): a signing key, a certificate, a token, a password.
/// The repository is public, and a value that reached it once stays in its history and in every clone.
///
/// A rule reads either the path of a file or its contents. A finding names the file and the rule, never the text that
/// matched, because the output of a scan can itself be published: a CI log, a pull request comment.
///
/// [ADR 0041]: docs/architecture/adr/0041-keep-secrets-out-of-the-repository.md
public enum SecretRule: String, CaseIterable, Sendable {
    // MARK: Rules on the path

    // A path rule reads the name in any case: a file system that ignores case (macOS, Windows) opens `.ENV` as `.env`.

    /// A key, a certificate, a keystore, a keychain or a provisioning profile, by its extension: Apple's signing files and
    /// App Store Connect keys among them.
    case keyOrCertificateFile
    /// An environment file (`.env`, `.env.production`, `prod.env`), which holds a service's settings and its secrets.
    /// `.env.example` and `.env.sample` are the templates that hold no value, and they may be committed.
    case environmentFile
    /// The private half of an SSH key pair, by its default name. The public half ends in `.pub`.
    case sshPrivateKeyFile
    /// The file where git, curl and other tools keep passwords for hosts: `.netrc`, or `_netrc` on Windows.
    case netrcFile

    // MARK: Rules on the contents

    /// A private key block in PEM or OpenSSH form, of any algorithm, encrypted or not.
    case privateKeyBlock
    /// A GitHub token: personal, OAuth, app or refresh, classic or fine-grained.
    case gitHubToken
    /// An AWS access key ID, long-term or temporary.
    case awsAccessKey
    /// A Google API key.
    case googleAPIKey
    /// A Slack token.
    case slackToken
    /// A JSON Web Token: a signed set of claims that often grants access by itself.
    case jsonWebToken
    /// A Google Cloud service account key file.
    case serviceAccountKey
    /// A key with the `sk-` prefix that the model providers and their gateways give.
    case skPrefixedKey

    public enum Target: Sendable {
        case path
        case contents
    }

    public var target: Target {
        switch self {
        case .keyOrCertificateFile, .environmentFile, .sshPrivateKeyFile, .netrcFile: .path
        case .privateKeyBlock, .gitHubToken, .awsAccessKey, .googleAPIKey, .slackToken, .jsonWebToken, .serviceAccountKey,
             .skPrefixedKey: .contents
        }
    }

    /// What the rule found, in words: the only thing a finding says about the secret.
    public var summary: String {
        switch self {
        case .keyOrCertificateFile: "a key, certificate, keystore, keychain or provisioning profile file"
        case .environmentFile: "an environment file (only .env.example and .env.sample may be committed)"
        case .sshPrivateKeyFile: "a private SSH key file"
        case .netrcFile: "a .netrc or _netrc file, which holds passwords for hosts"
        case .privateKeyBlock: "a private key block"
        case .gitHubToken: "a GitHub token"
        case .awsAccessKey: "an AWS access key ID"
        case .googleAPIKey: "a Google API key"
        case .slackToken: "a Slack token"
        case .jsonWebToken: "a JSON Web Token"
        case .serviceAccountKey: "a Google Cloud service account key"
        case .skPrefixedKey: "an API key with the sk- prefix"
        }
    }

    var expression: NSRegularExpression {
        switch self {
        case .keyOrCertificateFile: Self.keyOrCertificateFileExpression
        case .environmentFile: Self.environmentFileExpression
        case .sshPrivateKeyFile: Self.sshPrivateKeyFileExpression
        case .netrcFile: Self.netrcFileExpression
        case .privateKeyBlock: Self.privateKeyBlockExpression
        case .gitHubToken: Self.gitHubTokenExpression
        case .awsAccessKey: Self.awsAccessKeyExpression
        case .googleAPIKey: Self.googleAPIKeyExpression
        case .slackToken: Self.slackTokenExpression
        case .jsonWebToken: Self.jsonWebTokenExpression
        case .serviceAccountKey: Self.serviceAccountKeyExpression
        case .skPrefixedKey: Self.skPrefixedKeyExpression
        }
    }

    // The expressions describe the shapes without holding one: none of them matches its own source text, so the scan of
    // the repository passes over this file.
    private static let keyOrCertificateFileExpression = expression(
        #"\.(p8|p12|pfx|pem|key|cer|crt|der|jks|keystore|mobileprovision|provisionprofile|keychain|keychain-db)[. ]*$"#,
        options: [.caseInsensitive]
    )
    private static let environmentFileExpression = expression(
        #"(^|/)(\.env(\.(?!example$|sample$)[^/]+)?|[^/]+\.env)[. ]*$"#,
        options: [.caseInsensitive]
    )
    private static let sshPrivateKeyFileExpression = expression(
        #"(^|/)id_(rsa|dsa|ecdsa|ed25519)[. ]*$"#,
        options: [.caseInsensitive]
    )
    private static let netrcFileExpression = expression(#"(^|/)[._]netrc[. ]*$"#, options: [.caseInsensitive])
    private static let privateKeyBlockExpression = expression(#"-----BEGIN ([A-Z0-9]+ )*PRIVATE KEY( BLOCK)?-----"#)
    private static let gitHubTokenExpression = expression(#"\b(gh[pousr]_[A-Za-z0-9]{36,}|github_pat_[A-Za-z0-9_]{60,})\b"#)
    private static let awsAccessKeyExpression = expression(#"\b(AKIA|ASIA)[0-9A-Z]{16}\b"#)
    private static let googleAPIKeyExpression = expression(#"(?<![0-9A-Za-z_-])AIza[0-9A-Za-z_-]{35}(?![0-9A-Za-z_-])"#)
    private static let slackTokenExpression = expression(#"\bxox[abprs]-[0-9A-Za-z-]{10,}"#)
    private static let jsonWebTokenExpression = expression(#"\beyJ[A-Za-z0-9_-]{10,}\.eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}"#)
    private static let serviceAccountKeyExpression = expression(#""type"\s*:\s*"service_account""#)
    private static let skPrefixedKeyExpression = expression(#"\bsk-[A-Za-z0-9_-]{32,}(?![A-Za-z0-9_-])"#)

    private static func expression(_ pattern: String, options: NSRegularExpression.Options = []) -> NSRegularExpression {
        do {
            return try NSRegularExpression(pattern: pattern, options: options)
        } catch {
            preconditionFailure("SecretRule: the pattern \(pattern) does not compile: \(error)")
        }
    }

    /// Whether `text` matches the rule anywhere.
    func matches(_ text: String) -> Bool {
        expression.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }
}

/// A file that would put a secret into the repository.
public struct SecretFinding: Equatable, Sendable, CustomStringConvertible {
    public let path: String
    public let rule: SecretRule

    public init(path: String, rule: SecretRule) {
        self.path = path
        self.rule = rule
    }

    /// The path and the rule in words; never the secret.
    public var description: String { "\(path): \(rule.summary)" }
}

public enum SecretScan {
    /// The secrets that `path` and `contents` hold. Without `contents` only the path is read. A content rule reports the
    /// file when any of the `texts(of:)` the contents give matches it.
    public static func findings(path: String, contents: Data?) -> [SecretFinding] {
        let texts = contents.map(texts(of:)) ?? []
        return SecretRule.allCases.compactMap { rule in
            let found = switch rule.target {
            case .path: rule.matches(path)
            case .contents: texts.contains { rule.matches($0) }
            }
            return found ? SecretFinding(path: path, rule: rule) : nil
        }
    }

    /// The texts a scan reads in `contents`. The first is the bytes read as UTF-8, where a byte that is not UTF-8 is read
    /// as a replacement character, so a binary file is scanned too: a key can sit in any file. When the bytes hold a zero,
    /// the second is the same bytes without the zeros: UTF-16 and UTF-32 text (a key exported on Windows) is then plain
    /// text wherever it stays in ASCII, the range of every shape a content rule reads.
    static func texts(of contents: Data) -> [String] {
        let asUTF8 = String(decoding: contents, as: UTF8.self)
        guard contents.contains(0) else { return [asUTF8] }
        return [asUTF8, String(decoding: contents.filter { $0 != 0 }, as: UTF8.self)]
    }
}
