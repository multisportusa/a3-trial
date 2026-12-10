import XCTest
import Foundation

/// The layer rules as a test (seconds). Package.swift already stops one layer importing another it does not declare;
/// this also stops Apple's UI and device frameworks being imported into the wrong layer, and makes every new target
/// get a rule. Each rule: the only modules a layer may import.
final class LayerRulesTests: XCTestCase {
    static let root = URL(fileURLWithPath: #filePath)            // .../Tools/LayerRules/Tests/LayerRulesTests/x.swift
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()

    static func allowed(for layer: String) -> Set<String>? {
        switch layer {
        case "Domain": return ["RealModule"]                       // pure core: maths only (P2 S2)
        case "Application": return ["Domain"]
        case "ActivityContract": return ["ActivityKit"]             // data-only contract (P2 Contracts)
        case "Device": return ["Foundation", "Domain", "Application", "ActivityContract", "ActivityKit", "StoreKit",
                               "CoreLocation", "MapKit", "WeatherKit", "Network", "os", "UserNotifications", "BackgroundTasks"]
        case "Presentation": return ["SwiftUI", "Observation", "Domain", "Application"]
        case "LiveActivityUI": return ["SwiftUI", "WidgetKit", "ActivityKit", "ActivityContract"]
        case _ where layer.hasPrefix("Theme"): return ["SwiftUI", "Presentation"]
        case "App": return Set(["SwiftUI", "Foundation", "Domain", "Application", "Device", "Presentation"])
                    .union(themeTargets())
        case "Widgets": return ["SwiftUI", "WidgetKit", "LiveActivityUI"]   // the widget extension's shell
        default: return nil
        }
    }

    static func themeTargets() -> Set<String> {
        let dir = root.appendingPathComponent("Packages/LCApple/Sources")
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        return Set(names.filter { $0.hasPrefix("Theme") })
    }

    /// Module names a source file imports (any import form, including `@testable` and `import struct X.Y`).
    static func imports(in source: String) -> [String] {
        // Comments and string literals removed first; then EVERY `import` token counts, not only one at a line start
        // (review m4: `; import Foundation` mid-line).
        var s = source
        for pattern in [#"/\*[\s\S]*?\*/"#, #"//[^\n]*"#, #"\"\"\"[\s\S]*?\"\"\""#, #"\"(?:\\.|[^\"\\\n])*\""#] {
            s = s.replacingOccurrences(of: pattern, with: " ", options: .regularExpression)
        }
        let re = try! NSRegularExpression(pattern:
            #"(?:^|[;{}\s])(?:@\w+(?:\([^)]*\))?\s+)*import\s+(?:(?:typealias|struct|class|enum|protocol|let|var|func)\s+)?([A-Za-z_][A-Za-z0-9_]*)"#)
        let ns = s as NSString
        return re.matches(in: s, range: NSRange(location: 0, length: ns.length)).map { ns.substring(with: $0.range(at: 1)) }
    }

    /// Every layer folder: (layer name, folder).
    static func layers() -> [(String, URL)] {
        var out: [(String, URL)] = []
        for pkg in ["Packages/LCCore/Sources", "Packages/LCApple/Sources"] {
            let dir = root.appendingPathComponent(pkg)
            for name in (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? [] where !name.hasPrefix(".") {
                out.append((name, dir.appendingPathComponent(name)))
            }
        }
        out.append(("App", root.appendingPathComponent("App")))
        out.append(("Widgets", root.appendingPathComponent("Widgets")))
        return out
    }

    func testEveryLayerImportsOnlyWhatItMay() throws {
        var breaches: [String] = []
        let layers = Self.layers()
        XCTAssertGreaterThanOrEqual(layers.count, 7, "layer folders not found under \(Self.root.path)")
        for (layer, dir) in layers {
            guard let allowed = Self.allowed(for: layer) else {
                breaches.append("\(layer): a new target with no layer rule; add it to LayerRulesTests.allowed")
                continue
            }
            let files = FileManager.default.enumerator(atPath: dir.path)?.compactMap { $0 as? String }.filter { $0.hasSuffix(".swift") } ?? []
            for file in files {
                let text = try String(contentsOf: dir.appendingPathComponent(file), encoding: .utf8)
                for module in Self.imports(in: text) where !allowed.contains(module) {
                    breaches.append("\(layer)/\(file) imports \(module)")
                }
            }
        }
        XCTAssertEqual(breaches, [], "layer rule broken:\n" + breaches.joined(separator: "\n"))
    }

    /// Every shell is one small wiring file (review m7), counted in sub-folders too (v2.4 review M1c): the app (80 lines),
    /// the widget extension (25 lines). S3b also holds each shell to its one built object.
    func testEveryShellOnlyWires() throws {
        for (folder, maxLines) in [("App", 80), ("Widgets", 25)] {
            let files = Self.swiftFiles(under: Self.root.appendingPathComponent(folder))
            XCTAssertEqual(files.count, 1, "\(folder): a shell is one composition file, found \(files.map(\.lastPathComponent))")
            for f in files {
                let n = try String(contentsOf: f, encoding: .utf8).split(separator: "\n").count
                XCTAssertLessThanOrEqual(n, maxLines, "\(folder)/\(f.lastPathComponent) grew past wiring")
            }
        }
    }

    /// Every Swift file in the repository sits in a folder that has a rule (v2.4 review M1b): a new source folder for any
    /// target fails here until it is given a layer rule in a structure PR.
    func testEverySwiftFileHasALayer() throws {
        let known = ["Packages/LCCore/Sources/", "Packages/LCApple/Sources/", "Packages/LCCore/Tests/", "Packages/LCApple/Tests/",
                     "App/", "Widgets/", "StoreTests/", "Tools/LayerRules/"]
        let manifests: Set<String> = ["Packages/LCCore/Package.swift", "Packages/LCApple/Package.swift"]
        let stray = Self.swiftFiles(under: Self.root).map { String($0.path.dropFirst(Self.root.path.count + 1)) }
            .filter { rel in !known.contains { rel.hasPrefix($0) } && !manifests.contains(rel) }
        XCTAssertEqual(stray, [], "Swift files outside every layer folder")
    }

    /// Every .swift file under a folder, skipping build output and generated projects.
    static func swiftFiles(under dir: URL) -> [URL] {
        let skip: Set<String> = [".build", ".git", ".swiftpm", "DerivedData", "build"]
        guard let e = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: nil) else { return [] }
        var out: [URL] = []
        for case let u as URL in e {
            if skip.contains(u.lastPathComponent) || u.pathExtension == "xcodeproj" { e.skipDescendants(); continue }
            if u.pathExtension == "swift" { out.append(u) }
        }
        return out.sorted { $0.path < $1.path }
    }

    /// Planted breaches: the rule must catch each one (proves the test is not passing by reading nothing).
    func testPlantedBreachesAreCaught() {
        XCTAssertEqual(Self.imports(in: "import CoreLocation\n@testable import Device\nimport struct SwiftUI.Color\n  import UIKit"),
                       ["CoreLocation", "Device", "SwiftUI", "UIKit"])
        XCTAssertEqual(Self.imports(in: "let a = 1; import Foundation\n// import UIKit\nlet s = \"import Network\""), ["Foundation"])
        XCTAssertFalse(Self.allowed(for: "Domain")!.contains("Foundation"))
        XCTAssertFalse(Self.allowed(for: "Application")!.contains("Foundation"))
        XCTAssertFalse(Self.allowed(for: "Domain")!.contains("CoreLocation"))
        XCTAssertFalse(Self.allowed(for: "Presentation")!.contains("Device"))
        XCTAssertFalse(Self.allowed(for: "Presentation")!.contains("CoreLocation"))
        XCTAssertFalse(Self.allowed(for: "ThemeNight")!.contains("Application"))
        XCTAssertNil(Self.allowed(for: "Payments"))
    }
}
