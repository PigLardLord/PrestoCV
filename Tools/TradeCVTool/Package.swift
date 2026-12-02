// swift-tools-version: 6.1
import PackageDescription

// The edge of the TradeCVs package for files (issue #610): `trade-cv check` refuses a trade's CV that would put words in
// the person's mouth, `trade-cv fill` prints the CV of one person. Run from the repository root:
// `swift run --package-path Tools/TradeCVTool trade-cv check <cv.json> --norms <list.json>…`
// `swift run --package-path Tools/TradeCVTool trade-cv fill <cv.json> --answers <answers.json> [--norms <list.json>…] --seed <id>`
// `swift run --package-path Tools/TradeCVTool trade-cv page --cvs <dir> --people <dir> --market <code> --out <page.html> [--verdicts <dir>] [--norms <list.json>…]` (issue #614)
let package = Package(
    name: "TradeCVTool",
    platforms: [.macOS("26.0")],
    dependencies: [.package(path: "../../TradeCVs")],
    targets: [
        .target(name: "TradeCVCommand", dependencies: [.product(name: "TradeCVs", package: "TradeCVs")]),
        .target(name: "TradeCVPage", dependencies: [.product(name: "TradeCVs", package: "TradeCVs")]),
        .executableTarget(name: "trade-cv", dependencies: ["TradeCVCommand", "TradeCVPage"]),
        .testTarget(name: "TradeCVCommandTests", dependencies: ["TradeCVCommand"]),
        .testTarget(
            name: "TradeCVPageTests",
            dependencies: ["TradeCVPage", .product(name: "TradeCVs", package: "TradeCVs")]),
    ]
)
