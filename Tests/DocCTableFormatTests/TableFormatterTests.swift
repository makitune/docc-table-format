// Not `@testable`, so that these tests use only what a client such as the CLI can.
import DocCTableFormat
import Foundation
import Markdown
import Testing

/// Article: Formatting-Rules.md、Distribution-Performance-And-Tests.md「性能」
@Suite struct TableFormatterTests {
    @Test(arguments: Golden.cases("format"))
    func format(name: String) throws {
        try Golden.check("format", name) { try DocCTableFormat.format($0) }
    }

    @Test(arguments: Golden.cases("format"), [true, false])
    func formattingTwiceChangesNothing(name: String, alignsCellContents: Bool) throws {
        let url = Golden.fixturesURL.appendingPathComponent("format/\(name)/input.md")
        let options = DocCTableFormat.FormatOptions(alignsCellContents: alignsCellContents)
        let once = try DocCTableFormat.format(try String(contentsOf: url, encoding: .utf8), options: options)
        #expect(try DocCTableFormat.format(once, options: options) == once)
    }

    @Test(arguments: Golden.cases("tight"))
    func tight(name: String) throws {
        try Golden.check("tight", name) { try DocCTableFormat.format($0, options: .init(style: .tight)) }
    }

    @Test(arguments: Golden.cases("max-line-width"))
    func maxLineWidth(name: String) throws {
        try Golden.check("max-line-width", name) { try DocCTableFormat.format($0, options: .init(maxLineWidth: 20)) }
    }

    @Test func keepsANULInACell() throws {
        let formatted = try DocCTableFormat.format("| a\0b |\n|-|\n")
        #expect(Array(formatted.utf8) == Array("| a\0b  |\n| --- |\n".utf8))
    }

