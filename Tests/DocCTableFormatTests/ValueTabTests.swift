import Testing

@testable import DocCTableFormat

/// Tabs in values that spaces would change, and `|`-only lines below a table inside other blocks.
/// Article: Lint-Rules.md「検査: 値の中のタブ」「検査: パイプだけの行」
@Suite struct ValueTabTests {
    typealias Problem = DocCTableFormat.Diagnostic.Problem

    /// Tables already lined up, so that only the tab can make `check` report an error or `format` a change.
    static let values: [(source: String, column: Int)] = [
        ("| a   | b   |\n| --- | --- |\n| [x](<p\tq>) | y |\n", 1),
        ("| a   | b   |\n| --- | --- |\n| x | [x](<p\tq>) |\n", 2),
        ("| a   | b   |\n| --- | --- |\n| x | ![i](<p\tq>) |\n", 2),
        ("| a   | b   |\n| --- | --- |\n| x | [x](p \"t\tu\") |\n", 2),
        ("| a   | b   |\n| --- | --- |\n| x | <i title=\"p\tq\">x</i> |\n", 2),
        ("| a   | b   |\n| --- | --- |\n| x | <i title='p\tq'>x</i> |\n", 2),
        ("| a   | b   |\n| --- | --- |\n| x | <i title = \"p\tq\">x</i> |\n", 2),
        ("| a   | b   |\n| --- | --- |\n| x | ![i](p \"t\tu\") |\n", 2),
        ("| a   | b   |\n| --- | --- |\n| x | **[x](<p\tq>)** |\n", 2),
        ("| a   | b   | c   |\n| --- | --- | --- |\n| x || [x](<p\tq>) |\n", 3),
        ("> | a   | b   |\n> | --- | --- |\n> | x | [x](<p\tq>) |\n", 2),
        ("- | a   | b   |\n  | --- | --- |\n  | x | [x](<p\tq>) |\n", 2),
        ("@A {\n  | a   | b   |\n  | --- | --- |\n  | x | [x](<p\tq>) |\n}\n", 2),
    ]

