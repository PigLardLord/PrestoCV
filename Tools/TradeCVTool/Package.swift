// swift-tools-version: 6.1
import PackageDescription

// The edge of the TradeCVs package for files (issue #610) and for the model (issue #612): `trade-cv check` refuses a
// trade's CV that would put words in the person's mouth, `trade-cv fill` prints the CV of one person, `trade-cv generate`
// asks the model for a trade's whole CV within a spending limit. Run from the repository root:
// `swift run --package-path Tools/TradeCVTool trade-cv check <cv.json> --norms <list.json>…`
// `swift run --package-path Tools/TradeCVTool trade-cv fill <cv.json> --answers <answers.json> [--norms <list.json>…] --seed <id>`
// `swift run --package-path Tools/TradeCVTool trade-cv generate --inputs <inputs.json> --config <config.json>
//      --ledger <ledger.jsonl> --cap-usd <amount> --out <folder> [--secrets <secrets.json>] [--new-ledger] [--replace]`
// The config and the secrets bundle live outside the repository; Samples/ shows their form with placeholders.
// `swift run --package-path Tools/TradeCVTool trade-cv page --cvs <dir> --people <dir> --market <code> --out <page.html> [--verdicts <dir>] [--norms <list.json>…]` (issue #614)
let package = Package(
    name: "TradeCVTool",
    platforms: [.macOS("26.0")],
    dependencies: [.package(path: "../../TradeCVs")],
    targets: [
        .target(name: "TradeCVGeneration", dependencies: [.product(name: "TradeCVs", package: "TradeCVs")]),
        .target(
            name: "TradeCVCommand",
            dependencies: ["TradeCVGeneration", .product(name: "TradeCVs", package: "TradeCVs")]),
        .target(name: "TradeCVEdge", dependencies: ["TradeCVCommand", "TradeCVGeneration"]),
        .target(name: "TradeCVPage", dependencies: [.product(name: "TradeCVs", package: "TradeCVs")]),
        .executableTarget(name: "trade-cv", dependencies: ["TradeCVCommand", "TradeCVEdge", "TradeCVPage"]),
        .testTarget(
            name: "TradeCVGenerationTests",
            dependencies: ["TradeCVGeneration", .product(name: "TradeCVs", package: "TradeCVs")]),
        .testTarget(name: "TradeCVEdgeTests", dependencies: ["TradeCVEdge", "TradeCVGeneration"]),
        .testTarget(name: "TradeCVCommandTests", dependencies: ["TradeCVCommand", "TradeCVGeneration"]),
        .testTarget(
            name: "TradeCVPageTests",
            dependencies: ["TradeCVPage", .product(name: "TradeCVs", package: "TradeCVs")]),
    ]
)
