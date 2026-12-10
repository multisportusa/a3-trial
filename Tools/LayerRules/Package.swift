// swift-tools-version: 6.0
// The layer rules (S3a) as their own package with no dependencies: it only reads source files, so it never builds a UI
// target for macOS (v2.4 review m3). Run: swift test --package-path Tools/LayerRules
import PackageDescription
let package = Package(name: "LayerRules", targets: [.testTarget(name: "LayerRulesTests")])
