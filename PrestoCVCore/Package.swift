// swift-tools-version: 6.1
import PackageDescription

// CV Authoring, and CV Import downstream of it (docs/architecture/modules.md).
var products: [Product] = [
    .library(name: "PrestoCVDomain", targets: ["PrestoCVDomain"]),
    .library(name: "PrestoCVApplication", targets: ["PrestoCVApplication"]),
    .library(name: "PrestoCVPersistence", targets: ["PrestoCVPersistence"]),
    .library(name: "PrestoCVCoreTestSupport", targets: ["PrestoCVCoreTestSupport"]),
    .library(name: "PrestoCVImporting", targets: ["PrestoCVImporting"]),
    .library(name: "PrestoCVImportingTestSupport", targets: ["PrestoCVImportingTestSupport"]),
    .library(name: "BoundedZip", targets: ["BoundedZip"]),
]
let logging = Target.Dependency.product(name: "DiagnosticLogging", package: "DiagnosticLogging")
let loggingTestSupport = Target.Dependency.product(name: "DiagnosticLoggingTestSupport", package: "DiagnosticLogging")
let trace = Target.Dependency.product(name: "DiagnosticTrace", package: "DiagnosticTrace")
let traceTestSupport = Target.Dependency.product(name: "DiagnosticTraceTestSupport", package: "DiagnosticTrace")
var targets: [Target] = [
    .target(name: "PrestoCVDomain"),
    .target(name: "PrestoCVApplication", dependencies: ["PrestoCVDomain"]),
    // The store logs what it sets aside as damaged through the logger it is given (ADR 0030).
    .target(name: "PrestoCVPersistence", dependencies: ["PrestoCVApplication", "PrestoCVDomain", logging]),
    .target(name: "PrestoCVCoreTestSupport", dependencies: ["PrestoCVApplication", "PrestoCVDomain"]),
    .testTarget(name: "PrestoCVAuthoringTests", dependencies: ["PrestoCVDomain", "PrestoCVApplication", "PrestoCVCoreTestSupport"]),
    .testTarget(
        name: "PrestoCVPersistenceTests",
        dependencies: ["PrestoCVPersistence", "PrestoCVDomain", "PrestoCVApplication", "PrestoCVCoreTestSupport", logging, loggingTestSupport]
    ),
    // CV Import (ADR 0027): downstream of Authoring, whose value objects it reads.
    // It logs its decisions through the logger it is given (ADR 0030), and traces a text import's steps (ADR 0032).
    // The page beside the LinkedIn reader says which files and columns it reads; its tests hold the reader to it.
    .target(
        name: "PrestoCVImporting", dependencies: ["PrestoCVDomain", "BoundedZip", logging, trace], exclude: ["LinkedIn/README.md"]
    ),
    // Imports that no reader read, for the tests of what consumes them: it uses what the package keeps to itself. Also
    // what the corpus's scans must give, for the two tests that read them.
    .target(name: "PrestoCVImportingTestSupport", dependencies: ["PrestoCVImporting", "PrestoCVDomain"]),
    // The synthetic corpus is shared with the PDFKit reader's tests, so it sits next to both test targets. The tests of
    // LinkedIn's archive read invented archives through the ZIP reader.
    .testTarget(
        name: "PrestoCVImportingTests",
        dependencies: [
            "PrestoCVImporting", "PrestoCVImportingTestSupport", "PrestoCVDomain", "BoundedZip", "BoundedZipTestSupport",
            logging, loggingTestSupport, trace, traceTestSupport,
        ],
        resources: [.copy("../ImportFixtures"), .copy("../../Sources/PrestoCVImporting/LinkedIn/README.md")]
    ),
    // Reads the wanted entries of a ZIP archive in memory, within bounds (#166): its own module, with no dependency.
    .target(name: "BoundedZip", exclude: ["README.md"]),
    // Builds invented archives, with every field a damaged or hostile one can hold.
    .target(name: "BoundedZipTestSupport"),
    .testTarget(name: "BoundedZipTests", dependencies: ["BoundedZip", "BoundedZipTestSupport"]),
]

// Apple-only adapters (the platform column of docs/architecture/modules.md): not part of a Linux build.
#if !os(Linux)
products.append(.library(name: "PrestoCVImportingPDFKit", targets: ["PrestoCVImportingPDFKit"]))
products.append(.library(name: "PrestoCVApplicationNaturalLanguage", targets: ["PrestoCVApplicationNaturalLanguage"]))
products.append(.library(name: "PrestoCVImportingVision", targets: ["PrestoCVImportingVision"]))
targets += [
    // PDFKit raises an Objective-C exception that Swift cannot catch while it builds a page's attributed string (#428).
    .target(name: "PrestoCVPDFKitCatching"),
    .testTarget(name: "PrestoCVPDFKitCatchingTests", dependencies: ["PrestoCVPDFKitCatching"]),
    .target(name: "PrestoCVImportingPDFKit", dependencies: ["PrestoCVImporting", "PrestoCVPDFKitCatching", logging]),
    .testTarget(
        name: "PrestoCVImportingPDFKitTests",
        dependencies: ["PrestoCVImportingPDFKit", "PrestoCVImporting", logging, loggingTestSupport, trace],
        resources: [.copy("../ImportFixtures")]
    ),
    // Recognises the text of a scanned PDF with Vision, on the device (#167). Its contract test reads the corpus's scans
    // through both readers, as the app does.
    .target(name: "PrestoCVImportingVision", dependencies: ["PrestoCVImporting", logging]),
    .testTarget(
        name: "PrestoCVImportingVisionTests",
        dependencies: [
            "PrestoCVImportingVision", "PrestoCVImportingPDFKit", "PrestoCVImporting", "PrestoCVImportingTestSupport", logging,
            loggingTestSupport, trace,
        ],
        resources: [.copy("../ImportFixtures")]
    ),
    // Reads which language a text is written in with the system's recognizer (#407).
    .target(name: "PrestoCVApplicationNaturalLanguage", dependencies: ["PrestoCVApplication", "PrestoCVDomain"]),
    .testTarget(
        name: "PrestoCVApplicationNaturalLanguageTests",
        dependencies: ["PrestoCVApplicationNaturalLanguage", "PrestoCVApplication", "PrestoCVDomain"]
    ),
]
#endif

// Legacy targets: declared only on Apple hosts, and deleted when their replacement is wired in (ADR 0012).
#if !os(Linux)
products.append(.library(name: "PrestoCVCore", targets: ["PrestoCVCore"]))
targets += [
    .target(name: "PrestoCVCore"),
    .testTarget(name: "PrestoCVCoreTests", dependencies: ["PrestoCVCore"]),
]
#endif

let package = Package(
    name: "PrestoCVCore",
    platforms: [.iOS("26.5"), .macOS("26.0")],
    products: products,
    // The edges between the packages (docs/architecture/modules.md): the logging interface, which has no dependency, and
    // the trace of a test build, which depends only on it (ADR 0032).
    dependencies: [.package(path: "../DiagnosticLogging"), .package(path: "../DiagnosticTrace")],
    targets: targets
)
