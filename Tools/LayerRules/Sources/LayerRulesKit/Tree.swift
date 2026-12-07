import Foundation

/// Reads a repository folder as data: every file below it (the root's `.git` folder excepted), without following links.
public enum Tree {
    public static func walk(root: String) throws -> [Entry] {
        let fm = FileManager.default
        var out: [Entry] = []
        func visit(_ rel: String) throws {
            let dir = rel.isEmpty ? root : root + "/" + rel
            for name in try fm.contentsOfDirectory(atPath: dir).sorted() {
                if rel.isEmpty && name == ".git" { continue }
                let r = rel.isEmpty ? name : rel + "/" + name
                let attrs = try fm.attributesOfItem(atPath: root + "/" + r)   // does not follow a final symlink
                let type = attrs[.type] as? FileAttributeType
                if type == .typeSymbolicLink { out.append(Entry(path: r, isSymlink: true, text: nil)); continue }
                if type == .typeDirectory { try visit(r); continue }
                var text: String? = nil
                if Judge.extensionOf(r) == "swift" {
                    text = String(data: try Data(contentsOf: URL(fileURLWithPath: root + "/" + r)), encoding: .utf8)
                }
                out.append(Entry(path: r, isSymlink: false, text: text))
            }
        }
        try visit("")
        return out.sorted { $0.path < $1.path }
    }

    /// Reads only the listed files (paths relative to `root`), e.g. what git would carry in a pull request:
    /// `git ls-files -z -co --exclude-standard`. A listed folder is read whole; a listed file that no longer exists is
    /// skipped (deleted locally). Absolute paths and ".." are refused: the judge never reads outside the root.
    public static func listed(root: String, paths: [String]) throws -> [Entry] {
        let fm = FileManager.default
        var out: [Entry] = []
        for p in paths where !p.isEmpty {
            let parts = p.split(separator: "/", omittingEmptySubsequences: false)
            if p.hasPrefix("/") || parts.contains("..") { throw ListError(description: "path outside the root: \(p)") }
            guard let attrs = try? fm.attributesOfItem(atPath: root + "/" + p) else { continue }
            let type = attrs[.type] as? FileAttributeType
            if type == .typeSymbolicLink { out.append(Entry(path: p, isSymlink: true, text: nil)); continue }
            if type == .typeDirectory {
                out += try walk(root: root + "/" + p).map { Entry(path: p + "/" + $0.path, isSymlink: $0.isSymlink, text: $0.text) }
                continue
            }
            var text: String? = nil
            if Judge.extensionOf(p) == "swift" {
                text = String(data: try Data(contentsOf: URL(fileURLWithPath: root + "/" + p)), encoding: .utf8)
            }
            out.append(Entry(path: p, isSymlink: false, text: text))
        }
        return out.sorted { $0.path < $1.path }
    }

    public struct ListError: Error, CustomStringConvertible, Sendable {
        public let description: String
    }
}
