// Not `@testable`, so that these tests use only what a client such as the CLI can.
import DocCTableFormat
import Foundation
import Testing

@Suite struct TableFormatterTests {
    @Test(arguments: Golden.cases("format"))
    func format(name: String) throws {
        try Golden.check("format", name) { DocCTableFormat.format($0) }
    }

    @Test(arguments: Golden.cases("format"), [true, false])
    func formattingTwiceChangesNothing(name: String, alignsCellContents: Bool) throws {
        let url = Golden.fixturesURL.appendingPathComponent("format/\(name)/input.md")
        let options = DocCTableFormat.FormatOptions(alignsCellContents: alignsCellContents)
        let once = DocCTableFormat.format(try String(contentsOf: url, encoding: .utf8), options: options)
        #expect(DocCTableFormat.format(once, options: options) == once)
    }

    /// Body text wider than the header, in every alignment, and spans that start in a centered and a right column.
    static let alignedTable = """
        | l | c | r | n |
        | :- | :-: | -: | - |
        | left | center | right | none |
        | x | center span || y |
        | x | y | right span ||

        """

    @Test func placesCellTextByAlignmentByDefault() {
        #expect(
            DocCTableFormat.format(Self.alignedTable) == """
                | l    |   c    |     r | n    |
                | :--- | :----: | ----: | ---- |
                | left | center | right | none |
                | x    |  center span  || y    |
                | x    |   y    |  right span ||

                """)
    }

    @Test func placesCellTextAtTheLeftWhenAsked() {
        #expect(
            DocCTableFormat.format(Self.alignedTable, options: .init(alignsCellContents: false)) == """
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
    func joinsEmptyCellsOnlyInTablesWithoutErrors(source: String) {
        let diagnostics = DocCTableFormat.check(source)
        let hasError = diagnostics.contains { $0.severity == .error }
        #expect(!diagnostics.isEmpty)
        #expect(DocCTableFormat.check(DocCTableFormat.format(source)) == (hasError ? diagnostics : []))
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
        // A column span in the first column, in the body and in the header.
        "| a | b |\n| - | - |\n|| 2 |\n",
        "|| b |\n| - | - |\n| 1 | 2 |\n",
    ]

    @Test(arguments: tablesLeftAlone)
    func leavesTablesWithMisplacedCellsAlone(input: String) {
        // Trailing white space shows that the lines are not rebuilt.
        let table = input.replacingOccurrences(of: "\n", with: "  \n")
        let document = "Text\n\n" + table + "\n| x |\n| - |\n"
        #expect(DocCTableFormat.format(document) == "Text\n\n" + table + "\n| x   |\n| --- |\n")
    }
}
