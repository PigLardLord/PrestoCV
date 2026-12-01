@testable import SecretScan
import Testing

/// Texts and paths for the rules of `SecretScan`.
///
/// Every secret below is assembled from pieces, so that no line of this file is one: the scan of the repository reads this
/// file too, and the pre-commit check would refuse it. A sample's description is its name only, so that a test report
/// never prints a value that looks like a secret.
enum SecretSamples {
    struct Text: CustomTestStringConvertible, Sendable {
        let name: String
        let text: String
        /// The rule that must report it, or nil when no rule may.
        let rule: SecretRule?

        var testDescription: String { name }
    }

    struct Path: CustomTestStringConvertible, Sendable {
        let path: String
        let rule: SecretRule?

        var testDescription: String { path }
    }

    // MARK: Pieces

    private static func run(_ count: Int, of character: Character = "a") -> String {
        String(repeating: character, count: count)
    }

    private static let mixed = "Ab3dEf9hIj"

    /// `count` characters of letters and digits.
    private static func alphanumeric(_ count: Int) -> String {
        String(String(repeating: mixed, count: count / mixed.count + 1).prefix(count))
    }

    private static let dashes = "-----"

    private static func block(_ label: String) -> String {
        "\(dashes)BEGIN \(label)\(dashes)\nMIIB\n\(dashes)END \(label)\(dashes)"
    }

    private static let privateKey = "PRIVATE" + " KEY"
    private static let gitHub = "gh"
    private static let fineGrained = "github" + "_pat_"
    private static let amazon = "AK" + "IA"
    private static let amazonSession = "AS" + "IA"
    private static let amazonExample = "IOSFODNN7" + "EXAMPLE"
    private static let google = "AI" + "za"
    private static let slack = "xo" + "xb-"
    private static let tokenPart = "ey" + "J"
    private static let serviceAccount = "service" + "_account"
    private static let skPrefix = "s" + "k-"

    private static func webToken(parts: Int) -> String {
        (0..<parts).map { index in index < 2 ? tokenPart + alphanumeric(12) : alphanumeric(16) }.joined(separator: ".")
    }

    // MARK: Texts

    /// One or more texts for every content rule, each inside a line of ordinary code.
    static let secrets: [Text] = [
        Text(name: "a private key block", text: block(privateKey), rule: .privateKeyBlock),
        Text(name: "an RSA private key block", text: block("RSA " + privateKey), rule: .privateKeyBlock),
        Text(name: "an OpenSSH private key block", text: block("OPENSSH " + privateKey), rule: .privateKeyBlock),
        Text(name: "an encrypted private key block", text: block("ENCRYPTED " + privateKey), rule: .privateKeyBlock),
        Text(name: "an EC private key block", text: block("EC " + privateKey), rule: .privateKeyBlock),
        Text(name: "a PGP private key block", text: block("PGP " + privateKey + " BLOCK"), rule: .privateKeyBlock),
    ] + ["p", "o", "u", "s", "r"].map { kind in
        Text(
            name: "a GitHub token of kind \(kind)",
            text: "token = \"\(gitHub)\(kind)_\(alphanumeric(36))\"",
            rule: .gitHubToken
        )
    } + [
        Text(name: "a GitHub token longer than today's", text: "\(gitHub)p_\(alphanumeric(40))", rule: .gitHubToken),
        Text(name: "a fine-grained GitHub token", text: "let token = \(fineGrained)\(alphanumeric(60))", rule: .gitHubToken),
        Text(name: "an AWS access key ID", text: "aws_access_key_id = \(amazon)\(amazonExample)", rule: .awsAccessKey),
        Text(name: "an AWS session key ID", text: "key: \(amazonSession)\(amazonExample)", rule: .awsAccessKey),
        Text(name: "a Google API key", text: "apiKey: '\(google)\(alphanumeric(35))'", rule: .googleAPIKey),
        Text(name: "a Google API key with - and _", text: "key=\(google)\(alphanumeric(30))-_a-_", rule: .googleAPIKey),
        Text(name: "a Slack token", text: "SLACK=\(slack)\(alphanumeric(10))", rule: .slackToken),
        Text(name: "a JSON Web Token", text: "Authorization: Bearer \(webToken(parts: 3))", rule: .jsonWebToken),
        Text(
            name: "a service account key",
            text: "{\n  \"type\": \"\(serviceAccount)\",\n  \"project_id\": \"example\"\n}",
            rule: .serviceAccountKey
        ),
        Text(name: "a service account key on one line", text: "{\"type\":\"\(serviceAccount)\"}", rule: .serviceAccountKey),
        Text(name: "an sk- key", text: "OPENROUTER_KEY=\(skPrefix)\(alphanumeric(32))", rule: .skPrefixedKey),
        Text(name: "an sk-proj- key", text: "key: \(skPrefix)proj-\(alphanumeric(40))", rule: .skPrefixedKey),
        Text(name: "an sk-or-v1- key", text: "\"\(skPrefix)or-v1-\(alphanumeric(64))\"", rule: .skPrefixedKey),
    ]

