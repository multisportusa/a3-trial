/// Finds every module a Swift source file imports, erring towards finding too much.
///
/// Two independent readers, cross-checked:
/// 1. A lexer that skips comments (nested) and string literals (raw `#"..."#`, multi-line, interpolation scanned as code)
///    and collects every `import` keyword token wherever it sits (after `;`, inside `#if`, after attributes, split across
///    lines, with a kind such as `import struct X.Y`). A one-line string that reaches the end of its line, or text after
///    an opening `"""`, is reported: both mean the lexer may be misreading the file (e.g. a regex literal holding a quote).
/// 2. A line detector that finds every place an import statement can start (line start, after `;`, after `*/`).
/// Any such place where the lexer saw no `import` keyword is reported: something there was hidden from the lexer.
/// Reports make the judge red. A false red is visible and fixable; a missed import is the failure this design prevents.
import Foundation

public enum ImportScan {
    public struct Found: Equatable, Sendable {
        public let module: String
        public let line: Int
    }

    public struct Problem: Equatable, Sendable {
        public let line: Int
        public let why: String
    }

    public struct Result: Sendable {
        public var imports: [Found] = []
        public var badNames: [Found] = []
        public var problems: [Problem] = []
    }

    static let kinds: Set<String> = ["typealias", "struct", "class", "enum", "protocol", "let", "var", "func"]

    public static func scan(_ text: String) -> Result {
        let lexer = Lexer(text)
        lexer.run()
        var result = Result()
        result.problems = lexer.problems
        let t = lexer.tokens
        var keywordLines = Set<Int>()
        for (k, tok) in t.enumerated() where tok.kind == .ident && !tok.backticked && tok.text == "import" {
            keywordLines.insert(tok.line)
            if k > 0, t[k - 1].kind == .punct, [".", "(", ","].contains(t[k - 1].text) { continue } // member x.import, or a label in ( , )
            var j = k + 1
            if j < t.count, t[j].kind == .punct, t[j].text == ":" { continue }                    // argument label
            if j + 1 < t.count, t[j].kind == .ident, !t[j].backticked, kinds.contains(t[j].text), t[j + 1].kind == .ident { j += 1 }
            guard j < t.count, t[j].kind == .ident else {
                result.problems.append(Problem(line: tok.line, why: "import not followed by a module name"))
                continue
            }
            let found = Found(module: t[j].text, line: tok.line)
            if LayerMap.isIdentifier(found.module) { result.imports.append(found) } else { result.badNames.append(found) }
        }
        for line in importSites(text) where !keywordLines.contains(line) {
            result.problems.append(Problem(line: line, why: "an import statement can start here but the lexer read none (hidden in a comment or string?)")) // CHECK:raw-sites
        }
        return result
    }

    /// Lines where an import statement can start, read as plain text (no knowledge of comments or strings).
    static func importSites(_ text: String) -> [Int] {
        let re = try! NSRegularExpression(pattern: #"(?:^|;|\*/)\s*(?:@[A-Za-z_][A-Za-z0-9_]*(?:\([^)]*\))?\s*)*import(?![A-Za-z0-9_])"#)
        var out: [Int] = []
        for (i, line) in text.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
            let s = String(line)
            if re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil { out.append(i + 1) }
        }
        return out
    }
}

struct Token {
    enum Kind { case ident, punct }
    let kind: Kind
    let text: String
    let line: Int
    let backticked: Bool
}

final class Lexer {
    let u: [Unicode.Scalar]
    var i = 0
    var line = 1
    var tokens: [Token] = []
    var problems: [ImportScan.Problem] = []

    init(_ text: String) { u = Array(text.unicodeScalars) }

    func at(_ k: Int) -> Unicode.Scalar? { k < u.count ? u[k] : nil }

    func run() { code(untilParen: false) }

