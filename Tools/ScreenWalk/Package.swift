// swift-tools-version: 6.1
import PackageDescription

// The screen walk's tool (issue #731): `screen-walk compare` lists the pictures that changed between two walks, with a
// picture of each change, and `screen-walk index` checks that a walk took every stop in light and dark and writes its
// page. docs/ci.md, section "The screen walk", says how a walk is taken and how to read the result. It reads PNG files
// with the inflater of `BoundedZip`, so it needs no package from outside the repository. Run from the repository root,
// in a release build (a debug build decodes a picture several times slower):
// `swift run -c release --package-path Tools/ScreenWalk screen-walk compare <before png folder> <after png folder> [--noise <png folder>] [--out <folder>]`
// `swift run -c release --package-path Tools/ScreenWalk screen-walk index <walk folder>`
let package = Package(
    name: "ScreenWalk",
    platforms: [.macOS("26.0")],
    dependencies: [.package(path: "../../PrestoCVCore")],
    targets: [
        .target(name: "ScreenWalkTools", dependencies: [.product(name: "BoundedZip", package: "PrestoCVCore")]),
        .executableTarget(name: "screen-walk", dependencies: ["ScreenWalkTools"]),
        // The tests inflate the writer's streams with BoundedZip, apart from the reader
        .testTarget(
            name: "ScreenWalkToolsTests",
            dependencies: ["ScreenWalkTools", .product(name: "BoundedZip", package: "PrestoCVCore")]),
    ]
)
