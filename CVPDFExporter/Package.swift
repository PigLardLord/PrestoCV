// swift-tools-version: 6.0
import PackageDescription

// Design Catalog and Document Rendering: standalone, no dependency on any PrestoCV package (ADR 0002), and portable to
// a Linux backend. The targets are empty until the migration fills them (docs/architecture/modules.md).
var products: [Product] = [
    .library(name: "CVDocumentModel", targets: ["CVDocumentModel"]),
    .library(name: "CVDesignCatalog", targets: ["CVDesignCatalog"]),
    .library(name: "CVDesignCatalogFileStore", targets: ["CVDesignCatalogFileStore"]),
    .library(name: "CVBundledDesigns", targets: ["CVBundledDesigns"]),
    .library(name: "CVRendering", targets: ["CVRendering"]),
    .library(name: "CVBundledHeadings", targets: ["CVBundledHeadings"]),
    .library(name: "CVRenderingTestSupport", targets: ["CVRenderingTestSupport"]),
]
var dependencies: [Package.Dependency] = []
var targets: [Target] = [
    .target(name: "CVDocumentModel"),
    .target(name: "CVDesignCatalog"),
    .target(name: "CVDesignCatalogFileStore", dependencies: ["CVDesignCatalog"]),
    .target(name: "CVBundledDesigns", dependencies: ["CVDesignCatalog"], resources: [.copy("Designs")]),
    .target(name: "CVRendering", dependencies: ["CVDocumentModel", "CVDesignCatalog"]),
    .target(name: "CVBundledHeadings", dependencies: ["CVRendering"], resources: [.copy("Headings")]),
    .target(name: "CVRenderingTestSupport", dependencies: ["CVRendering", "CVDocumentModel", "CVDesignCatalog", "CVBundledHeadings"]),
    // The markup contract page, which MarkupContractPageTests holds the code to. The test reads it from its bundle: a
    // simulator may run it where the repository is not.
    .testTarget(name: "CVDesignCatalogTests", dependencies: ["CVDesignCatalog", "CVBundledDesigns", "CVRenderingTestSupport"], resources: [.copy("../../Docs/markup-contract.md")]),
    .testTarget(name: "CVDesignCatalogFileStoreTests", dependencies: ["CVDesignCatalogFileStore", "CVDesignCatalog", "CVRenderingTestSupport"]),
    .testTarget(
        name: "CVRenderingTests",
        dependencies: ["CVRendering", "CVRenderingTestSupport", "CVDocumentModel", "CVBundledDesigns", "CVBundledHeadings", "CVDesignCatalog"],
        resources: [.copy("Golden"), .copy("../../Docs/cv-document.schema.json"), .copy("../LayoutReferences")]
    ),
]

// Apple-only adapters (the platform column of docs/architecture/modules.md): not part of a Linux build.
#if !os(Linux)
products += [
    .library(name: "CVRenderingWebKitSupport", targets: ["CVRenderingWebKitSupport"]),
    .library(name: "CVRenderingIOS", targets: ["CVRenderingIOS"]),
    .library(name: "CVRenderingMacOS", targets: ["CVRenderingMacOS"]),
    .library(name: "CVRenderingPDFKitInspector", targets: ["CVRenderingPDFKitInspector"]),
]
targets += [
    .target(name: "CVRenderingWebKitSupport", dependencies: ["CVRendering"]),
    .target(name: "CVRenderingIOS", dependencies: ["CVRenderingWebKitSupport", "CVRendering"]),
    .target(name: "CVRenderingMacOS", dependencies: ["CVRenderingWebKitSupport", "CVRendering"]),
    // PDFKit raises an Objective-C exception that Swift cannot catch while it builds a selection's attributed string (#428).
    .target(name: "CVRenderingPDFKitCatching"),
    .testTarget(name: "CVRenderingPDFKitCatchingTests", dependencies: ["CVRenderingPDFKitCatching"]),
    .target(name: "CVRenderingPDFKitInspector", dependencies: ["CVRendering", "CVRenderingPDFKitCatching"]),
    // The native renderer checks both platforms run (#78, #80): a library, since Swift Testing runs no tests from one,
    // and each platform's test target wraps every check in a one-line test.
    .target(name: "CVRenderingNativeTestSupport", dependencies: [
        "CVRendering", "CVRenderingTestSupport", "CVRenderingPDFKitInspector", "CVRenderingPDFKitCatching", "CVDocumentModel",
        "CVDesignCatalog", "CVBundledHeadings", "CVBundledDesigns",
    ]),
    .testTarget(name: "CVRenderingPDFKitInspectorTests", dependencies: [
        "CVRenderingPDFKitInspector", "CVRendering", "CVRenderingNativeTestSupport",
    ]),
    .testTarget(name: "CVRenderingWebKitSupportTests", dependencies: ["CVRenderingWebKitSupport", "CVRendering", "CVRenderingNativeTestSupport"]),
    .testTarget(name: "CVRenderingIOSTests", dependencies: [
        "CVRenderingIOS", "CVRenderingWebKitSupport", "CVRenderingPDFKitInspector", "CVRendering", "CVRenderingTestSupport",
        "CVDesignCatalog", "CVBundledDesigns",
        "CVRenderingNativeTestSupport",
    ], resources: [.copy("../LayoutReferences")]),
    .testTarget(name: "CVRenderingMacOSTests", dependencies: [
        "CVRenderingMacOS", "CVRenderingWebKitSupport", "CVRenderingPDFKitInspector", "CVRendering", "CVRenderingTestSupport",
        "CVDocumentModel", "CVDesignCatalog", "CVBundledDesigns", "CVBundledHeadings",
        "CVRenderingNativeTestSupport",
    ], resources: [.copy("../LayoutReferences"), .copy("ExampleCVs")]),
]
#endif

// Legacy targets: declared only on Apple hosts, and deleted when their replacement is wired in (ADR 0012).
#if !os(Linux)
products.append(.library(name: "CVPDFExporter", targets: ["CVPDFExporter"]))
targets += [
    .target(
        name: "CVPDFExporter",
        path: "Sources/CVPDFExporter",
        resources: [.copy("../../Resources/Templates")]
    ),
    .testTarget(name: "CVPDFExporterTests", dependencies: ["CVPDFExporter"], path: "Tests/CVPDFExporterTests"),
]
#endif

let package = Package(
    name: "CVPDFExporter",
    platforms: [.iOS("26.5"), .macOS("26.0")],
    products: products,
    dependencies: dependencies,
    targets: targets
)
