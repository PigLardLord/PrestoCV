// swift-tools-version: 6.1
import PackageDescription

// The whole CV of a trade for one market (ADR 0036 and its amendment of 2026-11-29, docs/architecture/modules.md): its
// form, the filler that fills it with a person's answers, and the check that refuses a CV that would put words in the
// person's mouth. A leaf package with one pure target: it builds and runs its tests on Linux, and builds for Android.
let package = Package(
    name: "TradeCVs",
    platforms: [.iOS("26.5"), .macOS("26.0")],
    products: [
        .library(name: "TradeCVs", targets: ["TradeCVs"]),
    ],
    targets: [
        .target(name: "TradeCVs"),
        .testTarget(name: "TradeCVsTests", dependencies: ["TradeCVs"]),
    ]
)
