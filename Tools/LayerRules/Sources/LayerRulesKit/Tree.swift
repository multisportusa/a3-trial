import Foundation

/// Reads a repository as data.
/// CI: git's own listing (`git ls-tree -r -z --full-tree HEAD`) gives every path with its mode, so submodules and
/// symlinks are judged from git's record, not from what a checkout made of them; a regular file's bytes come from the
/// fresh checkout and must be a regular file there.
/// Local: the NUL-separated paths `git ls-files -z -co --exclude-standard` prints, read from disk.
public enum Tree {
    public struct ReadError: Error, CustomStringConvertible, Sendable {
        public let description: String
    }

    /// One record of `git ls-tree -r -z`: mode and path.
    public struct Record: Equatable, Sendable {
        public let mode: String
        public let path: String
    }

    /// Parses `<mode> SP <type> SP <object> TAB <path>` records separated by NUL. Anything else is refused.
    public static func parseListing(_ data: Data) throws -> [Record] {
        var out: [Record] = []
        for raw in data.split(separator: 0) {
            let bytes = Array(raw)
            guard let tab = bytes.firstIndex(of: 0x09) else { throw ReadError(description: "listing record without a tab") }
            let head = String(decoding: bytes[..<tab], as: UTF8.self).split(separator: " ")
            let path = String(decoding: bytes[(tab + 1)...], as: UTF8.self)
            guard head.count == 3, !path.isEmpty else { throw ReadError(description: "listing record not understood: \(head)") }
            out.append(Record(mode: String(head[0]), path: path))
        }
        return out
    }

    /// Entries from git's listing. `read` gives a regular file's bytes (from the checkout in CI).
    public static func fromListing(_ records: [Record], read: (String) throws -> Data) throws -> [Entry] {
        var out: [Entry] = []
        for r in records {
            switch r.mode {
            case "160000": out.append(Entry(path: r.path, kind: .gitlink, text: nil))
            case "120000": out.append(Entry(path: r.path, kind: .symlink, text: nil))
            case "100644", "100755":
                var text: String? = nil
                if Judge.isPrintableASCII(r.path), Judge.extensionOf(r.path) == "swift" {
                    text = String(data: try read(r.path), encoding: .utf8)
                }
                out.append(Entry(path: r.path, kind: .file, text: text))
            default: throw ReadError(description: "unknown mode \(r.mode) for \(r.path)")
            }
        }
        return out.sorted { $0.path < $1.path }
    }

    /// The bytes of `root/path`, refusing anything on disk that is not a regular file (the checkout must match git).
    public static func checkoutReader(root: String) -> (String) throws -> Data {
        { path in
            let full = root + "/" + path
            let attrs = try FileManager.default.attributesOfItem(atPath: full)   // does not follow a final symlink
            guard attrs[.type] as? FileAttributeType == .typeRegular else {
                throw ReadError(description: "\(path): git lists a regular file, the checkout holds something else")
            }
            return try Data(contentsOf: URL(fileURLWithPath: full))
        }
    }

    /// Reads only the listed files (paths relative to `root`). A listed folder holding `.git` is a submodule; another
    /// listed folder is read whole; a listed file that no longer exists is skipped (deleted locally). Absolute paths
    /// and ".." are refused: the judge never reads outside the root.
    public static func listed(root: String, paths: [String]) throws -> [Entry] {
        let fm = FileManager.default
        var out: [Entry] = []
        for p in paths where !p.isEmpty {
            let parts = p.split(separator: "/", omittingEmptySubsequences: false)
            if p.hasPrefix("/") || parts.contains("..") { throw ReadError(description: "path outside the root: \(p)") }
            guard let attrs = try? fm.attributesOfItem(atPath: root + "/" + p) else { continue }
            let type = attrs[.type] as? FileAttributeType
            if type == .typeSymbolicLink { out.append(Entry(path: p, kind: .symlink, text: nil)); continue }
            if type == .typeDirectory {
                if fm.fileExists(atPath: root + "/" + p + "/.git") { out.append(Entry(path: p, kind: .gitlink, text: nil)); continue }
                out += try walk(root: root + "/" + p).map { Entry(path: p + "/" + $0.path, kind: $0.kind, text: $0.text) }
                continue
            }
            out.append(Entry(path: p, kind: .file, text: try swiftText(root + "/" + p, p)))
        }
        return out.sorted { $0.path < $1.path }
    }

    /// Every file below a folder, without following links.
    static func walk(root: String) throws -> [Entry] {
        let fm = FileManager.default
        var out: [Entry] = []
        func visit(_ rel: String) throws {
            let dir = rel.isEmpty ? root : root + "/" + rel
            for name in try fm.contentsOfDirectory(atPath: dir).sorted() {
                let r = rel.isEmpty ? name : rel + "/" + name
                let attrs = try fm.attributesOfItem(atPath: root + "/" + r)
                let type = attrs[.type] as? FileAttributeType
                if type == .typeSymbolicLink { out.append(Entry(path: r, kind: .symlink, text: nil)); continue }
                if type == .typeDirectory { try visit(r); continue }
                out.append(Entry(path: r, kind: .file, text: try swiftText(root + "/" + r, r)))
            }
        }
        try visit("")
        return out
    }

    static func swiftText(_ full: String, _ rel: String) throws -> String? {
        guard Judge.extensionOf(rel) == "swift" else { return nil }
        return String(data: try Data(contentsOf: URL(fileURLWithPath: full)), encoding: .utf8)
    }
}
