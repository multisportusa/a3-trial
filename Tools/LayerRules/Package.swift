// swift-tools-version: 6.0
// The layer judge: reads a repository's files as data and a layer map (JSON), reports every breach.
// App-free on purpose: it names no app and no layer; an app supplies only its map. Builds on Linux.
// One dependency, pinned exact with its revision in Package.resolved (CI builds with --force-resolved-versions):
// swift-syntax's SwiftParser, the Swift project's own parser, decides which modules a file brings in.
import PackageDescription

let package = Package(
    name: "LayerRules",
    products: [
        .executable(name: "layer-rules", targets: ["layer-rules"]),
        .library(name: "LayerRulesKit", targets: ["LayerRulesKit"]),
    ],
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-syntax.git", exact: "600.0.1"),
    ],
    targets: [
        .target(name: "LayerRulesKit", dependencies: [
            .product(name: "SwiftParser", package: "swift-syntax"),
            .product(name: "SwiftSyntax", package: "swift-syntax"),
        ]),
        .executableTarget(name: "layer-rules", dependencies: ["LayerRulesKit"]),
    ]
)
