/// Path patterns: segments split by "/"; "**" matches zero or more whole segments; "*" inside a segment matches any
/// run of characters within that segment. Paths are relative to the repository root, "/"-separated.
public enum Glob {
    public static func matches(_ pattern: String, _ path: String) -> Bool {
        let p = pattern.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        let s = path.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        return match(p[...], s[...])
    }

    static func match(_ p: ArraySlice<String>, _ s: ArraySlice<String>) -> Bool {
        guard let first = p.first else { return s.isEmpty }
        if first == "**" {
            var rest = s
            while true {
                if match(p.dropFirst(), rest) { return true }
                if rest.isEmpty { return false }
                rest = rest.dropFirst()
            }
        }
        guard let seg = s.first, segment(first, seg) else { return false }
        return match(p.dropFirst(), s.dropFirst())
    }

    static func segment(_ pattern: String, _ text: String) -> Bool {
        let pc = Array(pattern.unicodeScalars), tc = Array(text.unicodeScalars)
        func m(_ i: Int, _ j: Int) -> Bool {
            if i == pc.count { return j == tc.count }
            if pc[i] == "*" {
                var k = j
                while true {
                    if m(i + 1, k) { return true }
                    if k == tc.count { return false }
                    k += 1
                }
            }
            return j < tc.count && pc[i] == tc[j] && m(i + 1, j + 1)
        }
        return m(0, 0)
    }
}