    /// Texts one step away from a secret: a rule that reports them would refuse ordinary code.
    static let nearMisses: [Text] = [
        Text(name: "a public key block", text: block("PUBLIC" + " KEY"), rule: nil),
        Text(name: "a certificate block", text: block("CERTIFICATE"), rule: nil),
        Text(name: "a private key mentioned in prose", text: "Never commit a private key.", rule: nil),
        Text(name: "a GitHub token one character short", text: "\(gitHub)p_\(alphanumeric(35))", rule: nil),
        Text(name: "a GitHub token inside a word", text: "x\(gitHub)p_\(alphanumeric(36))", rule: nil),
        Text(name: "a fine-grained GitHub token too short", text: "\(fineGrained)\(alphanumeric(59))", rule: nil),
        Text(name: "an AWS key ID one character short", text: "\(amazon)\(amazonExample.dropLast())", rule: nil),
        Text(name: "an AWS key ID inside a word", text: "X\(amazon)\(amazonExample)", rule: nil),
        Text(name: "an AWS key ID in lower case", text: (amazon + amazonExample).lowercased(), rule: nil),
        Text(name: "a Google API key one character short", text: "\(google)\(alphanumeric(34))", rule: nil),
        Text(name: "a Google API key inside a word", text: "x\(google)\(alphanumeric(35))", rule: nil),
        Text(name: "a Google API key one character long", text: "\(google)\(alphanumeric(36))", rule: nil),
        Text(name: "a Slack token one character short", text: "\(slack)\(alphanumeric(9))", rule: nil),
        Text(name: "a JSON Web Token without a signature", text: webToken(parts: 2), rule: nil),
        Text(name: "a service account without type", text: "{\"kind\": \"\(serviceAccount)\"}", rule: nil),
        Text(name: "an sk- key one character short", text: "\(skPrefix)\(alphanumeric(31))", rule: nil),
        Text(name: "an sk- key inside a word", text: "ta\(skPrefix)\(alphanumeric(32))", rule: nil),
        Text(name: "an sk- key followed by a dot", text: "\(skPrefix)\(alphanumeric(31)).a", rule: nil),
        Text(name: "a Swift line about keys", text: "let apiKey = ProcessInfo.processInfo.environment[\"API_KEY\"]", rule: nil),
        Text(name: "a reference to a secret store", text: "openrouter: secret://openrouter/api-key", rule: nil),
    ]

    // MARK: Paths

    static let keyAndCertificateExtensions = [
        "p8", "p12", "pfx", "pem", "key", "cer", "crt", "der", "jks", "keystore", "mobileprovision", "provisionprofile",
        "keychain", "keychain-db",
    ]

    /// Paths of files that hold secrets, in lower case: the `.gitignore` of the repository ignores these too.
    static let secretPaths: [Path] = keyAndCertificateExtensions.map { Path(path: "signing/dist.\($0)", rule: .keyOrCertificateFile) } + [
        Path(path: "AuthKey_TEST.p8", rule: .keyOrCertificateFile),
        Path(path: ".env", rule: .environmentFile),
        Path(path: "server/.env.production", rule: .environmentFile),
        Path(path: ".env.local", rule: .environmentFile),
        Path(path: ".env.example.local", rule: .environmentFile),
        Path(path: "my.env", rule: .environmentFile),
        Path(path: "server/prod.env", rule: .environmentFile),
        Path(path: "id_rsa", rule: .sshPrivateKeyFile),
        Path(path: "keys/id_ed25519", rule: .sshPrivateKeyFile),
        Path(path: "deploy/id_ecdsa", rule: .sshPrivateKeyFile),
        Path(path: "id_dsa", rule: .sshPrivateKeyFile),
        Path(path: ".netrc", rule: .netrcFile),
        Path(path: "home/.netrc", rule: .netrcFile),
        Path(path: "_netrc", rule: .netrcFile),
    ]

    /// Secret paths in upper or mixed case: the scan reads every path rule in any case, while `.gitignore` lists the
    /// lower-case names.
    static let upperCasePaths: [Path] = keyAndCertificateExtensions.map {
        Path(path: "Signing/Dist.\($0.uppercased())", rule: .keyOrCertificateFile)
    } + [
        Path(path: ".ENV", rule: .environmentFile),
        Path(path: "Server/.Env.Production", rule: .environmentFile),
        Path(path: "Prod.ENV", rule: .environmentFile),
        Path(path: "ID_RSA", rule: .sshPrivateKeyFile),
        Path(path: "Keys/Id_Ed25519", rule: .sshPrivateKeyFile),
        Path(path: "Home/.NETRC", rule: .netrcFile),
        Path(path: "_Netrc", rule: .netrcFile),
    ]

    /// Secret paths with a dot or a space at the end: Windows drops them when it opens a file, so `.env.` is `.env` there.
    static let trailingDotOrSpacePaths: [Path] = [
        Path(path: "signing/dist.p12.", rule: .keyOrCertificateFile),
        Path(path: "signing/dist.p8 ", rule: .keyOrCertificateFile),
        Path(path: ".env.", rule: .environmentFile),
        Path(path: ".env ", rule: .environmentFile),
        Path(path: ".env. .", rule: .environmentFile),
        Path(path: "server/prod.env.", rule: .environmentFile),
        Path(path: "id_rsa.", rule: .sshPrivateKeyFile),
        Path(path: ".netrc ", rule: .netrcFile),
    ]

    /// Paths one step away from a secret file.
    static let ordinaryPaths: [Path] = [
        ".env.example",
        "server/.env.sample",
        ".envrc",
        "my.env.swift",
        "Sources/Environment.swift",
        "id_rsa.pub",
        "docs/id_rsa.md",
        "Sources/Keychain.swift",
        "Sources/KeyStore.swift",
        "docs/keys.md",
        ".netrc.md",
        "netrc",
        "Certificates/README.md",
        "p8",
    ].map { Path(path: $0, rule: nil) }
}
