// swift-tools-version: 6.1
import PackageDescription

// The code of the app that signs the phrase bank (ADR 0048, sections 3 and 8, #868), but for its screens. It depends on
// the two domains of TradeCVs alone and on nothing from outside the repository, since it holds the key every update
// depends on: `SigningAppTests` in Tools/SourceChecks holds that. The rules and the view models build and run their
// tests on Linux; in BankSigningPhone, what calls Apple's frameworks builds on Apple platforms alone.
let package = Package(
    name: "BankSigning",
    platforms: [.iOS("26.5"), .macOS("26.0")],
    products: [
        .library(name: "BankSigning", targets: ["BankSigning"]),
        .library(name: "BankSigningPresentation", targets: ["BankSigningPresentation"]),
        .library(name: "BankSigningPhone", targets: ["BankSigningPhone"]),
    ],
    dependencies: [.package(path: "../../TradeCVs")],
    targets: [
        .target(
            name: "BankSigning",
            dependencies: [
                .product(name: "TradeCVs", package: "TradeCVs"),
                .product(name: "PhraseBankUpdates", package: "TradeCVs"),
            ]),
        .target(
            name: "BankSigningPresentation",
            dependencies: ["BankSigning", .product(name: "PhraseBankUpdates", package: "TradeCVs")]),
        .target(
            name: "BankSigningPhone",
            dependencies: ["BankSigning", .product(name: "PhraseBankUpdates", package: "TradeCVs")]),
        .testTarget(
            name: "BankSigningTests",
            dependencies: [
                "BankSigning", "BankSigningPresentation",
                .product(name: "TradeCVs", package: "TradeCVs"),
                .product(name: "PhraseBankUpdates", package: "TradeCVs"),
            ]),
        .testTarget(
            name: "BankSigningPhoneTests",
            dependencies: [
                "BankSigning", "BankSigningPhone", .product(name: "PhraseBankUpdates", package: "TradeCVs"),
            ]),
    ]
)
