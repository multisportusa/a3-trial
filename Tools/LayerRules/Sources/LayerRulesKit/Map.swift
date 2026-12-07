import Foundation

/// The layer map: which files belong to which layer, and the only modules each layer may import.
/// Read strictly: an unknown key, a missing key or a malformed value is an error (a map that is not understood
/// must never judge anything green).
public struct LayerMap: Sendable {
    public struct Layer: Sendable {
        public let name: String
        public let paths: [String]
        public let imports: [String]

        /// True if `module` is in this layer's list; an entry ending in "*" allows any module starting with the rest.
        public func allows(_ module: String) -> Bool {
            imports.contains { entry in
                entry.hasSuffix("*") ? module.hasPrefix(String(entry.dropLast())) : entry == module
            }
        }
    }

    public struct Limit: Sendable {
        public let paths: [String]
        public let maxFiles: Int
        public let maxLines: Int
    }

    public let layers: [Layer]
    public let limits: [Limit]

    public struct MapError: Error, CustomStringConvertible, Sendable {
        public let description: String
    }

    public static func load(_ data: Data) throws -> LayerMap {
        let any: Any
        do { any = try JSONSerialization.jsonObject(with: data) } catch { throw MapError(description: "not JSON: \(error)") }
        guard let top = any as? [String: Any] else { throw MapError(description: "top level is not an object") }
        try keys(top, ["version", "layers", "limits"], "top level")
        guard int(top["version"]) == 1 else { throw MapError(description: "version must be 1") }
        guard let rawLayers = top["layers"] as? [Any], !rawLayers.isEmpty else { throw MapError(description: "layers must be a non-empty list") }
        guard let rawLimits = top["limits"] as? [Any] else { throw MapError(description: "limits must be a list") }

        var layers: [Layer] = []
        var names = Set<String>()
        for (i, raw) in rawLayers.enumerated() {
            guard let o = raw as? [String: Any] else { throw MapError(description: "layer \(i) is not an object") }
            try keys(o, ["name", "paths", "imports"], "layer \(i)")
            guard let name = o["name"] as? String, isIdentifier(name) else { throw MapError(description: "layer \(i): name must be an ASCII identifier") }
            guard names.insert(name).inserted else { throw MapError(description: "layer \(name) appears twice") }
            let paths = try strings(o["paths"], "layer \(name): paths")
            guard !paths.isEmpty else { throw MapError(description: "layer \(name): needs at least one path") }
            let imports = try strings(o["imports"], "layer \(name): imports")
            for entry in imports {
                let bare = entry.hasSuffix("*") ? String(entry.dropLast()) : entry
                guard isIdentifier(bare) else { throw MapError(description: "layer \(name): import \"\(entry)\" is not an ASCII identifier") }
            }
            layers.append(Layer(name: name, paths: paths, imports: imports))
        }

        var limits: [Limit] = []
        for (i, raw) in rawLimits.enumerated() {
            guard let o = raw as? [String: Any] else { throw MapError(description: "limit \(i) is not an object") }
            try keys(o, ["paths", "maxFiles", "maxLines"], "limit \(i)")
            let paths = try strings(o["paths"], "limit \(i): paths")
            guard !paths.isEmpty, let f = int(o["maxFiles"]), let l = int(o["maxLines"]), f >= 0, l >= 0 else {
                throw MapError(description: "limit \(i): needs paths, maxFiles and maxLines (whole numbers)")
            }
            limits.append(Limit(paths: paths, maxFiles: f, maxLines: l))
        }
        return LayerMap(layers: layers, limits: limits)
    }

    static func keys(_ o: [String: Any], _ expected: Set<String>, _ what: String) throws {
        let have = Set(o.keys)
        if have != expected {
            let extra = have.subtracting(expected).sorted(), missing = expected.subtracting(have).sorted()
            throw MapError(description: "\(what): unknown keys \(extra), missing keys \(missing)")
        }
    }

    static func strings(_ v: Any?, _ what: String) throws -> [String] {
        guard let list = v as? [Any] else { throw MapError(description: "\(what) must be a list of strings") }
        return try list.map { item in
            guard let s = item as? String, !s.isEmpty else { throw MapError(description: "\(what) must be a list of non-empty strings") }
            return s
        }
    }

    /// A whole number. (On macOS a JSON number also answers `is Bool`, so booleans cannot be told apart here and
    /// read as 0/1; the map is JB-owned and its keys are checked strictly, so that costs nothing.)
    static func int(_ v: Any?) -> Int? {
        if let i = v as? Int { return i }
        if let n = v as? NSNumber, n.doubleValue == Double(n.intValue) { return n.intValue }
        return nil
    }

    /// Plain ASCII identifier: [A-Za-z_][A-Za-z0-9_]*
    public static func isIdentifier(_ s: String) -> Bool {
        guard let first = s.unicodeScalars.first else { return false }
        func letter(_ c: Unicode.Scalar) -> Bool { (c >= "A" && c <= "Z") || (c >= "a" && c <= "z") || c == "_" }
        func digit(_ c: Unicode.Scalar) -> Bool { c >= "0" && c <= "9" }
        return letter(first) && s.unicodeScalars.allSatisfy { letter($0) || digit($0) }
    }
}
