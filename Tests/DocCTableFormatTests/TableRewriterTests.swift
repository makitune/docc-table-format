import Markdown
import Testing

@testable import DocCTableFormat

/// Article: Formatting-Rules.md「解析と書き換えの範囲」「入れ子の表」
@Suite struct TableRewriterTests {
    /// Documents with tables, each with the result of replacing table line `n` by `Tn` and the number of tables.
    static let documents: [(input: String, expected: String, tables: Int)] = [
        // Surrounding text, two tables, no final newline.
        (
            "# 見出し\n\n| a | b |\n| - | - |\n| 1 || \n\ntext  \n\n| c |\n|---|",
            "# 見出し\n\nT0\nT1\nT2\n\ntext  \n\nT0\nT1",
            2
        ),
        // Paragraph lines right above the table.
        ("one\ntwo\n| a | b |\n| - | - |\n| 1 | 2 |\n\nend\n", "one\ntwo\nT0\nT1\nT2\n\nend\n", 1),
        // The same without body rows, where only the table's range gives the position.
        ("intro\n| a | b |\n| - | - |\n", "intro\nT0\nT1\n", 1),
        // Text right below a table is one of its rows, as GFM has it.
        ("| a |\n| - |\ntail text\n\nz\n", "T0\nT1\nT2\n\nz\n", 1),
        // Paragraph text right above a table inside a block directive.
        ("@A {\n  intro\n  | a |\n  | - |\n  | 1 |\n}\n", "@A {\n  intro\n  T0\n  T1\n  T2\n}\n", 1),
        // Indentation stays outside the table.
        ("  | a |\n | - |\n   | 1 |  \n", "  T0\n T1\n   T2\n", 1),
        // A combining mark right after the indentation.
        ("| a |\n| - |\n  \u{301}\n", "T0\nT1\n  T2\n", 1),
        // Line terminators.
        ("x\r\n\r\n| a |\r\n| - |\r\n| 1 |\r\n\r\ny\r\n", "x\r\n\r\nT0\r\nT1\r\nT2\r\n\r\ny\r\n", 1),
        ("x\r\r| a |\r| - |\r| 1 |\r", "x\r\rT0\rT1\rT2\r", 1),
        // Byte order mark.
        ("\u{FEFF}| a |\n| - |\n", "\u{FEFF}T0\nT1\n", 1),
        // Bytes that a parser or string comparison could normalize away.
        (
            "e\u{301} \"q\" -- \u{0}\n\n| a |\n| - |\n| \u{0} |\n\n\té\n",
            "e\u{301} \"q\" -- \u{0}\n\nT0\nT1\nT2\n\n\té\n",
            1
        ),
        // swift-markdown counts U+2028 as a line break when it parses block directives.
        ("a\u{2028}b\n\n| a |\n| - |\n| 1 |\n\nz\n", "a\u{2028}b\n\nT0\nT1\nT2\n\nz\n", 1),
        // The markers of block quotes and list items stay outside the table.
        ("> | a |\n> | - |\n> | 1 |\n", "> T0\n> T1\n> T2\n", 1),
        (">\t| a |\n>| - |\n", ">\tT0\n>T1\n", 1),
        ("- item\n\n  | a |\n  | - |\n", "- item\n\n  T0\n  T1\n", 1),
        ("- | a |\n  | - |\n", "- T0\n  T1\n", 1),
        ("10) [ ] | a |\n    | - |\n", "10) [ ] T0\n    T1\n", 1),
        ("- > - | a |\n  >   | - |\n", "- > - T0\n  >   T1\n", 1),
        ("@A {\n  > | a |\n  > | - |\n}\n", "@A {\n  > T0\n  > T1\n}\n", 1),
        // A line out of the quote is not a row.
        ("> | a |\n> | - |\n| 1 |\n", "> T0\n> T1\n| 1 |\n", 1),
        // Block directives, nested and indented.
        (
            "@Row {\n  @Column {\n    text\n\n    | 日本 | b |\n    | - | - |\n    | c || \n  }\n}\n",
            "@Row {\n  @Column {\n    text\n\n    T0\n    T1\n    T2\n  }\n}\n",
            1
        ),
        (
            "@A(x: 1) {\r\n\tintro\r\n\t| a |\r\n\t| - |\r\n}\r\n",
            "@A(x: 1) {\r\n\tintro\r\n\tT0\r\n\tT1\r\n}\r\n",
            1
        ),
    ]

