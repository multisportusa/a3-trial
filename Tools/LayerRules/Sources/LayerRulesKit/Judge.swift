/// The judge: every file of the repository against the map. Closed world: anything not recognised is a breach.
/// Each check sits on one line marked `// CHECK:<name>`; the mutant run deletes each in turn and the self-test must fail.

/// One file of the repository, as data. `text` is set for regular Swift files only (nil if not valid UTF-8).
public struct Entry: Sendable {
    public enum Kind: Sendable { case file, symlink, gitlink }
    public let path: String
    public let kind: Kind
    public let text: String?

    public init(path: String, kind: Kind = .file, text: String?) {
        self.path = path
        self.kind = kind
        self.text = text
    }
}

public struct Breach: Equatable, Sendable, CustomStringConvertible {
    public enum Code: String, Sendable, Comparable {
        case unknownPlace = "UNKNOWN_PLACE", ambiguousPlace = "AMBIGUOUS_PLACE", forbiddenImport = "FORBIDDEN_IMPORT"
        case badModuleName = "BAD_MODULE_NAME", exportedImport = "EXPORTED_IMPORT", parseError = "PARSE_ERROR"
        case importWord = "IMPORT_WORD", nonSwiftSource = "NON_SWIFT_SOURCE", symlink = "SYMLINK", gitlink = "GITLINK"
        case gitControlFile = "GIT_CONTROL_FILE", pathNotASCII = "PATH_NOT_ASCII", pathCollision = "PATH_COLLISION"
        case limitFiles = "LIMIT_FILES", limitLines = "LIMIT_LINES", notUTF8 = "NOT_UTF8"

        public static func < (a: Code, b: Code) -> Bool { a.rawValue < b.rawValue }
    }

    public let code: Code
    public let path: String
    public let detail: String

    public var description: String { "\(code.rawValue) \(path): \(detail)" }
}

public enum Judge {
    /// Source languages other than Swift: a route round Swift's module rules. None is allowed anywhere.
    public static let nonSwiftExtensions: Set<String> = ["m", "mm", "c", "cc", "cpp", "cxx", "c++", "cp", "h", "hh", "hpp", "hxx", "s", "asm", "modulemap", "metal", "y", "l"]

    /// Git files that change what a checkout holds (filters, LFS, end-of-line, submodules). None is allowed anywhere,
    /// in any letter case: git on a case-insensitive disk (a Mac) obeys `.GitAttributes` as `.gitattributes`.
    public static let gitControlFiles: Set<String> = [".gitattributes", ".gitmodules", ".lfsconfig"]

