import Foundation

/// Planted breaches the judge must catch, each with the exact breach codes it must give, run before every judging:
/// a judge that misses one (or reads nothing) never judges. Neutral layer names only: this file names no app.
/// The source texts are written on one line each (with \n) so that this file itself holds no line where an
/// import statement could start.
public enum SelfTest {
    typealias C = Breach.Code

    struct Case {
        let name: String
        let files: [Entry]
        let expect: [C]
        var map: String = SelfTest.map
    }

    static let map = #"{"version":1,"layers":[{"name":"Core","paths":["Pkg/Sources/Core/**"],"imports":["Foundation"]},{"name":"Logic","paths":["Pkg/Sources/Logic/**"],"imports":["Foundation","Core"]},{"name":"Hardware","paths":["Pkg/Sources/Hardware/**"],"imports":["Foundation","Core","Logic","Sensors"]},{"name":"Screens","paths":["Pkg/Sources/Screens/**"],"imports":["Interface","Foundation","Core","Logic"]},{"name":"Skins","paths":["Pkg/Sources/Skin*/**"],"imports":["Interface","Screens"]},{"name":"Shell","paths":["Shell/**"],"imports":["Interface","Core","Logic","Hardware","Screens","Skin*"]},{"name":"CoreTests","paths":["Pkg/Tests/CoreTests/**"],"imports":["XCTest","Foundation","Core"]},{"name":"Manifests","paths":["Pkg/Package.swift"],"imports":["PackageDescription"]}],"limits":[{"paths":["Shell/**"],"maxFiles":1,"maxLines":80}]}"#

    static let overlapMap = #"{"version":1,"layers":[{"name":"Outer","paths":["Pkg/**"],"imports":["Foundation"]},{"name":"Inner","paths":["Pkg/Sources/**"],"imports":["Foundation"]}],"limits":[]}"#

