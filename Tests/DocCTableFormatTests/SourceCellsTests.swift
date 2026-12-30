import Markdown
import Testing

@testable import DocCTableFormat

/// Article: Formatting-Rules.md「解析と書き換えの範囲」
@Suite struct SourceCellsTests {
    /// Lines, each with the contents of its cells and whether each cell is a column span.
    static let lines: [(line: String, contents: [String], spans: [Bool])] = [
        ("| a | b |", ["a", "b"], [false, false]),
        // Column and row spans.
        ("| big || small |", ["big", "", "small"], [false, true, false]),
        ("| ^ || 日本語 |", ["^", "", "日本語"], [false, true, false]),
        ("| a ||| b |", ["a", "", "", "b"], [false, true, true, false]),
        ("| a ||", ["a", ""], [false, true]),
        // In the first column, swift-cmark drops the cell instead of spanning it.
        ("|| a |", ["", "a"], [true, false]),
        // White space between the pipes makes an empty cell, not a span.
        ("| a | | b |", ["a", "", "b"], [false, false, false]),
        ("| a |\t| b |", ["a", "", "b"], [false, false, false]),
        // Escapes stay as written, and an escaped pipe does not split.
        ("| x \\| y | z |", ["x \\| y", "z"], [false, false]),
        ("| \\^ | \\| |", ["\\^", "\\|"], [false, false]),
        // swift-cmark takes the longest match, so a backslash escapes a pipe even after another backslash.
        ("| a\\\\| b |", ["a\\\\| b"], [false]),
        ("| a \\", ["a \\"], [false]),
        // Full width text, and a full width space, which swift-cmark does not trim.
        ("| 全角 | ｗ |", ["全角", "ｗ"], [false, false]),
        ("|　全角　|", ["　全角　"], [false]),
        // A pipe in a code span splits cells too, as in GFM.
        ("| `x|y` | c |", ["`x", "y`", "c"], [false, false, false]),
        ("| `x\\|y` | c |", ["`x\\|y`", "c"], [false, false]),
        // Without a leading or trailing pipe.
        ("a | b", ["a", "b"], [false, false]),
        ("| a | b", ["a", "b"], [false, false]),
        ("a | b |", ["a", "b"], [false, false]),
        ("a || b", ["a", "", "b"], [false, true, false]),
        ("tail text", ["tail text"], [false]),
        // Trailing white space.
        ("| a | b |  \t", ["a", "b"], [false, false]),
        ("| a | b  ", ["a", "b"], [false, false]),
        // Delimiter rows.
        ("| - | :-: | --: |", ["-", ":-:", "--:"], [false, false, false]),
        ("|---|---|", ["---", "---"], [false, false]),
        // No cells.
        ("", [], []),
        ("|", [], []),
        ("|  ", [], []),
    ]

    @Test(arguments: lines)
    func splitsCells(line: String, contents: [String], spans: [Bool]) {
        let cells = DocCTableFormat.cells(of: line[...])
        // `String` equality ignores Unicode normalization, so these compare scalars.
        #expect(cells.map { Array($0.content.unicodeScalars) } == contents.map { Array($0.unicodeScalars) })
        #expect(cells.map(\.isColumnSpan) == spans)
    }

    @Test func givesPositionsInTheLine() {
        let line = "  | 日本 |  ab  ||"
        let cells = DocCTableFormat.cells(of: line.dropFirst(2))
        let offsets = cells.map { offsets(of: $0.content, in: line) }
        #expect(offsets == [4..<10, 14..<16, 19..<19])
    }

    /// Body rows to parse with swift-markdown: the lines above, except those that end a table or start another block.
    static let bodyRows =
        lines.map(\.line).filter { !DocCTableFormat.cells(of: $0[...]).isEmpty }
        + ["| a | `|` |", "`a|b` | c", "| <a|b> |", "| [x|y](z) |", "| e\u{301} | \u{301} |"]

    /// swift-markdown splits each body row where `cells(of:)` does.
    @Test(arguments: bodyRows)
    func agreesWithSwiftMarkdown(row: String) throws {
        // More header cells than any row has, so that swift-markdown drops none.
        let width = 8
        let header = "|" + String(repeating: " h |", count: width) + "\n|" + String(repeating: " - |", count: width)
        let document = Document(parsing: header + "\n" + row + "\n")
        let table = try #require(document.child(at: 0) as? Markdown.Table)
        let parsed = try #require(table.body.child(at: 0) as? Markdown.Table.Row)
        // swift-markdown fills a short row with cells that have no position.
        let sourceCells = Array(parsed.cells).filter { $0.range != nil }

        let cells = DocCTableFormat.cells(of: row[...])
        try #require(cells.count == sourceCells.count)
        let bytes = Array(row.utf8)
        for (cell, sourceCell) in zip(cells, sourceCells) {
            // Columns count UTF-8 bytes from 1.
            let range = try #require(sourceCell.range)
            let source = (range.lowerBound.column - 1)..<(range.upperBound.column - 1)
            try #require(source.upperBound <= bytes.count)
            var text = bytes[source].drop { $0 == 0x20 || $0 == 0x09 }
            while let last = text.last, last == 0x20 || last == 0x09 { text.removeLast() }
            // The range of an empty cell ends with the pipe after it.
            let expected = Array(text) == [UInt8(ascii: "|")] ? [] : Array(text)

            let content = offsets(of: cell.content, in: row)
            #expect(source.lowerBound <= content.lowerBound && content.upperBound <= source.upperBound)
            #expect(Array(cell.content.utf8) == expected)
            #expect(cell.isColumnSpan == (sourceCell.colspan == 0))
        }
    }

    /// Cells beyond the header's width are missing from the parsed table but not from the source line.
    @Test func keepsCellsBeyondTheHeader() {
        var counts: [(parsed: Int, source: Int)] = []
        _ = DocCTableFormat.rewriteTables(in: "| a | b |\n| - | - |\n| 1 | 2 | 3 || 5 |\n") { table in
            let row = Array(table.table.body.rows)[0]
            counts.append((row.childCount, DocCTableFormat.cells(of: table.lines[2]).count))
            return table.lines.map { String($0) }
        }
        #expect(counts.map(\.parsed) == [2])
        #expect(counts.map(\.source) == [5])
    }

    /// The UTF-8 offsets of `text` in `line`.
    private func offsets(of text: Substring, in line: String) -> Range<Int> {
        let start = line.utf8.distance(from: line.startIndex, to: text.startIndex)
        return start..<(start + text.utf8.count)
    }
}
