// swift-tools-version: 6.0
// The layer judge: reads a repository's files as text and a layer map (JSON), reports every breach.
// App-free on purpose: it names no app and no layer; an app supplies only its map. No dependencies. Builds on Linux.
import PackageDescription

let package = Package(
    name: "LayerRules",
    products: [
        .executable(name: "layer-rules", targets: ["layer-rules"]),
        .library(name: "LayerRulesKit", targets: ["LayerRulesKit"]),
    ],
    targets: [
        .target(name: "LayerRulesKit"),
        .executableTarget(name: "layer-rules", dependencies: ["LayerRulesKit"]),
    ]
)
