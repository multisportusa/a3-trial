import Foundation

/// Planted breaches the judge must catch, each with the exact breach codes it must give, run before every judging:
/// a judge that misses one (or reads nothing) never judges. Neutral layer names only: this file names no app.
/// The judge reads this file too, so the keyword's word is spelled from bytes (`kw`) and never appears as text.
public enum SelfTest {
    typealias C = Breach.Code

    struct Case {
        let name: String
        let files: [Entry]
        let expect: [C]
        var map: String = SelfTest.map
    }

    static let kw = String(decoding: Imports.word, as: UTF8.self)

    static let map = #"{"version":1,"layers":[{"name":"Core","paths":["Pkg/Sources/Core/**"],"imports":["Foundation"]},{"name":"Logic","paths":["Pkg/Sources/Logic/**"],"imports":["Foundation","Core"]},{"name":"Hardware","paths":["Pkg/Sources/Hardware/**"],"imports":["Foundation","Core","Logic","Sensors"]},{"name":"Screens","paths":["Pkg/Sources/Screens/**"],"imports":["Interface","Foundation","Core","Logic"]},{"name":"Skins","paths":["Pkg/Sources/Skin*/**"],"imports":["Interface","Screens"]},{"name":"Shell","paths":["Shell/**"],"imports":["Interface","Core","Logic","Hardware","Screens","Skin*"]},{"name":"CoreTests","paths":["Pkg/Tests/CoreTests/**"],"imports":["XCTest","Foundation","Core"]},{"name":"Manifests","paths":["Pkg/Package.swift"],"imports":["PackageDescription"]}],"limits":[{"paths":["Shell/**"],"maxFiles":1,"maxLines":80}]}"#

    static let overlapMap = #"{"version":1,"layers":[{"name":"Outer","paths":["Pkg/**"],"imports":["Foundation"]},{"name":"Inner","paths":["Pkg/Sources/**"],"imports":["Foundation"]}],"limits":[]}"#

