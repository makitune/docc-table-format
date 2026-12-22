import Testing

@testable import DocCTableFormat

/// Tabs in values that spaces would change, and `|`-only lines below a table inside other blocks.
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
    ]

    @Test(arguments: values)
    func aTabInAValueIsAnErrorAndStaysAsItIs(source: String, column: Int) throws {
        #expect(
            DocCTableFormat.check(source) == [.init(line: 3, severity: .error, problem: .tabInValue(column: column))])
        #expect(try DocCTableFormat.format(source) == source)
    }

    @Test func aTabInTheHeaderIsReportedOnTheHeaderLine() {
        let source = "| [x](<p\tq>) | b   |\n| --- | --- |\n| x | y |\n"
        #expect(DocCTableFormat.check(source) == [.init(line: 1, severity: .error, problem: .tabInValue(column: 1))])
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
    ])
    func otherTabsAreNotReportedAndAreExpanded(source: String) throws {
        #expect(DocCTableFormat.check(source) == [])
        #expect(!(try DocCTableFormat.format(source)).contains("\t"))
    }

    /// The `|`-only line right below the table is an error, and the one inside the block below it is not.
    @Test(arguments: [
        ("| a |\n| - |\n| 1 |\n|\n~~~ a|b\n|\n~~~\n", 4),
        ("| a |\n| - |\n| 1 |\n|\n<div>\n|\n</div>\n", 4),
        ("> | a |\n> | - |\n> |\n> ~~~ a|b\n> |\n> ~~~\n", 3),
        ("> | a |\n> | - |\n> |\n> <div>\n> |\n> </div>\n", 3),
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
