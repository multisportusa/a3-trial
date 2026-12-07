/// The judge: every file of the repository against the map. Closed world: anything not recognised is a breach.
/// Each check sits on one line marked `// CHECK:<name>`; the mutant run deletes each in turn and the self-test must fail.

/// One file of the repository, as data. `text` is set for Swift files only (nil if not valid UTF-8).
public struct Entry: Sendable {
    public let path: String
    public let isSymlink: Bool
    public let text: String?

    public init(path: String, isSymlink: Bool = false, text: String?) {
        self.path = path
        self.isSymlink = isSymlink
        self.text = text
    }
}

public struct Breach: Equatable, Sendable, CustomStringConvertible {
    public enum Code: String, Sendable, Comparable {
        case unknownPlace = "UNKNOWN_PLACE", ambiguousPlace = "AMBIGUOUS_PLACE", forbiddenImport = "FORBIDDEN_IMPORT"
        case badModuleName = "BAD_MODULE_NAME", unreadableImport = "UNREADABLE_IMPORT", nonSwiftSource = "NON_SWIFT_SOURCE"
        case symlink = "SYMLINK", limitFiles = "LIMIT_FILES", limitLines = "LIMIT_LINES", notUTF8 = "NOT_UTF8"

        public static func < (a: Code, b: Code) -> Bool { a.rawValue < b.rawValue }
    }

    public let code: Code
    public let path: String
    public let detail: String

    public var description: String { "\(code.rawValue) \(path): \(detail)" }
}

public enum Judge {
    /// Source languages other than Swift: a route round Swift's imports. None is allowed anywhere in the repository.
    public static let nonSwiftExtensions: Set<String> = ["m", "mm", "c", "cc", "cpp", "cxx", "h", "hh", "hpp", "hxx", "s", "asm", "modulemap", "metal"]

    public static func judge(_ entries: [Entry], _ map: LayerMap) -> [Breach] {
        var out: [Breach] = []
        var limitCounts = Array(repeating: 0, count: map.limits.count)
        for e in entries {
            if e.isSymlink { out.append(Breach(code: .symlink, path: e.path, detail: "symlinks are not allowed (a file could sit in two layers)")) } // CHECK:symlink
            if e.isSymlink { continue }
            let ext = extensionOf(e.path)
            if nonSwiftExtensions.contains(ext) { out.append(Breach(code: .nonSwiftSource, path: e.path, detail: "non-Swift source (.\(ext)) is not allowed")) } // CHECK:non-swift
            guard ext == "swift" else { continue }

            for (k, limit) in map.limits.enumerated() where limit.paths.contains(where: { Glob.matches($0, e.path) }) {
                limitCounts[k] += 1
                if let t = e.text, t.split(separator: "\n").count > limit.maxLines { out.append(Breach(code: .limitLines, path: e.path, detail: "more than \(limit.maxLines) lines")) } // CHECK:limit-lines
            }

            let homes = map.layers.filter { layer in layer.paths.contains { Glob.matches($0, e.path) } }
            if homes.isEmpty { out.append(Breach(code: .unknownPlace, path: e.path, detail: "belongs to no layer in the map")) } // CHECK:unknown-place
            if homes.count > 1 { out.append(Breach(code: .ambiguousPlace, path: e.path, detail: "belongs to more than one layer: \(homes.map(\.name).joined(separator: ", "))")) } // CHECK:ambiguous-place
            guard homes.count == 1, let layer = homes.first else { continue }

            if e.text == nil { out.append(Breach(code: .notUTF8, path: e.path, detail: "not valid UTF-8 text")) } // CHECK:not-utf8
            guard let text = e.text else { continue }

            let r = ImportScan.scan(text)
            for p in r.problems { out.append(Breach(code: .unreadableImport, path: e.path, detail: "line \(p.line): \(p.why)")) } // CHECK:unreadable
            for b in r.badNames { out.append(Breach(code: .badModuleName, path: e.path, detail: "line \(b.line): module name is not plain ASCII")) } // CHECK:bad-name
            for f in r.imports where !layer.allows(f.module) { out.append(Breach(code: .forbiddenImport, path: e.path, detail: "line \(f.line): \(layer.name) may not import \(f.module)")) } // CHECK:forbidden-import
        }
        for (k, limit) in map.limits.enumerated() where limitCounts[k] > limit.maxFiles { out.append(Breach(code: .limitFiles, path: limit.paths.joined(separator: ","), detail: "\(limitCounts[k]) Swift files, at most \(limit.maxFiles) allowed")) } // CHECK:limit-files
        return out
    }

    /// Lower-cased extension of the last path component ("" if none).
    static func extensionOf(_ path: String) -> String {
        let name = path.split(separator: "/").last.map(String.init) ?? path
        guard let dot = name.lastIndex(of: "."), dot != name.startIndex else { return "" }
        return String(name[name.index(after: dot)...]).lowercased()
    }
}
