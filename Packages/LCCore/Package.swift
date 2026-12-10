// swift-tools-version: 6.0
// The inner layers. Plain Swift + Foundation only: this package also builds and tests on Linux, so no Apple UI or
// device framework can get into Domain or Application without the Linux build failing.
import PackageDescription

let package = Package(
    name: "LCCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "Domain", targets: ["Domain"]),
        .library(name: "Application", targets: ["Application"]),
    ],
    dependencies: [.package(url: "https://github.com/apple/swift-numerics", exact: "1.1.1")],
    targets: [
        .target(name: "Domain", dependencies: [.product(name: "RealModule", package: "swift-numerics")]),                                   // what a departure is; no I/O
        .target(name: "Application", dependencies: ["Domain"]),    // use cases, ports (protocols), screen state
        .testTarget(name: "DomainTests", dependencies: ["Domain"]),
        .testTarget(name: "ApplicationTests", dependencies: ["Application", "Domain"]),
    ]
)
