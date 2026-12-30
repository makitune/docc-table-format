import DocCTableFormat
import Markdown
import Testing

/// Formats random documents and compares the results with the documents themselves.
///
/// ``DocCTableFormat/format(_:options:)`` checks its result against a document that it builds with the functions that
/// it formats with, so a mistake in them could be on both sides.
/// These tests look for such mistakes from the outside.
/// Article: Formatting-Rules.md「整形の安全性」
@Suite struct RandomDocumentTests {
    /// SplitMix64. The same seed gives the same documents in every run.
    private struct Generator: RandomNumberGenerator {
        var state: UInt64

        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }

    private static let cells = [
        "a", "1", "日本", "", "", " ", "\t", "\u{3000}", "^", "^", "\\^", "a\\|b", "a\\", "a\tb", "`x`", "}", "---",
        "[a]: /u",
        "[a]", "# h", "- x", "```", "@A {", "&nbsp;", "e\u{301}",
    ]
    private static let delimiters = ["-", " - ", ":-:", "--:", ":--", "\t-"]
    private static let otherLines = [
        "", "", "text", "[a]: /u", "---", "@A {", "}", "```", "|", "| |", "<div>", "- item", "> q", "    code",
    ]
    private static let indentations = ["", "", "", "  ", "\t", " \t", "    ", "\t\t"]
    /// The markers for the first line and the other lines of a document in a block quote or a list item, or none.
    private static let containers = [
        ("", ""), ("", ""), ("", ""), ("> ", "> "), (">", ">"), ("- ", "  "), ("1. ", "   "), ("- [ ] ", "  "),
        ("> - ", ">   "), ("- > ", "  > "),
    ]
    private static let options: [DocCTableFormat.FormatOptions] = [
        .init(), .init(alignsCellContents: false), .init(style: .tight), .init(maxLineWidth: 12),
    ]

    /// A document, and whether it is in a block quote or a list item.
    private static func document(using generator: inout Generator) -> (String, isNested: Bool) {
        var lines: [String] = []
        let indentation = indentations.randomElement(using: &generator)!
        func add(_ line: String) {
            let isOdd = Int.random(in: 0..<4, using: &generator) == 0
            lines.append((isOdd ? indentations.randomElement(using: &generator)! : indentation) + line)
        }
        func row(_ choices: [String], count: Int) -> String {
            let cells = (0..<count).map { _ in choices.randomElement(using: &generator)! }
            let pipes = ["|", "|", "|", ""]
            return pipes.randomElement(using: &generator)! + cells.joined(separator: "|")
                + pipes.randomElement(using: &generator)!
        }
        for _ in 0..<Int.random(in: 1...3, using: &generator) {
            for _ in 0..<Int.random(in: 0...2, using: &generator) {
                add(otherLines.randomElement(using: &generator)!)
            }
            let count = Int.random(in: 1...3, using: &generator)
            add(row(cells, count: count))
            add(row(delimiters, count: count))
            for _ in 0..<Int.random(in: 0...3, using: &generator) { add(row(cells, count: count)) }
        }
        let (first, rest) = containers.randomElement(using: &generator)!
        let nested = lines.indices.map { ($0 == 0 ? first : rest) + lines[$0] }
        return (nested.joined(separator: "\n") + "\n", !first.isEmpty)
    }

    /// The structure of a document, with the same text for an empty cell and a column span, and without the white space
    /// in cells, which formatting may change.
    private static func outline(of markup: any Markup) -> String {
        if let table = markup as? Markdown.Table {
            let rows = [Array(table.head.cells)] + table.body.rows.map { Array($0.cells) }
            let cells = rows.map { row in
                row.map { cell in
                    let content = cell.children.map { $0.debugDescription() }.joined()
                        .filter { !$0.isWhitespace }.replacing("└─Text\"\"", with: "")
                    return cell.rowspan == 0 ? "^" : content
                }
            }
            return "Table \(table.columnAlignments) \(cells)"
        }
        if markup is Paragraph || markup.childCount == 0 { return markup.debugDescription() }
        return "\(type(of: markup)) [" + markup.children.map { outline(of: $0) }.joined(separator: "\n") + "]"
    }

    @Test(arguments: [1, 2, 3, 4] as [UInt64])
    func formattingKeepsTheStructureAndIsStable(seed: UInt64) throws {
        var generator = Generator(state: seed)
        var changed = 0
        var changedNested = 0
        var failed = 0
        for _ in 0..<1000 {
            let (source, isNested) = Self.document(using: &generator)
            let options = Self.options.randomElement(using: &generator)!
            guard let once = try? DocCTableFormat.format(source, options: options) else {
                failed += 1
                continue
            }
            if once != source {
                changed += 1
                if isNested { changedNested += 1 }
            }
            let before = Self.outline(of: Document(parsing: source, options: .parseBlockDirectives))
            let after = Self.outline(of: Document(parsing: once, options: .parseBlockDirectives))
            #expect(after == before, "\(source.debugDescription)")
            #expect(try DocCTableFormat.format(once, options: options) == once, "\(source.debugDescription)")
        }
        // Documents without a table to format, or with too many errors, would prove nothing.
        // Neither would leaving alone the tables in block quotes and lists.
        #expect(changed > 200)
        #expect(changedNested > 100)
        #expect(failed < 50)
    }
}