    /// Maps that must be refused.
    static let badMaps: [(String, String)] = [
        ("unknown top key", #"{"version":1,"layers":[{"name":"A","paths":["a/**"],"imports":[]}],"limits":[],"extra":1}"#),
        ("unknown layer key", #"{"version":1,"layers":[{"name":"A","paths":["a/**"],"imports":[],"allowAll":true}],"limits":[]}"#),
        ("layer with no path", #"{"version":1,"layers":[{"name":"A","paths":[],"imports":[]}],"limits":[]}"#),
        ("duplicate layer", #"{"version":1,"layers":[{"name":"A","paths":["a/**"],"imports":[]},{"name":"A","paths":["b/**"],"imports":[]}],"limits":[]}"#),
        ("version 2", #"{"version":2,"layers":[{"name":"A","paths":["a/**"],"imports":[]}],"limits":[]}"#),
        ("import not an identifier", #"{"version":1,"layers":[{"name":"A","paths":["a/**"],"imports":["Foo Bar"]}],"limits":[]}"#),
        ("limit not a number", #"{"version":1,"layers":[{"name":"A","paths":["a/**"],"imports":[]}],"limits":[{"paths":["a/**"],"maxFiles":"1","maxLines":80}]}"#),
        ("no limits key", #"{"version":1,"layers":[{"name":"A","paths":["a/**"],"imports":[]}]}"#),
        ("no layers", #"{"version":1,"layers":[],"limits":[]}"#),
        ("not JSON", "version: 1"),
    ]

    static func f(_ path: String, _ text: String?) -> Entry { Entry(path: path, text: text) }

    static let cases: [Case] = [
        Case(name: "clean baseline (comments, strings, labels, backticks, interpolation)", files: [
            f("Pkg/Sources/Core/A.swift", "import Foundation\n// the compiler refuses any import that is not declared\n/* import Sensors */\nstruct A { let s = \"import Sensors\" }\n"),
            f("Pkg/Sources/Logic/B.swift", "import Foundation\nimport Core\nfunc g(import n: Int) -> Int { n }\nlet x = g(import: 1)\nlet z = g(\n  import: 3)\nlet `import` = 2\nlet y = \"a \\(\"b\") c\"\nlet r = #\"raw \\(x) \"quoted\" \"#\n"),
            f("Pkg/Sources/Hardware/Resources/data.json", nil),
            f("Pkg/Sources/Screens/S.swift", "@preconcurrency import Interface\nimport struct Core.A\n"),
            f("Pkg/Sources/SkinNight/N.swift", "import Interface\nimport Screens\n"),
            f("Shell/App.swift", "import Interface\nimport SkinNight\nimport Hardware\n"),
            f("Pkg/Package.swift", "// swift-tools-version: 6.0\nimport PackageDescription\n"),
            f("Pkg/Tests/CoreTests/T.swift", "import XCTest\n@testable import Core\n"),
            f("README.md", nil),
        ], expect: []),
        Case(name: "E1 plain forbidden import", files: [f("Pkg/Sources/Core/E1.swift", "import Sensors\n")], expect: [.forbiddenImport]),
        Case(name: "E2 @testable import of a forbidden layer", files: [f("Pkg/Sources/Screens/E2.swift", "@testable import Hardware\n")], expect: [.forbiddenImport]),
        Case(name: "E3 import struct X.Y", files: [f("Pkg/Sources/Core/E3.swift", "import struct Interface.Color\n")], expect: [.forbiddenImport]),
        Case(name: "E4 @preconcurrency import", files: [f("Pkg/Sources/Logic/E4.swift", "@preconcurrency import Widgets\n")], expect: [.forbiddenImport]),
        Case(name: "E5 import after ';'", files: [f("Pkg/Sources/Core/E5.swift", "let a = 1;" + " import Widgets\n")], expect: [.forbiddenImport]),
        Case(name: "E5b import after a declaration and ';'", files: [f("Pkg/Sources/Core/E5b.swift", "struct S {};" + " import Widgets\n")], expect: [.forbiddenImport]),
        Case(name: "E6 import inside #if", files: [f("Pkg/Sources/Core/E6.swift", "#if canImport(Widgets)\n  import Widgets\n#endif\n")], expect: [.forbiddenImport]),
        Case(name: "E7 import split over two lines", files: [f("Pkg/Sources/Core/E7.swift", "import\nWidgets\n")], expect: [.forbiddenImport]),
        Case(name: "E8 @_exported import", files: [f("Pkg/Sources/Logic/E8.swift", "@_exported import Sensors\n")], expect: [.forbiddenImport]),
        Case(name: "E9 Swift file in an undeclared folder (and .SWIFT spelling)", files: [f("Pkg/Sources/Extra/X.swift", "import Foundation\n"), f("Pkg/Sources/Extra/Y.SWIFT", "import Foundation\n")], expect: [.unknownPlace, .unknownPlace]),
        Case(name: "E10 Swift file in a new package", files: [f("Other/Sources/A/X.swift", "import Foundation\n")], expect: [.unknownPlace]),
        Case(name: "E11 Swift file at the root and in Scripts/", files: [f("X.swift", "import Foundation\n"), f("Scripts/x.swift", "import Foundation\n")], expect: [.unknownPlace, .unknownPlace]),
        Case(name: "E12 symlink", files: [Entry(path: "Pkg/Sources/Screens/Link.swift", isSymlink: true, text: nil)], expect: [.symlink]),
        Case(name: "E13 Objective-C / C sources", files: [f("Pkg/Sources/Hardware/Bridge.m", nil), f("Pkg/Sources/Hardware/Bridge.h", nil), f("Pkg/Sources/Hardware/module.modulemap", nil)], expect: [.nonSwiftSource, .nonSwiftSource, .nonSwiftSource]),
        Case(name: "E14 module name with a Cyrillic letter", files: [f("Pkg/Sources/Core/E14.swift", "import W\u{0456}dgets\n")], expect: [.badModuleName]),
        Case(name: "E14b module name with a zero-width space", files: [f("Pkg/Sources/Core/E14b.swift", "import Fou\u{200B}ndation\n")], expect: [.forbiddenImport]),
        Case(name: "E15a shell with two files", files: [f("Shell/App.swift", "import Interface\n"), f("Shell/More.swift", "import Interface\n")], expect: [.limitFiles]),
        Case(name: "E15b shell longer than 80 lines", files: [f("Shell/App.swift", "import Interface\n" + String(repeating: "let a = 1\n", count: 80))], expect: [.limitLines]),
        Case(name: "E16 test file importing what its layer may not", files: [f("Pkg/Tests/CoreTests/T.swift", "import XCTest\nimport Hardware\n")], expect: [.forbiddenImport]),
        Case(name: "E18 import/* comment */Module", files: [f("Pkg/Sources/Core/E18.swift", "import/* c */Widgets\n")], expect: [.forbiddenImport]),
        Case(name: "E19 regex literal holding a quote", files: [f("Pkg/Sources/Core/E19.swift", "let r = /\"/\nimport Widgets\nlet s = \"x\"\n")], expect: [.forbiddenImport, .unreadableImport]),
        Case(name: "E20 extended regex holding /*", files: [f("Pkg/Sources/Core/E20.swift", "let r = #/x/*/#\nimport Widgets\nlet q = 1 /* */\n")], expect: [.unreadableImport, .unreadableImport]),
        Case(name: "E21 text after an opening triple quote", files: [f("Pkg/Sources/Core/E21.swift", "let s = \"\"\"x\nimport Widgets\n\"\"\"\n")], expect: [.unreadableImport, .unreadableImport]),
        Case(name: "E22 Swift file that is not UTF-8", files: [f("Pkg/Sources/Core/E22.swift", nil)], expect: [.notUTF8]),
        Case(name: "E23 file in two layers", files: [f("Pkg/Sources/X.swift", "import Foundation\n")], expect: [.ambiguousPlace], map: overlapMap),
    ]

    public static var caseCount: Int { cases.count + badMaps.count + 1 }

    /// Every failure, worded; empty when the judge catches everything it must and nothing it must not.
    public static func run() -> [String] {
        var failures: [String] = []
        for c in cases {
            let map: LayerMap
            do { map = try LayerMap.load(Data(c.map.utf8)) } catch { failures.append("\(c.name): its map was refused: \(error)"); continue }
            let got = Judge.judge(c.files, map)
            if got.map(\.code).sorted() != c.expect.sorted() {
                failures.append("\(c.name): expected \(c.expect.map(\.rawValue).sorted()), got \(got.map(\.description))")
            }
        }
        for (name, json) in badMaps {
            if (try? LayerMap.load(Data(json.utf8))) != nil { failures.append("E17 map \(name): accepted, must be refused") }
        }
        // the judge must read files at all: an empty repository gives no breach, so the CLI also refuses "no Swift files"
        if !Glob.matches("a/**", "a/b/c.swift") || Glob.matches("a/*", "a/b/c.swift") || !Glob.matches("x/Skin*/**", "x/SkinNight/y.swift") {
            failures.append("glob: path patterns do not match as specified")
        }
        return failures
    }
}
