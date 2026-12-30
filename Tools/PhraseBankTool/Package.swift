// swift-tools-version: 6.1
import PackageDescription

// The tool that publishes the phrase bank (ADR 0048, section 8, #868): `phrase-bank` does every step of a publication
// that needs no private key. docs/maintainers/phrase-bank-publishing.md has the commands, in order. It stands beside
// TradeCVTool, which writes and checks the content, because it alone needs swift-crypto and gets a security review.
let package = Package(
    name: "PhraseBankTool",
    platforms: [.macOS("26.0")],
    dependencies: [
        .package(path: "../../TradeCVs"),
        // For the tests alone: what the tool writes, the signing app reads, and the other way round.
        .package(path: "../../PhraseBankSigner/BankSigning"),
        .package(url: "https://github.com/apple/swift-crypto.git", exact: "4.5.2"),
    ],
    targets: [
        .target(
            name: "PhraseBankPublishing",
            dependencies: [
                .product(name: "TradeCVs", package: "TradeCVs"),
                .product(name: "PhraseBankUpdates", package: "TradeCVs"),
            ]),
        .target(
            name: "PhraseBankEdge",
            dependencies: [
                "PhraseBankPublishing", .product(name: "PhraseBankUpdates", package: "TradeCVs"),
                .product(name: "Crypto", package: "swift-crypto"),
            ]),
        .executableTarget(name: "phrase-bank", dependencies: ["PhraseBankPublishing", "PhraseBankEdge"]),
        .testTarget(
            name: "PhraseBankPublishingTests",
            dependencies: [
                "PhraseBankPublishing", "PhraseBankEdge", .product(name: "PhraseBankUpdates", package: "TradeCVs"),
                .product(name: "BankSigning", package: "BankSigning"),
                .product(name: "Crypto", package: "swift-crypto"),
            ]),
        .testTarget(
            name: "PhraseBankEdgeTests",
            dependencies: [
                "PhraseBankPublishing", "PhraseBankEdge", .product(name: "PhraseBankUpdates", package: "TradeCVs"),
                .product(name: "Crypto", package: "swift-crypto"),
            ]),
    ]
)