    /// Every combination of line terminator, block directive or none, lines above, body row count and lines below.
    static let combinations: [(input: String, expected: String, tables: Int)] = {
        var documents: [(input: String, expected: String, tables: Int)] = []
        for terminator in ["\n", "\r\n", "\r"] {
            for isInDirective in [false, true] {
                for above in [[], [""], ["intro"], ["one", "two"]] {
                    for bodyRows in 0...2 {
                        for below in [[], [""], ["", "tail"]] {
                            let table = ["| a |", "| - |"] + Array(repeating: "| 1 |", count: bodyRows)
                            let numbered = table.indices.map { "T\($0)" }
                            func document(_ table: [String]) -> String {
                                let lines = above + table + below
                                let wrapped = isInDirective ? ["@A {"] + lines.map { "  " + $0 } + ["}"] : lines
                                return wrapped.joined(separator: terminator) + terminator
                            }
                            documents.append((document(table), document(numbered), 1))
                        }
                    }
                }
            }
        }
        return documents
    }()

    /// Documents with no table to rewrite: no byte may change, even with a `transform` that changes every line.
    static let untouched = [
        "",
        "no table\n",
        "```\n| a |\n| - |\n```\n",
        "<!--\n| a |\n| - |\n-->\n",
    ]

    private func numberLines(_ source: String) -> String {
        DocCTableFormat.rewriteTables(in: source) { table in
            table.lines.indices.map { "T\($0)" }
        }
    }

    // `String` equality ignores Unicode normalization, so these compare UTF-8 bytes.

    @Test(arguments: documents + combinations)
    func replacesOnlyTableLines(input: String, expected: String, tables: Int) {
        #expect(Array(numberLines(input).utf8) == Array(expected.utf8))
    }

    @Test(arguments: documents + combinations + untouched.map { (input: $0, expected: $0, tables: 0) })
    func writingTablesBackKeepsEveryByte(input: String, expected: String, tables: Int) {
        var calls = 0
        let output = DocCTableFormat.rewriteTables(in: input) { table in
            calls += 1
            return table.lines.map { String($0) }
        }
        #expect(Array(output.utf8) == Array(input.utf8))
        // Without this, a rewriter that never calls `transform` would pass.
        // `replacesOnlyTableLines` covers whether the returned lines are used.
        #expect(calls == tables)
    }

    @Test(arguments: untouched)
    func leavesOtherDocumentsAlone(input: String) {
        #expect(Array(numberLines(input).utf8) == Array(input.utf8))
    }

    @Test func passesTheTableLines() {
        var lines: [[Substring]] = []
        _ = DocCTableFormat.rewriteTables(in: "intro\n  | a | b |\n  | - | - |\n  | 1 | 2 |  \n") { table in
            lines.append(table.lines)
            return table.lines.map { String($0) }
        }
        #expect(lines == [["| a | b |", "| - | - |", "| 1 | 2 |  "]])
    }

    typealias Container = DocCTableFormat.Container
    static let item = Container.listItem(firstLine: 1, hasCheckbox: false)