    public static func judge(_ entries: [Entry], _ map: LayerMap) -> [Breach] {
        var out: [Breach] = []
        var limitCounts = Array(repeating: 0, count: map.limits.count)
        for e in entries {
            let ascii = isPrintableASCII(e.path)
            if !ascii { out.append(Breach(code: .pathNotASCII, path: e.path, detail: "path holds a byte outside printable ASCII")) } // CHECK:path-ascii
            if !ascii { continue }
            let name = e.path.split(separator: "/").last.map(String.init) ?? e.path
            if gitControlFiles.contains(name.lowercased()) { out.append(Breach(code: .gitControlFile, path: e.path, detail: "\(name) is not allowed (it changes what a checkout holds)")) } // CHECK:git-control
            if e.kind == .symlink { out.append(Breach(code: .symlink, path: e.path, detail: "symlinks are not allowed (a file could sit in two layers)")) } // CHECK:symlink
            if e.kind == .gitlink { out.append(Breach(code: .gitlink, path: e.path, detail: "submodules are not allowed (their files are never judged)")) } // CHECK:gitlink
            if e.kind != .file { continue }
            let ext = extensionOf(e.path)
            if nonSwiftExtensions.contains(ext) { out.append(Breach(code: .nonSwiftSource, path: e.path, detail: "non-Swift source (.\(ext)) is not allowed")) } // CHECK:non-swift
            guard ext == "swift" else { continue }

            for (k, limit) in map.limits.enumerated() where limit.paths.contains(where: { Glob.matches($0, e.path) }) {
                limitCounts[k] += 1
                if let t = e.text, nonEmptyLines(t) > limit.maxLines { out.append(Breach(code: .limitLines, path: e.path, detail: "more than \(limit.maxLines) lines")) } // CHECK:limit-lines
            }

            let homes = map.layers.filter { layer in layer.paths.contains { Glob.matches($0, e.path) } }
            if homes.isEmpty { out.append(Breach(code: .unknownPlace, path: e.path, detail: "belongs to no layer in the map")) } // CHECK:unknown-place
            if homes.count > 1 { out.append(Breach(code: .ambiguousPlace, path: e.path, detail: "belongs to more than one layer: \(homes.map(\.name).joined(separator: ", "))")) } // CHECK:ambiguous-place
            guard homes.count == 1, let layer = homes.first else { continue }

            if e.text == nil { out.append(Breach(code: .notUTF8, path: e.path, detail: "not valid UTF-8 text")) } // CHECK:not-utf8
            guard let text = e.text else { continue }

            let r = Imports.read(text)
            if let l = r.parseError { out.append(Breach(code: .parseError, path: e.path, detail: "line \(l): the Swift parser reports a syntax error, so the file cannot be judged")) } // CHECK:parse-error
            for l in r.strayWords { out.append(Breach(code: .importWord, path: e.path, detail: "line \(l): the keyword's word appears outside a module declaration (comment, string, label?)")) } // CHECK:word-rule
            for f in r.found where !LayerMap.isIdentifier(f.module) { out.append(Breach(code: .badModuleName, path: e.path, detail: "line \(f.line): module name is not a plain ASCII identifier")) } // CHECK:bad-name
            for f in r.found where f.exported { out.append(Breach(code: .exportedImport, path: e.path, detail: "line \(f.line): @_exported hands \(f.module) to layers that never name it")) } // CHECK:exported
            for f in r.found where LayerMap.isIdentifier(f.module) && !layer.allows(f.module) { out.append(Breach(code: .forbiddenImport, path: e.path, detail: "line \(f.line): \(layer.name) may not use \(f.module)")) } // CHECK:forbidden-module
        }
        for (k, limit) in map.limits.enumerated() where limitCounts[k] > limit.maxFiles { out.append(Breach(code: .limitFiles, path: limit.paths.joined(separator: ","), detail: "\(limitCounts[k]) Swift files, at most \(limit.maxFiles) allowed")) } // CHECK:limit-files
        for (p, q) in collisions(entries.map(\.path)) { out.append(Breach(code: .pathCollision, path: p, detail: "equal to \(q) ignoring case (one overwrites the other on a Mac disk)")) } // CHECK:collision
        return out
    }

    /// Every path or folder prefix that equals an earlier one ignoring ASCII case, with the earlier one.
    static func collisions(_ paths: [String]) -> [(String, String)] {
        var all = Set<String>()
        for p in paths {
            let parts = p.split(separator: "/", omittingEmptySubsequences: false)
            for k in 1...max(parts.count, 1) { all.insert(parts.prefix(k).joined(separator: "/")) }
        }
        var first: [String: String] = [:]
        var out: [(String, String)] = []
        for p in all.sorted() {
            let key = p.lowercased()
            if let q = first[key] { out.append((p, q)) } else { first[key] = p }
        }
        return out
    }

    static func isPrintableASCII(_ s: String) -> Bool { s.utf8.allSatisfy { $0 >= 0x20 && $0 <= 0x7E } }

    /// Lines with any character, split at every Swift line end (LF, CR, CRLF).
    static func nonEmptyLines(_ text: String) -> Int {
        text.unicodeScalars.split(whereSeparator: { $0 == "\n" || $0 == "\r" }).count
    }

    /// Lower-cased extension of the last path component ("" if none).
    static func extensionOf(_ path: String) -> String {
        let name = path.split(separator: "/").last.map(String.init) ?? path
        guard let dot = name.lastIndex(of: "."), dot != name.startIndex else { return "" }
        return String(name[name.index(after: dot)...]).lowercased()
    }
}