    @Test(arguments: values)
    func aTabInAValueIsAnErrorAndStaysAsItIs(source: String, column: Int) throws {
        let lines = source.split(separator: "\n", omittingEmptySubsequences: false)
        let errorLine = lines.firstIndex { $0.contains("\t") }! + 1
        #expect(
            DocCTableFormat.check(source) == [
                .init(line: errorLine, severity: .error, problem: .tabInValue(column: column))
            ]
        )
        #expect(try DocCTableFormat.format(source) == source)
    }

    @Test func aTabInTheHeaderIsReportedOnTheHeaderLine() throws {
        let source = "| [x](<p\tq>) | b   |\n| --- | --- |\n| x | y |\n"
        #expect(DocCTableFormat.check(source) == [.init(line: 1, severity: .error, problem: .tabInValue(column: 1))])
        #expect(try DocCTableFormat.format(source) == source)
    }

    @Test func aTabInTheCellAndInAValueOfTheHeaderIsAnError() throws {
        let source = "| x\ty [x](<p\tq>) | b |\n| - | - |\n| 1 | 2 |\n"
        #expect(DocCTableFormat.check(source) == [.init(line: 1, severity: .error, problem: .tabInValue(column: 1))])
        #expect(try DocCTableFormat.format(source) == source)
    }

    /// Once for a cell, however many tabs it has.
    @Test func eachCellWithATabInAValueIsReported() throws {
        let source = "| a   | b   |\n| --- | --- |\n| [x](<p\tq\tr>) | [y](<p\tq>) |\n"
        #expect(
            DocCTableFormat.check(source) == [
                .init(line: 3, severity: .error, problem: .tabInValue(column: 1)),
                .init(line: 3, severity: .error, problem: .tabInValue(column: 2)),
            ])
    }

    /// Tables that have a tab in a value are left alone and reported each on its own lines, and the others are formatted.
    @Test func eachTableIsJudgedOnItsOwn() throws {
        let bad = "| a | b |\n| - | - |\n| x | [y](<p\tq>) |\n"
        let fine = "| a | b |\n| - | - |\n| x\ty | [y](p \"t&#9;u\") |\n"
        let fineFormatted = "| a   | b               |\n| --- | --------------- |\n| x y | [y](p \"t&#9;u\") |\n"
        let ignored = "<!-- docc-table-ignore -->\n| a | b |\n| - | - |\n| x | [y](<p\tq>) |\n"
        let source = [bad, fine, bad, ignored, fine, bad].joined(separator: "\n")
        #expect(
            DocCTableFormat.check(source).map { [$0.line, $0.problem == .tabInValue(column: 2) ? 1 : 0] }
                == [[3, 1], [11, 1], [24, 1]])
        let expected = [bad, fineFormatted, bad, ignored, fineFormatted, bad].joined(separator: "\n")
        #expect(try DocCTableFormat.format(source) == expected)
    }

    /// One cell with a value that has a tab, among cells that have none.
    @Test func onlyTheCellWithATabInAValueIsReported() throws {
        let source =
            "[r]: <p\tq>\n\n| x\ty [x][r] | b |\n| - | - |\n| x\ty [x](p \"t&#9;u\") | [y](<p\tq>) |\n"
        #expect(
            DocCTableFormat.check(source) == [.init(line: 5, severity: .error, problem: .tabInValue(column: 2))])
        #expect(try DocCTableFormat.format(source) == source)
    }

    /// A tab in the cell does not hide a tab in a value that is also there.
    @Test(arguments: [
        "| a | b |\n| - | - |\n| x | x\ty [x](<p\tq>) [y](p \"t&#9;u\") |\n",
        "[r]: <p\tq>\n\n| a | b |\n| - | - |\n| x | x\ty [x](<p\tq>) [y][r] |\n",
        "| a | b |\n| - | - |\n| x | [x](p \"a\tb&#9;c\") |\n",
        "| a | b |\n| - | - |\n| x | x\ty <i title=\"a\tb\"> [y](p \"t&#9;u\") |\n",
    ])
    func aTabInTheCellAndInAValueIsAnError(source: String) throws {
        #expect(DocCTableFormat.check(source).map(\.problem) == [.tabInValue(column: 2)])
        #expect(try DocCTableFormat.format(source) == source)
    }

    /// Without this, a formatter that leaves every table alone would pass.
    @Test func otherTablesAreStillFormatted() throws {
        let source = "| a | b |\n| - | - |\n| [x](<p\tq>) | y |\n\n| c | d |\n| - | - |\n| 1\t| 2 |\n"
        let expected = "| a | b |\n| - | - |\n| [x](<p\tq>) | y |\n\n| c   | d   |\n| --- | --- |\n| 1   | 2   |\n"
        #expect(try DocCTableFormat.format(source) == expected)
    }

    /// Tabs elsewhere in a cell are meant to become spaces.
    @Test(arguments: [
        "| a | b |\n| - | - |\n| `x\ty` | y |\n",
        "| a | b |\n| - | - |\n| x\ty | <i\ttitle=\"p q\">x</i> |\n",
        "| a | b |\n| - | - |\n| [x\ty](p) | <!-- a\tb --> |\n",
        "| a | b |\n| - | - |\n| x\ty | <!-- c=\"a\tb\" --> |\n",
        "| a | b |\n| - | - |\n| x | <?pi a=\"x\ty\"?> |\n",
        "| a | b |\n| - | - |\n| x | <!DECL a=\"x\ty\"> |\n",
        // The tab is in the value only as `&#9;`, which turns into a tab in the parsed title.
        "| a | b |\n| - | - |\n| x\ty | [x](p \"t&#9;u\") |\n",
        // The tab is in a reference definition, not in the cell.
        "[r]: <p\tq>\n\n| a | b |\n| - | - |\n| x\ty | [x][r] |\n",
        "| x\ty [x](p \"t&#9;u\") | b |\n| - | - |\n| 1 | 2 |\n",
        "| a | b |\n| - | - |\n| x | x\ty <i title=\"a&#9;b\"> |\n",
        // The tab is in the text of a link whose destination is defined elsewhere.
        "[r]: <p\tq>\n\n| a | b |\n| - | - |\n| x | [a\tb][r] |\n",
        // Two cells with a tab of their own, and neither has one in a value.
        "[r]: <p\tq>\n\n| x\ty [x][r] | b |\n| - | - |\n| x\ty [x](p \"t&#9;u\") | 2 |\n",
        // A real tab in the cell and a tab in a value that is not from the cell, in the same cell.
        "| a | b |\n| - | - |\n| x | x\ty [x](p \"t&#9;u\") |\n",
        "[r]: <p\tq>\n\n| a | b |\n| - | - |\n| x | x\ty [x][r] |\n",
        "> [r]: <p\tq>\n>\n> | a | b |\n> | - | - |\n> | x | x\ty [x][r] |\n",
        "- | a | b |\n  | - | - |\n  | x | x\ty ![i](p \"t&#9;u\") |\n",
    ])
    func otherTabsAreNotReportedAndAreExpanded(source: String) throws {
        #expect(DocCTableFormat.check(source) == [])
        // The tab of a reference definition outside the table stays.
        let formatted = try DocCTableFormat.format(source)
        let tableLines = formatted.split(separator: "\n").filter {
            $0.contains("| a") || $0.contains("| x") || $0.contains("| -")
        }
        #expect(!tableLines.isEmpty && !tableLines.contains { $0.contains("\t") })
        if source.contains("[r]:") { #expect(formatted.contains("[r]: <p\tq>")) }
    }

    /// The `|`-only line right below the table is an error, and the one inside the block below it is not.
    @Test(arguments: [
        ("| a |\n| - |\n| 1 |\n|\n~~~ a|b\n|\n~~~\n", 4),
        ("| a |\n| - |\n| 1 |\n|\n<div>\n|\n</div>\n", 4),
        ("> | a |\n> | - |\n> |\n> ~~~ a|b\n> |\n> ~~~\n", 3),
        ("> | a |\n> | - |\n> |\n> <div>\n> |\n> </div>\n", 3),
        ("| a |\n| - |\n| 1 |\n|\n# h|\n|\n", 4),
        ("| a |\n| - |\n| 1 |\n|\n- x|\n|\n", 4),
        ("@A {\n  | a |\n  | - |\n  | 1 |\n  |\n  ~~~\n  |\n  ~~~\n}\n", 5),
        ("- | a |\n  | - |\n  |\n  ~~~ a|b\n  |\n  ~~~\n", 3),
        ("- | a |\n  | - |\n  |\n  <div>\n  |\n  </div>\n", 3),
    ])
    func aBlockBelowEndsTheSearch(source: String, line: Int) {
        let errors = DocCTableFormat.check(source).filter { $0.problem == .pipeOnlyLine }
        #expect(errors.map(\.line) == [line])
    }

    /// The rows after the first `|`-only line are still searched, up to the end of the paragraph.
    @Test func theParagraphIsStillSearched() {
        let source = "| a |\n| - |\n|\n| 2 |\n|\n~~~\n|\n~~~\n"
        #expect(DocCTableFormat.check(source).map(\.line) == [3, 5])
    }
}

extension ValueTabTests {
    /// A line indented as code is no paragraph, but it is still an error right below the table.
    @Test func aLineIndentedAsCodeBelowTheTableIsStillAnError() {
        let source = "| a |\n| - |\n| 1 |\n      |\n"
        #expect(DocCTableFormat.check(source).map(\.line) == [4])
    }

    /// The paragraph above the second table has no range, so the search goes on to the table.
    @Test func theSearchGoesOnToTheNextTable() {
        let source = "| a |\n| - |\n|\n| 2 |\n|\n| b |\n| - |\n"
        #expect(DocCTableFormat.check(source).map(\.line) == [3, 5])
    }
}