    /// Lines, each with its number, the containers it is in and its text without their markers.
    static let contents: [(line: String, number: Int, containers: [Container], content: String)] = [
        ("| a |", 1, [], "| a |"),
        ("\u{FEFF} \t| a |", 1, [], "| a |"),
        // One `>` for each block quote, with or without white space around it.
        ("> | a |", 1, [.blockQuote], "| a |"),
        (">| a |", 1, [.blockQuote], "| a |"),
        ("  >\t| a |", 1, [.blockQuote], "| a |"),
        ("> > | a |", 1, [.blockQuote, .blockQuote], "| a |"),
        ("> > a | b", 1, [.blockQuote], "> a | b"),
        // A line out of the quote.
        ("| a |", 1, [.blockQuote], "| a |"),
        // The bullet or number on the first line of a list item, and its checkbox.
        ("- | a |", 1, [item], "| a |"),
        ("* | a |", 1, [item], "| a |"),
        ("12) a | b", 3, [.listItem(firstLine: 3, hasCheckbox: false)], "a | b"),
        ("1. | a |", 1, [item], "| a |"),
        ("- [x] | a |", 1, [.listItem(firstLine: 1, hasCheckbox: true)], "| a |"),
        // The other lines of a list item have only indentation.
        ("  | a |", 2, [item], "| a |"),
        ("  - | a |", 2, [item], "- | a |"),
        ("  | a |", 2, [.listItem(firstLine: 1, hasCheckbox: true)], "| a |"),
        // Nested, outermost first.
        ("- > | a |", 1, [item, .blockQuote], "| a |"),
        ("  > | a |", 2, [item, .blockQuote], "| a |"),
        ("> - | a |", 1, [.blockQuote, item], "| a |"),
        (">   | a |", 2, [.blockQuote, item], "| a |"),
        ("- - | a |", 1, [item, .listItem(firstLine: 1, hasCheckbox: false)], "| a |"),
    ]

    @Test(arguments: contents)
    func dropsTheMarkersOfTheContainers(line: String, number: Int, containers: [Container], content: String) {
        let result = DocCTableFormat.content(of: line[...], number: number, in: containers)
        #expect(result == content)
        // The rewrite takes the markers from the line by the position of the text.
        #expect(result.endIndex == line.endIndex)
    }

    // swift-markdown has cell spans on without an option; this fails if that changes.
    @Test func parsesCellSpans() {
        var spans: [[[UInt]]] = []
        _ = DocCTableFormat.rewriteTables(in: "| a | b |\n| - | - |\n| big ||\n| ^ ||\n") { table in
            spans = Array(table.table.body.rows).map { row in
                Array(row.cells).map { [$0.colspan, $0.rowspan] }
            }
            return table.lines.map { String($0) }
        }
        // [colspan, rowspan] of each cell. 0 marks a cell covered from the left (colspan) or from above (rowspan).
        #expect(spans == [[[2, 2], [0, 1]], [[2, 0], [0, 1]]])
    }

    // `.failure` is satisfied by any crash, so these also check that the expected `fatalError` stops the process.

    private func expectStop(
        _ result: ExitTest.Result?,
        saying message: String,
        sourceLocation: Testing.SourceLocation = #_sourceLocation
    ) {
        // Without a result the exit test has already recorded its failure.
        guard let result else { return }
        let output = String(decoding: result.standardErrorContent, as: UTF8.self)
        #expect(output.contains(message), sourceLocation: sourceLocation)
    }

    @Test func stopsWhenTransformDropsALine() async {
        let result = await #expect(processExitsWith: .failure, observing: [\.standardErrorContent]) {
            _ = DocCTableFormat.rewriteTables(in: "| a |\n| - |\n") { _ in ["| a |"] }
        }
        expectStop(result, saying: "a table must keep its number of lines")
    }

    @Test func stopsWhenTransformAddsALine() async {
        let result = await #expect(processExitsWith: .failure, observing: [\.standardErrorContent]) {
            _ = DocCTableFormat.rewriteTables(in: "| a |\n| - |\n") { _ in ["| a |", "| - |", "| 1 |"] }
        }
        expectStop(result, saying: "a table must keep its number of lines")
    }

    @Test func stopsWhenTransformReturnsALineBreak() async {
        let result = await #expect(processExitsWith: .failure, observing: [\.standardErrorContent]) {
            _ = DocCTableFormat.rewriteTables(in: "| a |\n| - |\n") { _ in ["| a |", "| - |\r\n"] }
        }
        expectStop(result, saying: "a table must keep its number of lines")
    }

    // No input is known to give a parsed table without a position, so this builds a table that was not parsed.
    @Test func stopsWhenATableHasNoSourcePosition() async {
        let result = await #expect(processExitsWith: .failure, observing: [\.standardErrorContent]) {
            _ = DocCTableFormat.lineNumbers(of: Markdown.Table())
        }
        expectStop(result, saying: "a table has no source position")
    }
}
