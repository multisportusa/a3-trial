/// Which modules a Swift source file brings in, read the way the compiler reads it.
///
/// The authority is swift-syntax's SwiftParser (the Swift project's own parser): every `ImportDeclSyntax` in every
/// `#if` clause, active or not (a layer may not name a forbidden module on any platform or configuration). A file the
/// parser cannot read is reported, never passed.
/// A second rule needs no parser: every occurrence of the six bytes i-m-p-o-r-t that does not touch [A-Za-z0-9_] must
/// be the keyword of an `ImportDeclSyntax` the parser read. The compiler cannot bring a module in without those bytes,
/// so if any compiler ever disagrees with SwiftParser about what is code, the hidden keyword sits in what SwiftParser
/// calls a comment, string or regex, and this rule reports it.
import SwiftParser
import SwiftSyntax

public enum Imports {
    public struct Found: Equatable, Sendable {
        public let module: String
        public let line: Int
        public let exported: Bool
    }

    public struct Result: Sendable {
        public var found: [Found] = []
        /// Line of the first syntax error, if the parser reports any.
        public var parseError: Int? = nil
        /// Lines where the word appears but is not the keyword of a declaration the parser read.
        public var strayWords: [Int] = []
    }

    public static func read(_ text: String) -> Result {
        let tree = Parser.parse(source: text)
        let lines = SourceLocationConverter(fileName: "", tree: tree)
        func line(_ offset: Int) -> Int { lines.location(for: AbsolutePosition(utf8Offset: offset)).line }
        var r = Result()
        if tree.hasError { r.parseError = firstErrorOffset(tree).map(line) ?? 1 }
        let v = Collector(viewMode: .all)
        v.walk(tree)
        var keywords = Set<Int>()
        for d in v.decls {
            let at = d.importKeyword.positionAfterSkippingLeadingTrivia.utf8Offset
            keywords.insert(at)
            r.found.append(Found(module: d.path.first?.name.text ?? "", line: line(at),
                                 exported: d.attributes.trimmedDescription.contains("_exported")))
        }
        for at in wordOffsets(text) where !keywords.contains(at) { r.strayWords.append(line(at)) }
        return r
    }

    final class Collector: SyntaxVisitor {
        var decls: [ImportDeclSyntax] = []
        override func visit(_ node: ImportDeclSyntax) -> SyntaxVisitorContinueKind {
            decls.append(node)
            return .visitChildren
        }
    }

    /// Byte offset of the first missing or unexpected token (where the parser's error is), if any.
    static func firstErrorOffset(_ tree: SourceFileSyntax) -> Int? {
        for t in tree.tokens(viewMode: .all) where t.presence == .missing || t.parent?.is(UnexpectedNodesSyntax.self) == true {
            return t.positionAfterSkippingLeadingTrivia.utf8Offset
        }
        return nil
    }

    /// The six bytes i m p o r t, spelled as numbers so that this file holds the word only as a keyword.
    static let word: [UInt8] = [0x69, 0x6D, 0x70, 0x6F, 0x72, 0x74]

    /// Byte offsets of every occurrence of the word not touching [A-Za-z0-9_]. Any other byte (non-ASCII included)
    /// counts as a boundary, so this finds more occurrences, never fewer.
    static func wordOffsets(_ text: String) -> [Int] {
        let b = Array(text.utf8)
        func identByte(_ c: UInt8) -> Bool { (c >= 0x30 && c <= 0x39) || (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A) || c == 0x5F }
        var out: [Int] = []
        guard b.count >= word.count else { return out }
        for i in 0...(b.count - word.count) where b[i] == word[0] && Array(b[i..<(i + word.count)]) == word {
            let before = i == 0 ? false : identByte(b[i - 1])
            let after = i + word.count < b.count ? identByte(b[i + word.count]) : false
            if !before && !after { out.append(i) }
        }
        return out
    }
}