    /// Code: comments, strings, identifiers, punctuation. In an interpolation, returns at the `)` that closes it.
    func code(untilParen: Bool) {
        var depth = 0
        while i < u.count {
            let c = u[i]
            if c == "\n" { line += 1; i += 1; continue }
            if c == "/" && at(i + 1) == "/" { while i < u.count && u[i] != "\n" { i += 1 }; continue }
            if c == "/" && at(i + 1) == "*" { blockComment(); continue }
            if c == "#" || c == "\"" {
                var k = i, hashes = 0
                while at(k) == "#" { hashes += 1; k += 1 }
                if at(k) == "\"" { i = k; string(hashes: hashes); continue }
            }
            if c == "`" { backtick(); continue }
            if Self.identStart(c) { ident(); continue }
            if untilParen {
                if c == "(" { depth += 1 }
                if c == ")" {
                    if depth == 0 { i += 1; return }
                    depth -= 1
                }
            }
            if !c.properties.isWhitespace { tokens.append(Token(kind: .punct, text: String(c), line: line, backticked: false)) }
            i += 1
        }
        if untilParen { problems.append(.init(line: line, why: "file ends inside a string interpolation")) }
    }

    func blockComment() {
        let start = line
        var depth = 0
        while i < u.count {
            if u[i] == "/" && at(i + 1) == "*" { depth += 1; i += 2; continue }
            if u[i] == "*" && at(i + 1) == "/" {
                depth -= 1; i += 2
                if depth == 0 { return }
                continue
            }
            if u[i] == "\n" { line += 1 }
            i += 1
        }
        problems.append(.init(line: start, why: "block comment never closed"))
    }

    /// At the opening quote of a string whose delimiter carries `hashes` leading `#`.
    func string(hashes h: Int) {
        let start = line
        let multi = at(i) == "\"" && at(i + 1) == "\"" && at(i + 2) == "\""
        i += multi ? 3 : 1
        if multi {
            var k = i
            while let c = at(k), c != "\n" {
                if !c.properties.isWhitespace {
                    problems.append(.init(line: line, why: "text after an opening \"\"\" (not a valid multi-line string)"))
                    break
                }
                k += 1
            }
        }
        while i < u.count {
            let c = u[i]
            if c == "\\" {
                var k = i + 1, n = 0
                while n < h && at(k) == "#" { n += 1; k += 1 }
                if n == h {
                    if at(k) == "(" { i = k + 1; code(untilParen: true); continue }
                    if at(k) == "\n" { line += 1 }
                    i = k + 1
                    continue
                }
                i += 1
                continue
            }
            if c == "\n" {
                if !multi {
                    problems.append(.init(line: start, why: "a one-line string runs past the end of its line"))
                    line += 1; i += 1
                    return
                }
                line += 1; i += 1
                continue
            }
            if c == "\"" {
                let q = multi ? 3 : 1
                if (0..<q).allSatisfy({ at(i + $0) == "\"" }) {
                    var k = i + q, n = 0
                    while n < h && at(k) == "#" { n += 1; k += 1 }
                    if n == h { i = k; return }
                }
            }
            i += 1
        }
        problems.append(.init(line: start, why: "string never closed"))
    }

    func ident() {
        let s = i
        while i < u.count, Self.identContinue(u[i]) { i += 1 }
        tokens.append(Token(kind: .ident, text: Self.text(u[s..<i]), line: line, backticked: false))
    }

    func backtick() {
        let s = i + 1
        var k = s
        while k < u.count, u[k] != "`", u[k] != "\n" { k += 1 }
        if at(k) == "`" {
            tokens.append(Token(kind: .ident, text: Self.text(u[s..<k]), line: line, backticked: true))
            i = k + 1
        } else {
            tokens.append(Token(kind: .punct, text: "`", line: line, backticked: false))
            i += 1
        }
    }

    static func identStart(_ c: Unicode.Scalar) -> Bool { c == "_" || c.properties.isAlphabetic }
    static func identContinue(_ c: Unicode.Scalar) -> Bool { identStart(c) || c.properties.numericType != nil }
    static func text(_ s: ArraySlice<Unicode.Scalar>) -> String {
        var v = String.UnicodeScalarView()
        v.append(contentsOf: s)
        return String(v)
    }
}
