// swift-tools-version: 6.0
import PackageDescription

// AI Drafting (docs/architecture/modules.md): the correction of a text the person wrote (ADR 0047).
var products: [Product] = [
    .library(name: "CVDrafting", targets: ["CVDrafting"]),
]
var targets: [Target] = [
    .target(name: "CVDrafting", dependencies: [.product(name: "DiagnosticLogging", package: "DiagnosticLogging")]),
    .target(name: "CVDraftingTestSupport", dependencies: ["CVDrafting"]),
    .testTarget(name: "CVDraftingTests", dependencies: [
        "CVDrafting", "CVDraftingTestSupport", .product(name: "DiagnosticLogging", package: "DiagnosticLogging"),
        .product(name: "DiagnosticLoggingTestSupport", package: "DiagnosticLogging"),
    ]),
]
var dependencies: [Package.Dependency] = [.package(path: "../DiagnosticLogging")]

// Apple-only adapters (the platform column of docs/architecture/modules.md): not part of a Linux build.
#if !os(Linux)
products.append(.library(name: "CVDraftingFoundationModels", targets: ["CVDraftingFoundationModels"]))
targets.append(.target(name: "CVDraftingFoundationModels", dependencies: ["CVDrafting"]))
targets.append(.testTarget(name: "CVDraftingFoundationModelsTests", dependencies: [
    "CVDraftingFoundationModels", "CVDrafting",
]))
products.append(.library(name: "CVDraftingSpellChecker", targets: ["CVDraftingSpellChecker"]))
targets.append(.target(name: "CVDraftingSpellChecker", dependencies: ["CVDrafting"]))
targets.append(.testTarget(name: "CVDraftingSpellCheckerTests", dependencies: [
    "CVDraftingSpellChecker", "CVDrafting", "CVDraftingTestSupport",
]))
#endif

// Legacy targets: declared only on Apple hosts, and deleted when their replacement is wired in (ADR 0012).
#if !os(Linux)
dependencies += [.package(path: "../DiagnosticTrace")]
products.append(.library(name: "CVGeneratorAI", targets: ["CVGeneratorAI"]))
targets += [
    .target(
        name: "CVGeneratorAI",
        dependencies: [
            .product(name: "DiagnosticLogging", package: "DiagnosticLogging"),
            .product(name: "DiagnosticTrace", package: "DiagnosticTrace"),
        ],
        path: "Sources/CVGeneratorAI"
    ),
    .testTarget(
        name: "CVGeneratorAITests",
        dependencies: [
            "CVGeneratorAI", .product(name: "DiagnosticLogging", package: "DiagnosticLogging"),
            .product(name: "DiagnosticLoggingTestSupport", package: "DiagnosticLogging"),
            .product(name: "DiagnosticTrace", package: "DiagnosticTrace"),
            .product(name: "DiagnosticTraceTestSupport", package: "DiagnosticTrace"),
        ],
        path: "Tests/CVGeneratorAITests"
    ),
]
#endif

let package = Package(
    name: "CVGeneratorAI",
    platforms: [.iOS("26.5"), .macOS("26.0")],
    products: products,
    dependencies: dependencies,
    targets: targets
)