    /// Maps that must be refused.
    static let badMaps: [(String, String)] = [
        ("unknown top key", #"{"version":1,"layers":[{"name":"A","paths":["a/**"],"imports":[]}],"limits":[],"extra":1}"#),
        ("unknown layer key", #"{"version":1,"layers":[{"name":"A","paths":["a/**"],"imports":[],"allowAll":true}],"limits":[]}"#),
        ("layer with no path", #"{"version":1,"layers":[{"name":"A","paths":[],"imports":[]}],"limits":[]}"#),
        ("duplicate layer", #"{"version":1,"layers":[{"name":"A","paths":["a/**"],"imports":[]},{"name":"A","paths":["b/**"],"imports":[]}],"limits":[]}"#),
        ("version 2", #"{"version":2,"layers":[{"name":"A","paths":["a/**"],"imports":[]}],"limits":[]}"#),
        ("module not an identifier", #"{"version":1,"layers":[{"name":"A","paths":["a/**"],"imports":["Foo Bar"]}],"limits":[]}"#),
        ("limit not a number", #"{"version":1,"layers":[{"name":"A","paths":["a/**"],"imports":[]}],"limits":[{"paths":["a/**"],"maxFiles":"1","maxLines":80}]}"#),
        ("no limits key", #"{"version":1,"layers":[{"name":"A","paths":["a/**"],"imports":[]}]}"#),
        ("no layers", #"{"version":1,"layers":[],"limits":[]}"#),
        ("not JSON", "version: 1"),
    ]

    static func f(_ path: String, _ text: String?) -> Entry { Entry(path: path, text: text) }

    static var cases: [Case] {
        let k = kw
        return [
        Case(name: "clean baseline (comments, strings, CRLF, raw strings, #if, attributes, kinds, tests, manifest)", files: [
            f("Pkg/Sources/Core/A.swift", "\(k) Foundation\n// brings in nothing else\n/* a note */\nstruct A { let s = \"text\" }\n"),
            f("Pkg/Sources/Core/CR.swift", "\(k) Foundation\r\nlet crlf = 1\r\n"),
            f("Pkg/Sources/Logic/B.swift", "\(k) Foundation\n\(k) Core\nlet y = \"a \\(\"b\") c\"\nlet r = #\"raw \\(y) \"quoted\" \"#\n#if os(Linux)\n\(k) Foundation\n#endif\nfunc g(imports n: Int) -> Int { n }\n"),
            f("Pkg/Sources/Hardware/Resources/data.json", nil),
            f("Pkg/Sources/Screens/S.swift", "@preconcurrency \(k) Interface\n\(k) struct Core.A\n"),
            f("Pkg/Sources/SkinNight/N.swift", "\(k) Interface\n\(k) Screens\n"),
            f("Shell/App.swift", "\(k) Interface\n\(k) SkinNight\n\(k) Hardware\n"),
            f("Pkg/Package.swift", "// swift-tools-version: 6.0\n\(k) PackageDescription\n"),
            f("Pkg/Tests/CoreTests/T.swift", "\(k) XCTest\n@testable \(k) Core\n"),
            f("README.md", nil),
        ], expect: []),
        Case(name: "E1 plain forbidden module", files: [f("Pkg/Sources/Core/E1.swift", "\(k) Sensors\n")], expect: [.forbiddenImport]),
        Case(name: "E2 @testable of a forbidden layer", files: [f("Pkg/Sources/Screens/E2.swift", "@testable \(k) Hardware\n")], expect: [.forbiddenImport]),
        Case(name: "E3 kind struct X.Y", files: [f("Pkg/Sources/Core/E3.swift", "\(k) struct Interface.Color\n")], expect: [.forbiddenImport]),
        Case(name: "E4 @preconcurrency", files: [f("Pkg/Sources/Logic/E4.swift", "@preconcurrency \(k) Widgets\n")], expect: [.forbiddenImport]),
        Case(name: "E5 after ';'", files: [f("Pkg/Sources/Core/E5.swift", "let a = 1; \(k) Widgets\n")], expect: [.forbiddenImport]),
        Case(name: "E6 inside #if canImport", files: [f("Pkg/Sources/Core/E6.swift", "#if canImport(Widgets)\n  \(k) Widgets\n#endif\n")], expect: [.forbiddenImport]),
        Case(name: "E7 split over two lines", files: [f("Pkg/Sources/Core/E7.swift", "\(k)\nWidgets\n")], expect: [.forbiddenImport]),
        Case(name: "E8 @_exported of a forbidden module", files: [f("Pkg/Sources/Logic/E8.swift", "@_exported \(k) Sensors\n")], expect: [.forbiddenImport, .exportedImport]),
        Case(name: "E8b @_exported of an allowed module", files: [f("Pkg/Sources/Logic/E8b.swift", "@_exported \(k) Core\n")], expect: [.exportedImport]),
        Case(name: "E9 Swift file in an undeclared folder (and .SWIFT spelling)", files: [f("Pkg/Sources/Extra/X.swift", "\(k) Foundation\n"), f("Pkg/Sources/Extra/Y.SWIFT", "\(k) Foundation\n")], expect: [.unknownPlace, .unknownPlace]),
        Case(name: "E10 Swift file in a new package", files: [f("Other/Sources/A/X.swift", "\(k) Foundation\n")], expect: [.unknownPlace]),
        Case(name: "E11 Swift file at the root and in Scripts/", files: [f("X.swift", "\(k) Foundation\n"), f("Scripts/x.swift", "\(k) Foundation\n")], expect: [.unknownPlace, .unknownPlace]),
        Case(name: "E12 symlink", files: [Entry(path: "Pkg/Sources/Screens/Link.swift", kind: .symlink, text: nil)], expect: [.symlink]),
        Case(name: "E13 Objective-C / C sources", files: [f("Pkg/Sources/Hardware/Bridge.m", nil), f("Pkg/Sources/Hardware/Bridge.h", nil), f("Pkg/Sources/Hardware/module.modulemap", nil)], expect: [.nonSwiftSource, .nonSwiftSource, .nonSwiftSource]),
        Case(name: "E14 module name with a Cyrillic letter", files: [f("Pkg/Sources/Core/E14.swift", "\(k) W\u{0456}dgets\n")], expect: [.badModuleName]),
        Case(name: "E14b module name with a zero-width space", files: [f("Pkg/Sources/Core/E14b.swift", "\(k) Fou\u{200B}ndation\n")], expect: [.badModuleName]),
        Case(name: "E14c back-ticked module name", files: [f("Pkg/Sources/Core/E14c.swift", "\(k) `Widgets`\n")], expect: [.badModuleName]),
        Case(name: "E15a shell with two files", files: [f("Shell/App.swift", "\(k) Interface\n"), f("Shell/More.swift", "\(k) Interface\n")], expect: [.limitFiles]),
        Case(name: "E15b shell longer than 80 lines", files: [f("Shell/App.swift", "\(k) Interface\n" + String(repeating: "let a = 1\n", count: 80))], expect: [.limitLines]),
        Case(name: "E15c shell longer than 80 lines, CR line ends", files: [f("Shell/App.swift", "\(k) Interface\r" + String(repeating: "let a = 1\r", count: 80))], expect: [.limitLines]),
        Case(name: "E16 test file using what its layer may not", files: [f("Pkg/Tests/CoreTests/T.swift", "\(k) XCTest\n\(k) Hardware\n")], expect: [.forbiddenImport]),
        Case(name: "E18 keyword/* comment */Module", files: [f("Pkg/Sources/Core/E18.swift", "\(k)/* c */Widgets\n")], expect: [.forbiddenImport]),
        Case(name: "E22 Swift file that is not UTF-8", files: [f("Pkg/Sources/Core/E22.swift", nil)], expect: [.notUTF8]),
        Case(name: "E23 file in two layers", files: [f("Pkg/Sources/X.swift", "\(k) Foundation\n")], expect: [.ambiguousPlace], map: overlapMap),
        // M2 review blockers (v2 judge exited 0 on each; reproduced 8 Dec)
        Case(name: "B1 lone CR ends a // comment", files: [f("Pkg/Sources/Core/B1.swift", "// x\r\(k) Widgets\nlet k = 1\n")], expect: [.forbiddenImport]),
        Case(name: "B2a extended regex literals around an access-level declaration", files: [f("Pkg/Sources/Core/B2a.swift", "func f1() { _ = #/ /* /# }\npublic \(k) Widgets\nfunc f2() { _ = #/ */ /# }\n")], expect: [.forbiddenImport]),
        Case(name: "B2b the same with CRLF", files: [f("Pkg/Sources/Core/B2b.swift", "\(k) Foundation\r\nfunc f1() { _ = #/ /* /# }\r\n\(k) Widgets\r\nfunc f2() { _ = #/ */ /# }\r\n")], expect: [.forbiddenImport]),
        Case(name: "B2c bare regex holding //", files: [f("Pkg/Sources/Core/B2c.swift", "func f() { _ = /a\\//; }; public \(k) Widgets\n")], expect: [.forbiddenImport]),
        Case(name: "B3 postfix ... then a new line", files: [f("Pkg/Sources/Core/B3.swift", "let r = 1...\n\(k) Widgets\n")], expect: [.forbiddenImport]),
        // every #if clause is read, whatever the platform or configuration
        Case(name: "I1 #if os(iOS)", files: [f("Pkg/Sources/Core/I1.swift", "#if os(iOS)\n\(k) Widgets\n#endif\n")], expect: [.forbiddenImport]),
        Case(name: "I2 #if false", files: [f("Pkg/Sources/Core/I2.swift", "#if false\n\(k) Widgets\n#endif\n")], expect: [.forbiddenImport]),
        Case(name: "I3 #if compiler(>=99)", files: [f("Pkg/Sources/Core/I3.swift", "#if compiler(>=99)\n\(k) Widgets\n#endif\n")], expect: [.forbiddenImport]),
        Case(name: "I4 nested #if, #else clause", files: [f("Pkg/Sources/Core/I4.swift", "#if os(macOS)\n#if DEBUG\n\(k) Foundation\n#else\n\(k) Widgets\n#endif\n#endif\n")], expect: [.forbiddenImport]),
        // fail closed, and the word rule (independent of the parser)
        Case(name: "BAD a syntax error", files: [f("Pkg/Sources/Core/BAD.swift", "\(k) Foundation\nlet x = 1 +\n")], expect: [.parseError]),
        Case(name: "W1 the word in a // comment", files: [f("Pkg/Sources/Core/W1.swift", "\(k) Foundation\n// \(k) Widgets\n")], expect: [.importWord]),
        Case(name: "W2 the word in a string", files: [f("Pkg/Sources/Core/W2.swift", "\(k) Foundation\nlet s = \"\(k) Widgets\"\n")], expect: [.importWord]),
        Case(name: "W3 the word as an argument label", files: [f("Pkg/Sources/Core/W3.swift", "func g(\(k) n: Int) -> Int { n }\n")], expect: [.importWord]),
        Case(name: "W4 the word in a block comment", files: [f("Pkg/Sources/Core/W4.swift", "/* \(k) Widgets */\n")], expect: [.importWord]),
        // git and paths (M2 review B4, M2, M3)
        Case(name: "G1 submodule (gitlink)", files: [Entry(path: "Pkg/Sources/Screens/Kit", kind: .gitlink, text: nil)], expect: [.gitlink]),
        Case(name: "G2 git control files anywhere", files: [f(".gitattributes", nil), f("Pkg/Sources/Core/.gitattributes", nil), f(".gitmodules", nil), f(".lfsconfig", nil)], expect: [.gitControlFile, .gitControlFile, .gitControlFile, .gitControlFile]),
        Case(name: "G3 git control files in another letter case", files: [f(".GitAttributes", nil), f("Pkg/.GITMODULES", nil), f("Pkg/Sources/Core/.LfsConfig", nil)], expect: [.gitControlFile, .gitControlFile, .gitControlFile]),
        Case(name: "P1 path outside printable ASCII", files: [f("Pkg/Sources/Core/\u{00C4}.swift", "\(k) Foundation\n")], expect: [.pathNotASCII]),
        Case(name: "P2 second manifest differing only in case", files: [f("Pkg/Package.swift", "\(k) PackageDescription\n"), f("Pkg/package.swift", "\(k) PackageDescription\n")], expect: [.pathCollision, .unknownPlace]),
        Case(name: "P3 folder differing only in case", files: [f("Pkg/Sources/Core/A.swift", "\(k) Foundation\n"), f("pkg/Sources/Core/X.swift", "\(k) Foundation\n")], expect: [.pathCollision, .pathCollision, .pathCollision, .unknownPlace]),
        ]
    }

    /// git ls-tree records: regular, executable, symlink, submodule; bytes from a reader, as in CI.
    static func listingCase() -> String? {
        let k = kw
        let listing = Data(("100644 blob 1111\tPkg/Sources/Core/L.swift\u{0}120000 blob 2222\tPkg/Sources/Core/Link.swift\u{0}"
            + "160000 commit 3333\tPkg/Sources/Screens/Kit\u{0}100755 blob 4444\tPkg/Sources/Logic/M.swift\u{0}").utf8)
        let blobs = ["Pkg/Sources/Core/L.swift": "\(k) Sensors\n", "Pkg/Sources/Logic/M.swift": "\(k) Core\n"]
        do {
            let entries = try Tree.fromListing(Tree.parseListing(listing)) { p in
                guard let t = blobs[p] else { throw Tree.ReadError(description: "no blob \(p)") }
                return Data(t.utf8)
            }
            let got = Judge.judge(entries, try LayerMap.load(Data(map.utf8))).map(\.code).sorted()
            if got != [C.forbiddenImport, .gitlink, .symlink].sorted() { return "L1 listing: expected forbidden, gitlink, symlink; got \(got)" }
        } catch { return "L1 listing: \(error)" }
        if (try? Tree.parseListing(Data("100644 blob 1111 no-tab\u{0}".utf8))) != nil { return "L2 a record without a tab was accepted" }
        if (try? Tree.fromListing([Tree.Record(mode: "040000", path: "dir")], read: { _ in Data() })) != nil { return "L3 an unknown mode was accepted" }
        return nil
    }

    public static var caseCount: Int { cases.count + badMaps.count + 2 }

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
        if let l = listingCase() { failures.append(l) }
        if !Glob.matches("a/**", "a/b/c.swift") || Glob.matches("a/*", "a/b/c.swift") || !Glob.matches("x/Skin*/**", "x/SkinNight/y.swift") {
            failures.append("glob: path patterns do not match as specified")
        }
        return failures
    }
}
