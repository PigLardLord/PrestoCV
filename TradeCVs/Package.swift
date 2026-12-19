// swift-tools-version: 6.1
import PackageDescription

// The whole CV of a trade for one market (ADR 0036 and its amendment of 2026-11-29, docs/architecture/modules.md): its
// form, the filler that fills it with a person's answers, and the check that refuses a CV that would put words in the
// person's mouth; and the coach's questions that gather those answers (#846). A leaf package with two pure targets:
// they build and run their tests on Linux, and build for Android.
let package = Package(
    name: "TradeCVs",
    platforms: [.iOS("26.5"), .macOS("26.0")],
    products: [
        .library(name: "TradeCVs", targets: ["TradeCVs"]),
        .library(name: "TradeCoach", targets: ["TradeCoach"]),
    ],
    targets: [
        .target(name: "TradeCVs"),
        .target(name: "TradeCoach", dependencies: ["TradeCVs"]),
        .testTarget(name: "TradeCVsTests", dependencies: ["TradeCVs"]),
        .testTarget(name: "TradeCoachTests", dependencies: ["TradeCoach", "TradeCVs"]),
    ]
)
