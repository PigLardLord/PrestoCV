// swift-tools-version: 6.1
import PackageDescription

// The whole CV of a trade for one market (ADR 0036 and its amendment of 2026-11-29, docs/architecture/modules.md): its
// form, the filler that fills it with a person's answers, and the check that refuses a CV that would put words in the
// person's mouth; the coach's questions that gather those answers (#846); and the forms each market ships, as resources
// with the list of those the owner has approved (#866); and the rules that decide which files of the phrase bank a
// device may use, with the stores that keep them on the disk, the site they come from and the floor (ADR 0048, #868).
// A leaf package with three pure targets, one adapter that reads resources and one that writes files: they build and
// run their tests on Linux, and the pure targets build for Android. In the adapters of the site and of the keychain,
// what calls Apple's frameworks builds on Apple platforms alone, and the rules it follows are tested on Linux too.
let package = Package(
    name: "TradeCVs",
    platforms: [.iOS("26.5"), .macOS("26.0")],
    products: [
        .library(name: "TradeCVs", targets: ["TradeCVs"]),
        .library(name: "TradeCoach", targets: ["TradeCoach"]),
        .library(name: "TradeCVsBundled", targets: ["TradeCVsBundled"]),
        .library(name: "PhraseBankUpdates", targets: ["PhraseBankUpdates"]),
        .library(name: "PhraseBankDisk", targets: ["PhraseBankDisk"]),
        .library(name: "PhraseBankSite", targets: ["PhraseBankSite"]),
        .library(name: "PhraseBankKeychain", targets: ["PhraseBankKeychain"]),
    ],
    targets: [
        .target(name: "TradeCVs"),
        .target(name: "TradeCoach", dependencies: ["TradeCVs"]),
        .target(
            name: "TradeCVsBundled", dependencies: ["TradeCVs", "PhraseBankUpdates"],
            resources: [.copy("Forms"), .copy("Bank")]
        ),
        .target(name: "PhraseBankUpdates", dependencies: ["TradeCVs"]),
        .target(name: "PhraseBankDisk", dependencies: ["PhraseBankUpdates"]),
        .target(name: "PhraseBankSite", dependencies: ["PhraseBankUpdates"]),
        .target(name: "PhraseBankKeychain", dependencies: ["PhraseBankUpdates"]),
        .testTarget(name: "TradeCVsTests", dependencies: ["TradeCVs"]),
        .testTarget(name: "TradeCoachTests", dependencies: ["TradeCoach", "TradeCVs"]),
        .testTarget(
            name: "TradeCVsBundledTests",
            dependencies: ["TradeCVsBundled", "TradeCoach", "TradeCVs", "PhraseBankUpdates"]
        ),
        .testTarget(
            name: "PhraseBankUpdatesTests",
            dependencies: ["PhraseBankUpdates", "PhraseBankDisk", "TradeCVs", "TradeCVsBundled"]
        ),
        .testTarget(name: "PhraseBankSiteTests", dependencies: ["PhraseBankSite", "PhraseBankUpdates"]),
        .testTarget(name: "PhraseBankKeychainTests", dependencies: ["PhraseBankKeychain", "PhraseBankUpdates"]),
    ]
)