    /// The span that ends further left is the later of the two.
    @Test func widensTheSpanThatEndsFurtherLeftFirst() throws {
        let source = "| a | b | c |\n|-|-|-|\n| y | second span is longer ||\n| first span is long || x |\n"
        #expect(
            try DocCTableFormat.format(source) == """
                | a   | b             | c      |
                | --- | ------------- | ------ |
                | y   | second span is longer ||
                | first span is long || x      |

                """)
    }

    /// Text and tables of a few columns. The limit is far above the one second of the requirement, which is measured by
    /// hand before a release, so that a debug build on a busy machine passes, and this fails only for a change that is
    /// slower by an order of magnitude.
    @Test func handlesTenThousandLinesInTime() throws {
        let table = "| a | b | c |\n|-|-|-|\n" + String(repeating: "| 1 | 2 | 3 |\n", count: 94)
        let source = String(repeating: "## Title\n\ntext\n\n\(table)\n", count: 100)
        let time = try ContinuousClock().measure {
            _ = DocCTableFormat.check(source)
            _ = try DocCTableFormat.format(source)
        }
        #expect(time < .seconds(30))
    }

    @Test func keepsLongTablesSpacedWithoutALimit() throws {
        let table = "| a | \(String(repeating: "x", count: 300)) |\n"
        let source = table + "| --- | --- |\n"
        let formatted = try DocCTableFormat.format(source)
        #expect(formatted.hasPrefix("| a   | x"))
    }

    /// Only the last row is indented, which makes it two columns longer than the others.
    @Test func switchesWhenOnlyOneLineIsTooLong() throws {
        let source = "| a | 123456 |\n| - | - |\n  | 1 | 2 |\n"
        #expect(try DocCTableFormat.format(source, options: .init(maxLineWidth: 18)).hasPrefix("| a   |"))
        #expect(
            try DocCTableFormat.format(source, options: .init(maxLineWidth: 17))
                == "|a  |123456|\n|---|------|\n  |1  |2     |\n")
    }

    @Test func placesCellTextAtTheLeftInTheTightStyle() throws {
        #expect(
            try DocCTableFormat.format(Self.alignedTable, options: .init(alignsCellContents: false, style: .tight))
                == """
                |l   |c     |r    |n    |
                |:---|:----:|----:|-----|
                |left|center|right|none |
                |x   |center span||y    |
                |x   |y     |right span||

                """)
    }

    @Test(
        arguments: ["format", "tight", "max-line-width"].flatMap { group in
            Golden.cases(group).map { "\(group)/\($0)" }
        })
    func everyStyleKeepsTheStructureAndIsStable(path: String) throws {
        let url = Golden.fixturesURL.appendingPathComponent("\(path)/input.md")
        let source = try String(contentsOf: url, encoding: .utf8)
        // Only the style differs from the default, so the parsed tables must be the same.
        let spaced = Document(parsing: try DocCTableFormat.format(source), options: .parseBlockDirectives)
        for options: DocCTableFormat.FormatOptions in [.init(style: .tight), .init(maxLineWidth: 20)] {
            let once = try DocCTableFormat.format(source, options: options)
            #expect(Document(parsing: once, options: .parseBlockDirectives).hasSameStructure(as: spaced))
            #expect(try DocCTableFormat.format(once, options: options) == once)
        }
    }

    @Test(
        arguments: [
            "| a | b |\n|-|-|\n| 1 | |\n| ^ | ^ |\n\n| c |\n| - | - |\n\n|x\n|\n",
            "| a\tb | [l](<x\ty>) |\n|-|-|\n| c\td | e |\n",
            directiveWithDeepTable,
        ])
    func checkingAndFormattingAtOnceGivesTheSameResults(source: String) {
        let both = DocCTableFormat.checkAndFormat(source, options: .init())
        #expect(both.diagnostics == DocCTableFormat.check(source))
        #expect(
            both.formatted
                == Result { () throws(DocCTableFormat.FormatError) in try DocCTableFormat.format(source) })
    }

    /// Tables indented with tabs, with no tab in a cell, so formatting may not change their structure.
    @Test(arguments: [
        "@A {\n\t| a | b |\n\t| - | - |\n\t| big ||\n\t| ^ ||\n}\n",
        "@Row {\n\t@Column {\n\t\ttext\n\n\t\t| a | b |\n\t\t| - | - |\n\t\t| 1 | 2 |\n\t}\n}\n",
        "@A {\n    text\n\n \t| a |\n  \t| - |\n    | 1 |\n}\n",
    ])
    func replacingTabIndentationKeepsTheStructure(source: String) throws {
        for options: DocCTableFormat.FormatOptions in [.init(), .init(style: .tight), .init(maxLineWidth: 1)] {
            let once = try DocCTableFormat.format(source, options: options)
            #expect(!once.split(separator: "\n").contains { $0.contains("|") && $0.contains("\t") })
            let before = Document(parsing: source, options: .parseBlockDirectives)
            #expect(Document(parsing: once, options: .parseBlockDirectives).hasSameStructure(as: before))
            #expect(try DocCTableFormat.format(once, options: options) == once)
        }
    }

    /// A tab reaches the next multiple of four display columns of the line as it was, so a tab after full width
    /// text or another tab is narrower than four.
    @Test(arguments: [
        ("a\tb", "a  b"),
        ("ab\tb", "ab b"),
        ("abc\tb", "abc    b"),
        ("全\tb", "全 b"),
        ("全a\tb", "全a    b"),
        ("a\t\tb", "a      b"),
        ("`a\tb`", "`a b`"),
        ("`\t`", "`  `"),
    ])
    func expandsTabsFromTheStartOfTheLine(cell: String, expected: String) throws {
        // Each cell starts at column 1, after the pipe.
        #expect(try DocCTableFormat.format("|\(cell)|\n|-|\n").hasPrefix("| \(expected) |\n"))
    }

    /// The indentation counts toward a tab's position, and a tab in a cell changes no structure.
    /// Each pair is a source and the same source with the tabs in its cells written as spaces.
    @Test(arguments: [
        ("  |a\tb|\n  |-|\n", "  |a    b|\n  |-|\n"),
        ("@A {\n \t|a\tb|\n \t|-|\n}\n", "@A {\n \t|a  b|\n \t|-|\n}\n"),
        ("| a | b |\n| - | - |\n|\tbig\t||\n|\t^\t||\n", "| a | b |\n| - | - |\n|   big ||\n|   ^ ||\n"),
    ])
    func expandsCellTabsAfterIndentation(source: String, spaced: String) throws {
        let formatted = try DocCTableFormat.format(source)
        #expect(try DocCTableFormat.format(spaced) == formatted)
        let before = Document(parsing: spaced, options: .parseBlockDirectives)
        #expect(Document(parsing: formatted, options: .parseBlockDirectives).hasSameStructure(as: before))
    }

    /// Tables in block quotes and lists, each with its formatted lines.
    @Test(arguments: [
        // A line with only `|` right below the table, read without its `>`, keeps the empty cell.
        ("> | a | b |\n> |-|-|\n> | 1 | |\n> |\n", "> | a   | b   |\n> | --- | --- |\n> | 1   |     |\n> |\n"),
        // Markers of different widths, and a header without its `>` on a lazy continuation line, do not line up.
        (">| a | b |\n> |-|-|\n> | 1 | 2 |\n", ">| a   | b   |\n> | --- | --- |\n> | 1   | 2   |\n"),
        ("> text\n| a | b |\n> |-|-|\n", "> text\n| a   | b   |\n> | --- | --- |\n"),
        // Nor does a header after a checkbox.
        ("- [ ] | a | b |\n  |-|-|\n", "- [ ] | a   | b   |\n  | --- | --- |\n"),
    ])
    func formatsTablesInContainers(source: String, expected: String) throws {
        #expect(try DocCTableFormat.format(source) == expected)
    }

    /// Body text wider than the header, in every alignment, and spans that start in a centered and a right column.
    static let alignedTable = """
        | l | c | r | n |
        | :- | :-: | -: | - |
        | left | center | right | none |
        | x | center span || y |
        | x | y | right span ||

        """

    @Test func placesCellTextByAlignmentByDefault() throws {
        #expect(
            try DocCTableFormat.format(Self.alignedTable) == """
                | l    |   c    |     r | n    |
                | :--- | :----: | ----: | ---- |
                | left | center | right | none |
                | x    |  center span  || y    |
                | x    |   y    |  right span ||

                """)
    }

    @Test func placesCellTextAtTheLeftWhenAsked() throws {
        #expect(
            try DocCTableFormat.format(Self.alignedTable, options: .init(alignsCellContents: false)) == """
                | l    | c      | r     | n    |
                | :--- | :----: | ----: | ---- |
                | left | center | right | none |
                | x    | center span   || y    |
                | x    | y      | right span  ||

                """)
    }

    /// Tables with empty body cells become tables without any diagnostic, unless they have errors.
    /// Then formatting fixes none of the empty cells, so that the diagnostics stay the same.
    @Test(
        arguments: TableCheckTests.emptyBodyCells.map(\.source) + [
            // The check of a single table does not find a line with only `|` below it.
            "| a | b |\n| - | - |\n| 1 | |\n|\n",
            "@A {\n  | a | b |\n  | - | - |\n  | 1 | |\n  |\n}\n",
            // No line below the table, and one that has more than a `|`.
            "| a | b |\n| - | - |\n| 1 | |",
            "| a | b |\n| - | - |\n| 1 | |\n> |\n",
        ])
    func joinsEmptyCellsOnlyInTablesWithoutErrors(source: String) throws {
        let diagnostics = DocCTableFormat.check(source)
        let hasError = diagnostics.contains { $0.severity == .error }
        #expect(!diagnostics.isEmpty)
        #expect(try DocCTableFormat.check(DocCTableFormat.format(source)) == (hasError ? diagnostics : []))
    }

    /// Tables that the check reports as errors, which the formatter leaves as written.
    static let tablesLeftAlone = [
        // A body row with more cells than the header.
        "| a | b |\n| - | - |\n| 1 | 2 | 3 |\n",
        "| a | b |\n| - | - |\n| 1 | 2 ||\n",
        // A body row with fewer cells than the header, with and without a span.
        "| a | b | c |\n| - | - | - |\n| 1 | 2 |\n",
        "| a | b | c |\n| - | - | - |\n| 1 || \n| 2 | 3 | 4 |\n",
        "| a | b |\n| - | - |\ntail text\n",
        // A delimiter row with fewer or more cells than the header.
        "| a | b |\n| - |\n| 1 | 2 |\n",
        "| a |\n| - | - |\n| 1 |\n",
        // A column span in the first column, in the body and in the header.
        "| a | b |\n| - | - |\n|| 2 |\n",
        "|| b |\n| - | - |\n| 1 | 2 |\n",
        // Tabs stay in a table that is left alone.
        "| a | b |\n| - | - |\n|\t1\t| 2 | 3 |\n",
        "@A {\n\t| a | b |\n\t| - | - |\n\t|| 2 |\n}\n",
    ]

    @Test(arguments: tablesLeftAlone)
    func leavesTablesWithMisplacedCellsAlone(input: String) throws {
        // Trailing white space shows that the lines are not rebuilt.
        let table = input.replacingOccurrences(of: "\n", with: "  \n")
        let document = "Text\n\n" + table + "\n| x |\n| - |\n"
        #expect(try DocCTableFormat.format(document) == "Text\n\n" + table + "\n| x   |\n| --- |\n")
    }

    /// Spans, full width text, escapes and every alignment, without the empty cells and tabs that formatting changes.
    static let tableWithEverything = #"""
        [a]: /u
        | 項目 | b | c |
        |:-|:-:|-:|
        | \^ | a\|b | [a] |
        | 結合 || `x` |
        | ^ || a\ |
        | z | 日本語 ||

        """#

    @Test(
        arguments: [
            .init(), .init(alignsCellContents: false), .init(style: .tight), .init(maxLineWidth: 20),
        ] as [DocCTableFormat.FormatOptions])
    func keepsTheStructureOfTheSource(options: DocCTableFormat.FormatOptions) throws {
        let source = Self.tableWithEverything
        let once = try DocCTableFormat.format(source, options: options)
        #expect(once != source)
        let before = Document(parsing: source, options: .parseBlockDirectives)
        #expect(Document(parsing: once, options: .parseBlockDirectives).hasSameStructure(as: before))
        #expect(try DocCTableFormat.format(once, options: options) == once)
    }

    static let directiveWithDeepTable = "@A {\n\ttext\n\n\t\t| a |\n\t\t| - |\n}\n"

    /// Documents whose structure would change, each with the header line of the table that would change it.
    static let documentsThatWouldChange: [(source: String, line: Int)] = [
        // Without the `}` at the end of the header line, the directive goes on and takes in the table.
        ("@A {\nName | Value }\n--- | ---\na | b\n\n}\n", 2),
        // Spaces for the tabs turn the table into a code block.
        (directiveWithDeepTable, 4),
        ("@A {\n    intro\n\n\t\t| a |\n\t\t| - |\n}\n", 4),
        // These are lined up already for the default options, so there only the tabs can be the reason.
        ("@A {\n\ttext\n\n\t\t| a   |\n\t\t| --- |\n}\n", 4),
        ("@A {\n\ttext\n\n\t\t| a   | b   |\n\t\t| --- | --- |\n\t\t| 1        | |\n}\n", 4),
        // With pipes around it, the header `---` becomes the delimiter row of a table with `[a]: /u` as its header.
        ("[a]: /u\n---\n|-\n1\n", 2),
        // The only table that changes the structure is the first, a middle or the last one, and of two it is the first.
        (directiveWithDeepTable + "\n| a |\n|-|\n\n| b |\n|-|\n", 4),
        ("| a |\n|-|\n\n" + directiveWithDeepTable + "\n| b |\n|-|\n", 7),
        ("| a |\n|-|\n\n| b |\n|-|\n\n" + directiveWithDeepTable, 10),
        ("| a |\n|-|\n\n" + directiveWithDeepTable + directiveWithDeepTable, 7),
        // Tables that are lined up already stay out of the search for the table.
        ("| a   |\n| --- |\n\n" + directiveWithDeepTable + "\n| b   |\n| --- |\n", 7),
        ("| a   |\n| --- |\n\n| b |\n|-|\n\n| c   |\n| --- |\n\n" + directiveWithDeepTable, 13),
        // A table that is left alone does not shift the line.
        ("| a |\n|-|\n|| b |\n\n" + directiveWithDeepTable, 8),
        // A form feed is no line ending in Markdown.
        ("a\u{0C}b\n\n" + directiveWithDeepTable, 6),
    ]

    @Test(arguments: documentsThatWouldChange)
    func failsWhenTheStructureWouldChange(source: String, line: Int) {
        for options: DocCTableFormat.FormatOptions in [.init(), .init(style: .tight), .init(maxLineWidth: 1)] {
            #expect(throws: DocCTableFormat.FormatError(line: line)) {
                try DocCTableFormat.format(source, options: options)
            }
        }
    }

    /// Empty cells that become spans and tabs in cells that become spaces change the parsed table, but not by mistake.
    @Test(arguments: [
        ("| a | b |\n|-|-|\n| 1 | |\n", "| 1        ||\n"),
        ("| a | b |\n|-|-|\n| 1 |\t|\n", "| 1        ||\n"),
        // A full width space is text to swift-cmark, so it needs no pipe after it to be a cell.
        ("| a | b |\n|-|-|\n| 1 |\u{3000}\n", "| 1        ||\n"),
        ("a | b | c\n-|-|-\na\\|b | \u{3000} | |\n", "| a\\|b          |||\n"),
        ("| a | b |\n|-|-|\n| `x\ty` | 2\t3 |\n", "| `x    y` | 2  3 |\n"),
        // An empty cell after a span, and empty cells up to one without a pipe after it.
        ("| a | b | c |\n|-|-|-|\n| 1 || |\n", "| 1             |||\n"),
        ("a | b | c\n-|-|-\n1 | | \u{3000}\n", "| 1             |||\n"),
        // The tab is expanded before the empty cell becomes `||`.
        ("| a | b | c |\n|-|-|-|\n| 1 | | `x\ty` |\n", "| 1        || `x  y` |\n"),
        // In a table with an error, the empty cell stays and only the tab goes.
        ("| a | b |\n|-|-|\n| ^ | |\n| 1\t2 | 3 |\n", "| 1 2 | 3   |\n"),
        ("| a | b |\n|-|-|\n| 1\t2 | |\n|\n", "| 1 2 |     |\n|\n"),
    ])
    func allowsTheChangesThatAreMeant(source: String, lastLine: String) throws {
        let formatted = try DocCTableFormat.format(source)
        #expect(formatted.hasSuffix("\n" + lastLine))
        for options: DocCTableFormat.FormatOptions in [
            .init(), .init(alignsCellContents: false), .init(style: .tight), .init(maxLineWidth: 1),
        ] {
            let once = try DocCTableFormat.format(source, options: options)
            #expect(try DocCTableFormat.format(once, options: options) == once)
        }
    }

    /// The error's message suggests it.
    @Test(arguments: documentsThatWouldChange)
    func ignoringTheTableAvoidsTheError(source: String, line: Int) throws {
        var lines = source.components(separatedBy: "\n")
        let indentation = lines[line - 1].prefix { $0 == " " || $0 == "\t" }
        lines.insert(indentation + "<!-- docc-table-ignore -->", at: line - 1)
        let ignored = lines.joined(separator: "\n")
        do {
            _ = try DocCTableFormat.format(ignored)
        } catch {
            // Only another table, further down, may still be in the way.
            #expect(error.line > line + 1)
        }
    }

    @Test func describesTheErrorWithItsMessage() {
        let error = DocCTableFormat.FormatError(line: 1)
        #expect(error.localizedDescription == error.message)
    }
}
