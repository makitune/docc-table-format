import Markdown
import Testing

@testable import DocCTableFormat

/// Article: Lint-Rules.md「検査: 誤りの重さと見出し」から「検査: パイプだけの行」まで、Problems.md
@Suite struct TableCheckTests {
    typealias Problem = DocCTableFormat.Diagnostic.Problem

    /// Documents, each with the line and problem of every error that `check` should find, in line order.
    static let documents: [(source: String, errors: [(line: Int, problem: Problem)])] = [
        // Header and delimiter rows with different numbers of cells make a paragraph, not a table.
        ("| a | b |\n| - |\n| 1 | 2 |\n", [(1, .headerDelimiterCellCount(header: 2, delimiter: 1))]),
        ("| a |\n| - | - |\n", [(1, .headerDelimiterCellCount(header: 1, delimiter: 2))]),
        ("intro\n| a | b |\n|:-|-:|-|\n", [(2, .headerDelimiterCellCount(header: 2, delimiter: 3))]),
        ("a | b\n--- | --- | ---\n", [(1, .headerDelimiterCellCount(header: 2, delimiter: 3))]),
        // `||` and `^` count as cells, and an escaped pipe does not split.
        ("| a || b |\n| - | - |\n", [(1, .headerDelimiterCellCount(header: 3, delimiter: 2))]),
        ("| a \\| b |\n| - | - |\n", [(1, .headerDelimiterCellCount(header: 1, delimiter: 2))]),
        // In block directives, without the indentation.
        ("@A {\n  | a | b |\n  | - |\n}\n", [(2, .headerDelimiterCellCount(header: 2, delimiter: 1))]),
        (
            "@A {\n  @B {\n    text\n\n\t| a | b |\n\t| - |\n  }\n}\n",
            [(5, .headerDelimiterCellCount(header: 2, delimiter: 1))]
        ),
        // In block quotes and lists, without their markers: a header with the bullet or checkbox would have more cells.
        ("> | a | b |\n> | - |\n", [(1, .headerDelimiterCellCount(header: 2, delimiter: 1))]),
        (">intro\n>| a | b |\n>  | - |\n", [(2, .headerDelimiterCellCount(header: 2, delimiter: 1))]),
        ("- | a | b |\n  | - |\n", [(1, .headerDelimiterCellCount(header: 2, delimiter: 1))]),
        ("1. [ ] | a | b |\n   | - |\n", [(1, .headerDelimiterCellCount(header: 2, delimiter: 1))]),
        ("- item\n\n  > | a |\n  > | - | - |\n", [(3, .headerDelimiterCellCount(header: 1, delimiter: 2))]),
        ("> - | a | b |\n>   | - |\n", [(1, .headerDelimiterCellCount(header: 2, delimiter: 1))]),
        // A header without its `>` on a lazy continuation line.
        ("> text\n| a | b |\n> | - |\n", [(2, .headerDelimiterCellCount(header: 2, delimiter: 1))]),
        // A setext underline turns the paragraph into a heading.
        ("| a | b |\n| - |\n---\n", [(1, .headerDelimiterCellCount(header: 2, delimiter: 1))]),
        ("intro\n| a | b |\n| - |\n===\n", [(2, .headerDelimiterCellCount(header: 2, delimiter: 1))]),
        // swift-cmark tries only the first delimiter row of a paragraph.
        ("| a | b |\n| - |\n| - | - |\n", [(1, .headerDelimiterCellCount(header: 2, delimiter: 1))]),
        ("| a | b |\n| - |\n| c |\n| - | - |\n", [(1, .headerDelimiterCellCount(header: 2, delimiter: 1))]),
        // A line indented as code is not tried, so the next one is.
        ("| a |\n    | - | - |\n| - |\n", [(2, .headerDelimiterCellCount(header: 2, delimiter: 1))]),
        // In a block directive, indentation counts from the directive's first line of content.
        (
            "@A {\n    x\n\n  | a | b |\n      | - |\n}\n",
            [(4, .headerDelimiterCellCount(header: 2, delimiter: 1))]
        ),
        // Several paragraphs, where the first of them has lines below its delimiter row.
        // `<b>` cannot interrupt a paragraph, but below a table it would hide the start of the code block.
        (
            "| a | b |\n| - |\n<b>\n```\n\n```\n\n| c |\n| - | - |\n",
            [
                (1, .headerDelimiterCellCount(header: 2, delimiter: 1)),
                (8, .headerDelimiterCellCount(header: 1, delimiter: 2)),
            ]
        ),
        // A lazy continuation line below a delimiter row in a block quote does not end the quote.
        (
            "> - | a | b |\n>   | - |\nlazy\n>\n>       | c | d |\n>       | - |\n>\n>   | e |\n>   | - | - |\n",
            [
                (1, .headerDelimiterCellCount(header: 2, delimiter: 1)),
                (8, .headerDelimiterCellCount(header: 1, delimiter: 2)),
            ]
        ),
        // Right below a setext heading, also in a block quote.
        (
            "| a | b |\n| - |\n===\n| c |\n| - | - |\n",
            [
                (1, .headerDelimiterCellCount(header: 2, delimiter: 1)),
                (4, .headerDelimiterCellCount(header: 1, delimiter: 2)),
            ]
        ),
        (
            "> | a | b |\n> | - |\n> ===\n> | c |\n> | - | - |\n",
            [
                (1, .headerDelimiterCellCount(header: 2, delimiter: 1)),
                (4, .headerDelimiterCellCount(header: 1, delimiter: 2)),
            ]
        ),
        // swift-markdown takes the indented backticks for a fence, so `@A(` below is text.
        // As a directive, it would take the lines below as its arguments.
        (
            "| a | b |\n| - |\n    ```\n\n@A(\n| c |\n| - | - |\n",
            [
                (1, .headerDelimiterCellCount(header: 2, delimiter: 1)),
                (6, .headerDelimiterCellCount(header: 1, delimiter: 2)),
            ]
        ),
        // The same with text above the header, and with a header that is text because of an unclosed fence above.
        (
            "text\n| a | b |\n| - |\n    ```\n\n@A(\n| c |\n| - | - |\n",
            [
                (2, .headerDelimiterCellCount(header: 2, delimiter: 1)),
                (7, .headerDelimiterCellCount(header: 1, delimiter: 2)),
            ]
        ),
        (
            "        ```\n- x\n  @A {\n  | - | - |\n    ```a`b\n",
            [(3, .headerDelimiterCellCount(header: 1, delimiter: 2))]
        ),
        (
            "@A {\nx\n\n        ```\n- y\n  }\n  | - | - |\n    ```a`b\n",
            [(6, .headerDelimiterCellCount(header: 1, delimiter: 2))]
        ),
        // The other kind of fence.
        (
            "| a | b |\n| - |\n    ~~~\n\n@A(\n| c |\n| - | - |\n",
            [
                (1, .headerDelimiterCellCount(header: 2, delimiter: 1)),
                (6, .headerDelimiterCellCount(header: 1, delimiter: 2)),
            ]
        ),
        // A paragraph whose first delimiter row is not tried, between others.
        (
            "| a | b |\n| - |\n\n| c |\n    | - | - |\n| - |\ntext\n\n| d |\n| - | - |\n",
            [
                (1, .headerDelimiterCellCount(header: 2, delimiter: 1)),
                (5, .headerDelimiterCellCount(header: 2, delimiter: 1)),
                (9, .headerDelimiterCellCount(header: 1, delimiter: 2)),
            ]
        ),
        // Line terminators other than LF, no final line terminator and a byte order mark.
        ("\u{FEFF}| a | b |\r\n| - |\r\n", [(1, .headerDelimiterCellCount(header: 2, delimiter: 1))]),
        ("x\r\r| a | b |\r| - |", [(3, .headerDelimiterCellCount(header: 2, delimiter: 1))]),
        // After a table, a new paragraph.
        (
            "| a |\n| - |\n\n| a | b |\n| - |\n",
            [(4, .headerDelimiterCellCount(header: 2, delimiter: 1))]
        ),

        // A line with only `|` ends the table, in the middle of the body or after it.
        ("| a | b |\n| - | - |\n| 1 | 2 |\n|\n| 3 | 4 |\n", [(4, .pipeOnlyLine)]),
        ("| a | b |\n| - | - |\n| 1 | 2 |\n|\n", [(4, .pipeOnlyLine)]),
        ("| a | b |\n| - | - |\n| 1 | 2 |\n|", [(4, .pipeOnlyLine)]),
        // Right below the delimiter row.
        ("| a |\n| - |\n|\n| 1 |\n", [(3, .pipeOnlyLine)]),
        // With white space, indented as code, after a byte order mark and CRLF, and in a block directive.
        ("| a |\n| - |\n| 1 |\n| \t \n", [(4, .pipeOnlyLine)]),
        ("| a |\n| - |\n| 1 |\n     |\n", [(4, .pipeOnlyLine)]),
        ("\u{FEFF}| a |\r\n| - |\r\n|\r\n", [(3, .pipeOnlyLine)]),
        ("@A {\n  | a |\n  | - |\n  | 1 |\n  |\n}\n", [(5, .pipeOnlyLine)]),
        // Each one among the rows below the table, which are no longer part of it.
        (
            "| a | b |\n| - | - |\n| 1 | 2 |\n|\n| 3 | 4 |\n|\n|\n5 | 6\n|\n",
            [(4, .pipeOnlyLine), (6, .pipeOnlyLine), (7, .pipeOnlyLine), (9, .pipeOnlyLine)]
        ),
        // Once, also when the rows below make another table.
        (
            "| a |\n| - |\n|\n| b |\n| - |\n| 1 |\n|\n",
            [(3, .pipeOnlyLine), (7, .pipeOnlyLine)]
        ),

        // In block quotes and lists, without their markers.
        ("> | a |\n> | - |\n> |\n> | 1 |\n", [(3, .pipeOnlyLine)]),
        ("- > | a |\n  > | - |\n  > |\n", [(3, .pipeOnlyLine)]),
        // A line below the table out of its quote or list item, without the markers.
        ("> | a |\n> | - |\n|\n", [(3, .pipeOnlyLine)]),
        ("- | a |\n  | - |\n|\n", [(3, .pipeOnlyLine)]),

        // The rows below the table end at a line without a pipe.
        ("| a |\n| - |\n|\n\n|\n", [(3, .pipeOnlyLine)]),

        // Cells with only full width spaces are empty, in the header and in the first column of the body.
        ("| a | \u{3000} |\n| - | - |\n", [(1, .emptyHeaderCell(column: 2))]),
        ("| \u{3000} | b |\n| - | - |\n", [(1, .emptyHeaderCell(column: 1))]),
        ("| a | b |\n| - | - |\n| \u{3000} | 2 |\n", [(3, .columnSpanInFirstColumn)]),
        ("| a | b |\n| - | - |\n|   | 2 |\n", [(3, .columnSpanInFirstColumn)]),
        ("| a | b |\n| - | - |\n| \u{3000} \u{3000} | 2 |\n", [(3, .columnSpanInFirstColumn)]),

        // In an indented table, a row on a line shorter than the indentation has no source range.
        ("  | a | b |\n  | - | - |\n1\n", [(3, .bodyCellCount(header: 2, cells: 1))]),
        (
            "  | a | b |\n  | - | - |\n1\n2\n  | 3 | 4 |\n",
            [(3, .bodyCellCount(header: 2, cells: 1)), (4, .bodyCellCount(header: 2, cells: 1))]
        ),
        (
            "@A {\n    | a | b |\n    | - | - |\n  1\n}\n",
            [(4, .bodyCellCount(header: 2, cells: 1))]
        ),
        ("  | a |\n  | - |\n1\n|\n", [(4, .pipeOnlyLine)]),

        // Empty header cells, except those that a column span covers.
        ("| a | |\n| - | - |\n", [(1, .emptyHeaderCell(column: 2))]),
        ("|  | b |\n| - | - |\n", [(1, .emptyHeaderCell(column: 1))]),
        ("| a ||\n| - | - |\n", []),
        ("| a ||| b |\n| - | - | - | - |\n", []),
        // `||` in the first column of the header leaves its first cell empty.
        ("|| a |\n| - | - |\n", [(1, .emptyHeaderCell(column: 1))]),
        ("||| a |\n| - | - | - |\n", [(1, .emptyHeaderCell(column: 1))]),
        // `^` in the header.
        ("| a | ^ |\n| - | - |\n", [(1, .rowSpanInHeader(column: 2))]),
        ("| a | \\^ |\n| - | - |\n", []),

        // Body rows with more or fewer cells than the header.
        ("| a | b |\n| - | - |\n| 1 | 2 | 3 |\n", [(3, .bodyCellCount(header: 2, cells: 3))]),
        ("| a | b |\n| - | - |\n| 1 |\n", [(3, .bodyCellCount(header: 2, cells: 1))]),
        ("| a | b |\n| - | - |\n| 1 || 3 |\n", [(3, .bodyCellCount(header: 2, cells: 3))]),
        ("| a | b |\n| - | - |\ntail\n", [(3, .bodyCellCount(header: 2, cells: 1))]),
        // `||`, `^` and an escaped pipe in a body row.
        ("| a | b | c |\n| - | - | - |\n| 1 || 3 |\n| ^ || 3 |\n| x \\| y | 2 | 3 |\n", []),
        ("| a | b |\n| - | - |\n| 1 \\| 2 |\n", [(3, .bodyCellCount(header: 2, cells: 1))]),

        // `||` in the first column of the body.
        ("| a | b |\n| - | - |\n|| 2 |\n", [(3, .columnSpanInFirstColumn)]),
        ("| a | b |\n| - | - |\n| 1 ||\n", []),
        ("| a | b |\n| - | - |\n|| x |\n| ^ | y |\n", [(3, .columnSpanInFirstColumn)]),

        // `^` in the first body row.
        ("| a | b |\n| - | - |\n| 1 | ^ |\n", [(3, .rowSpanInFirstBodyRow(column: 2))]),
        ("| a | b |\n| - | - |\n| 1 | \\^ |\n| ^ | 2 |\n", []),

        // `^` below the middle of a column span.
        (
            "| a | b | c |\n| - | - | - |\n| big || 3 |\n| 1 | ^ | 3 |\n",
            [
                (
                    4,
                    .rowSpanInsideColumnSpan(
                        .init(
                            column: 2, width: 1, spanColumn: 1, spanWidth: 2, extendedLine: 3, emptyCell: false,
                            nextJoined: false))
                )
            ]
        ),
        (
            "| a | b | c |\n| - | - | - |\n| big || 3 |\n| ^ || 3 |\n| 1 | ^ | 3 |\n",
            [
                (
                    5,
                    .rowSpanInsideColumnSpan(
                        .init(
                            column: 2, width: 1, spanColumn: 1, spanWidth: 2, extendedLine: 3, emptyCell: false,
                            nextJoined: false))
                )
            ]
        ),
        // Only `\n`, `\r\n` and `\r` end a line of the file, also for the line of the span.
        (
            "one\u{2028}two\n\n| a | b |\n| - | - |\n| big ||\n| 1 | ^ |\n",
            [
                (
                    6,
                    .rowSpanInsideColumnSpan(
                        .init(
                            column: 2, width: 1, spanColumn: 1, spanWidth: 2, extendedLine: 5, emptyCell: false,
                            nextJoined: false))
                )
            ]
        ),
        // Below `^ ||` over two cells, the cell to change is in that line.
        (
            "| a | b |\n| - | - |\n| 1 | 2 |\n| ^ ||\n| 1 | ^ |\n",
            [
                (4, .rowSpanWidth(.init(column: 1, width: 2, extendedWidth: 1, extendedLine: 3, emptyCell: false))),
                (
                    5,
                    .rowSpanInsideColumnSpan(
                        .init(
                            column: 2, width: 1, spanColumn: 1, spanWidth: 2, extendedLine: 4, emptyCell: false,
                            nextJoined: false))
                ),
            ]
        ),
        ("| a | b | c |\n| - | - | - |\n| big || 3 |\n| 1 | \\^ | 3 |\n", []),

        // A span that does not start in the first column, and a `^` wider than what is left of the span.
        (
            "| a | b | c |\n| - | - | - |\n| 1 | big ||\n| 1 | 2 | ^ |\n",
            [
                (
                    4,
                    .rowSpanInsideColumnSpan(
                        .init(
                            column: 3, width: 1, spanColumn: 2, spanWidth: 2, extendedLine: 3,
                            emptyCell: false, nextJoined: false))
                )
            ]
        ),
        (
            "| a | b | c |\n| - | - | - |\n| big || 3 |\n| 1 | ^ ||\n",
            [
                (
                    4,
                    .rowSpanInsideColumnSpan(
                        .init(
                            column: 2, width: 2, spanColumn: 1, spanWidth: 2, extendedLine: 3,
                            emptyCell: false, nextJoined: true))
                )
            ]
        ),
        // A `||` or an empty cell right after the span would join a `^` as wide as the span.
        (
            "| a | b | c | d |\n| - | - | - | - |\n| big ||| 4 |\n| 1 | ^ | x ||\n",
            [
                (
                    4,
                    .rowSpanInsideColumnSpan(
                        .init(
                            column: 2, width: 1, spanColumn: 1, spanWidth: 3, extendedLine: 3, emptyCell: false,
                            nextJoined: true))
                )
            ]
        ),
        // The cell with the text is named although the `^` line between is wider than it.
        (
            "| a | b | c |\n| - | - | - |\n| big || 3 |\n| ^ |||\n| 1 | ^ | 3 |\n",
            [
                (4, .rowSpanWidth(.init(column: 1, width: 3, extendedWidth: 2, extendedLine: 3, emptyCell: false))),
                (
                    5,
                    .rowSpanInsideColumnSpan(
                        .init(
                            column: 2, width: 1, spanColumn: 1, spanWidth: 2, extendedLine: 3,
                            emptyCell: false, nextJoined: false))
                ),
            ]
        ),
        // `^` spanning a different number of columns than the cell above.
        (
            "| a | b | c |\n| - | - | - |\n| big || 3 |\n| ^ | 2 | 3 |\n",
            [(4, .rowSpanWidth(.init(column: 1, width: 1, extendedWidth: 2, extendedLine: 3, emptyCell: false)))]
        ),
        (
            "| a | b | c |\n| - | - | - |\n| 1 | 2 | 3 |\n| ^ || 3 |\n",
            [(4, .rowSpanWidth(.init(column: 1, width: 2, extendedWidth: 1, extendedLine: 3, emptyCell: false)))]
        ),
        (
            "| a | b | c |\n| - | - | - |\n| 1 | big || \n| 1 | ^ | 3 |\n",
            [(4, .rowSpanWidth(.init(column: 2, width: 1, extendedWidth: 2, extendedLine: 3, emptyCell: false)))]
        ),
        // A span made wider by `||`.
        (
            "| a | b | c |\n| - | - | - |\n| 色 || 赤 |\n| ^ | 1 ||\n",
            [(4, .rowSpanWidth(.init(column: 1, width: 1, extendedWidth: 2, extendedLine: 3, emptyCell: false)))]
        ),
        // Only `\n`, `\r\n` and `\r` end a line of the file, also for the line of the extended cell.
        (
            "one\u{2028}two\n\n| a | b |\n| - | - |\n| 1 ||\n| ^ | 2 |\n",
            [(6, .rowSpanWidth(.init(column: 1, width: 1, extendedWidth: 2, extendedLine: 5, emptyCell: false)))]
        ),
        // Chained `^` and a `^` below a narrower `^`.
        ("| a | b | c |\n| - | - | - |\n| big || 3 |\n| ^ || 3 |\n| ^ || 3 |\n", []),
        (
            "| a | b | c |\n| - | - | - |\n| big || 3 |\n| ^ || 3 |\n| ^ | 2 | 3 |\n",
            [(5, .rowSpanWidth(.init(column: 1, width: 1, extendedWidth: 2, extendedLine: 3, emptyCell: false)))]
        ),
        ("| a | b |\n| - | - |\n| 1 | 2 |\n| ^ | ^ |\n", []),
        // A `^` extends the nearest cell above, not the one of an earlier span, also below the first body row.
        (
            "| a | b | c |\n| - | - | - |\n| 1 | 2 | 3 |\n| big || 3 |\n| ^ || 3 |\n| ^ | 2 | 3 |\n",
            [(6, .rowSpanWidth(.init(column: 1, width: 1, extendedWidth: 2, extendedLine: 4, emptyCell: false)))]
        ),
        (
            "| a | b | c |\n| - | - | - |\n| big || 3 |\n| ^ || 3 |\n| 1 | 2 | 3 |\n| ^ | 2 | 3 |\n| ^ | 2 | 3 |\n",
            []
        ),
        // A row without the column ends the span there.
        ("| a | b |\n| - | - |\n| big ||\n| 1 |\n| 2 | ^ |\n", [(4, .bodyCellCount(header: 2, cells: 1))]),
        // A `^` below a `^` is checked against the cell that both extend.
        (
            "| a | b | c |\n| - | - | - |\n| big || 3 |\n| ^ | 2 | 3 |\n| ^ | 2 | 3 |\n",
            [
                (4, .rowSpanWidth(.init(column: 1, width: 1, extendedWidth: 2, extendedLine: 3, emptyCell: false))),
                (5, .rowSpanWidth(.init(column: 1, width: 1, extendedWidth: 2, extendedLine: 3, emptyCell: false))),
            ]
        ),
        (
            "| a | b | c |\n| - | - | - |\n| big || 3 |\n| ^ | 2 | 3 |\n| ^ || 3 |\n",
            [(4, .rowSpanWidth(.init(column: 1, width: 1, extendedWidth: 2, extendedLine: 3, emptyCell: false)))]
        ),
        (
            "| a | b | c |\n| - | - | - |\n| 1 | 2 | 3 |\n| ^ || 3 |\n| ^ | 2 | 3 |\n",
            [(4, .rowSpanWidth(.init(column: 1, width: 2, extendedWidth: 1, extendedLine: 3, emptyCell: false)))]
        ),
        (
            "| a | b | c |\n| - | - | - |\n| big || 3 |\n| 1 | ^ | 3 |\n| 1 | ^ | 3 |\n",
            [
                (
                    4,
                    .rowSpanInsideColumnSpan(
                        .init(
                            column: 2, width: 1, spanColumn: 1, spanWidth: 2, extendedLine: 3, emptyCell: false,
                            nextJoined: false))
                ),
                (
                    5,
                    .rowSpanInsideColumnSpan(
                        .init(
                            column: 2, width: 1, spanColumn: 1, spanWidth: 2, extendedLine: 3, emptyCell: false,
                            nextJoined: false))
                ),
            ]
        ),
        // A `^` below a `^` of the first body row is part of the span already reported.
        ("| a | b |\n| - | - |\n| 1 | ^ |\n| 1 | ^ |\n", [(3, .rowSpanInFirstBodyRow(column: 2))]),
        // Spans over three columns.
        (
            "| a | b | c | d |\n| - | - | - | - |\n| big ||| 4 |\n| ^ || 4 |\n",
            [
                (4, .bodyCellCount(header: 4, cells: 3)),
                (4, .rowSpanWidth(.init(column: 1, width: 2, extendedWidth: 3, extendedLine: 3, emptyCell: false))),
            ]
        ),
        ("| a | b | c | d |\n| - | - | - | - |\n| big ||| 4 |\n| ^ ||| 4 |\n", []),
        (
            "| a | b | c | d |\n| - | - | - | - |\n| big ||| 4 |\n| 1 | 2 | ^ | 4 |\n",
            [
                (
                    4,
                    .rowSpanInsideColumnSpan(
                        .init(
                            column: 3, width: 1, spanColumn: 1, spanWidth: 3, extendedLine: 3, emptyCell: false,
                            nextJoined: false))
                )
            ]
        ),
        // Cells beyond the header's width are reported for their number only: a `^` there is no row span.
        ("| a | b |\n| - | - |\n| 1 | 2 | ^ |\n", [(3, .bodyCellCount(header: 2, cells: 3))]),
        // A `^` below a shorter row.
        ("| a | b |\n| - | - |\n| 1 |\n| 1 | ^ |\n", [(3, .bodyCellCount(header: 2, cells: 1))]),
        // A `||` there does not widen the cell on its left, though swift-markdown counts it in the colspan.
        ("| a | b |\n| - | - |\n| 1 | 2 ||\n| 1 | ^ |\n", [(3, .bodyCellCount(header: 2, cells: 3))]),
        ("| a | b |\n| - | - |\n| 1 | 2 |\n| 1 | ^ ||\n", [(4, .bodyCellCount(header: 2, cells: 3))]),
        ("| a | b |\n| - | - |\n| 1 |||\n| ^ ||\n", [(3, .bodyCellCount(header: 2, cells: 3))]),
        // The part of the span within the header's width still counts.
        (
            "| a | b |\n| - | - |\n| 1 |||\n| ^ | 2 |\n",
            [
                (3, .bodyCellCount(header: 2, cells: 3)),
                (4, .rowSpanWidth(.init(column: 1, width: 1, extendedWidth: 2, extendedLine: 3, emptyCell: false))),
            ]
        ),
        ("| a | b | c |\n| - | - | - |\n| \\^ || 3 |\n| 1 | 2 | 3 |\n", []),

        // A table with paragraph text right above it, and one in a block directive: lines count from the document.
        (
            "one\ntwo\n| a | |\n| - | - |\n| 1 |\n",
            [(3, .emptyHeaderCell(column: 2)), (5, .bodyCellCount(header: 2, cells: 1))]
        ),
        ("@A {\n  intro\n  | a | b |\n  | - | - |\n  | 1 | ^ |\n}\n", [(5, .rowSpanInFirstBodyRow(column: 2))]),
        // Tables in block quotes and lists, where a cell made of a marker would change the counts and the columns.
        ("> | a | b |\n> | - | - |\n> | ^ | 2 |\n", [(3, .rowSpanInFirstBodyRow(column: 1))]),
        ("- | a | b |\n  | - | - |\n  | 1 |\n", [(3, .bodyCellCount(header: 2, cells: 1))]),
        ("- [x] | a | b |\n  | - | - |\n  | 1 |\n", [(3, .bodyCellCount(header: 2, cells: 1))]),
        ("> - x\n>\n>   | a | b |\n>   | - | - |\n>   || 2 |\n", [(5, .columnSpanInFirstColumn)]),
        ("1. > | a | b |\n   > | - | - |\n   > | 1 | 2 | 3 |\n", [(3, .bodyCellCount(header: 2, cells: 3))]),
        // A line without a pipe ends the search below a table, unless the line right below is indented as code.
        ("| a |\n| - |\n|\ntext\n|\n", [(3, .pipeOnlyLine)]),
        ("| a |\n| - |\n      |\n| 2 |\n|\n", [(3, .pipeOnlyLine), (5, .pipeOnlyLine)]),
        // Several errors on one line keep their order, and errors from tables and paragraphs come in line order.
        (
            "| a | b |\n| - |\n\n|| ^ |\n| - | - |\n| ^ | 2 | 3 |\n",
            [
                (1, .headerDelimiterCellCount(header: 2, delimiter: 1)),
                (4, .emptyHeaderCell(column: 1)),
                (4, .rowSpanInHeader(column: 2)),
                (6, .bodyCellCount(header: 2, cells: 3)),
                (6, .rowSpanInFirstBodyRow(column: 1)),
            ]
        ),
    ]

    /// Documents with nothing to report.
    static let correct = [
        "",
        "no table\n",
        "| a | b |\n| :- | -: |\n| 1 | 2 |\n",
        "| a | b |\n|---|---|\n",
        "| 項目 | 説明 | 備考 |\n| --- | --- | --- |\n| big || small |\n| ^ || 日本語 |\n",
        // Cells that look blank in DocC but are written on purpose, and full width spaces around text.
        "| a | b |\n| - | - |\n| - | &nbsp; |\n",
        "| a | b |\n| - | - |\n| \u{3000}1 | 2\u{3000} |\n",
        "| \u{3000}a | - |\n| - | - |\n| &nbsp; | - |\n",
        // A line with only `|` that does not end a table.
        "|\n",
        "text\n\n|\n",
        "| a |\n| - |\n| 1 |\n\n|\n",
        "```\n| a |\n| - |\n|\n```\n",
        "| a |\n| - |\n```\n|\n```\n",
        // A quoted `|` right below a table that is not in the quote.
        "| a |\n| - |\n> |\n",
        // Pipes in paragraphs without a delimiter row.
        "a | b\nc | d | e\n",
        "| a | b |\n| c |\n",
        "text\n| a | b |\n| -x- |\n",
        // A delimiter row without a pipe makes a heading, or is not taken for a mistake.
        "| a | b |\n---\n",
        "| a | b |\n:-:\n",
        // swift-cmark does not take a line indented as code for a delimiter row.
        "| a | b |\n    | - |\n",
        " | a | b |\n    | - |\n",
        "   | a | b |\n   \t| - |\n",
        "@A {\n  | a | b |\n      | - |\n}\n",
        // Code blocks and HTML are not paragraphs.
        "```\n| a | b |\n| - |\n```\n",
        "<!--\n| a | b |\n| - |\n-->\n",
        // In a block quote, a line without `>` is a lazy continuation, which swift-cmark does not take for a delimiter
        // row.
        "> | a | b |\n| - |\n",
        // Tables in block quotes and lists.
        "> | a | b |\n> | - | - |\n> | 1 | 2 |\n",
        "- | a | b |\n  | - | - |\n  | 1 || \n",
    ]

    @Test(arguments: documents)
    func findsErrors(source: String, errors: [(line: Int, problem: Problem)]) {
        let diagnostics = DocCTableFormat.check(source)
        #expect(diagnostics.map(\.line) == errors.map(\.line))
        #expect(diagnostics.map(\.problem) == errors.map(\.problem))
        #expect(diagnostics.allSatisfy { $0.severity == .error })
    }

    /// Documents with empty body cells, each with all of its diagnostics.
    static let emptyBodyCells: [(source: String, diagnostics: [DocCTableFormat.Diagnostic])] = [
        // An empty cell, with or without spans in the table.
        (
            "| a | b |\n| - | - |\n| 1 | |\n",
            [.init(line: 3, severity: .warning, problem: .emptyBodyCell(column: 2))]
        ),
        (
            "| a | b | c |\n| - | - | - |\n| big | | 3 |\n| x || y |\n",
            [.init(line: 3, severity: .warning, problem: .emptyBodyCell(column: 2))]
        ),
        // A cell that holds a tab, and one after an escaped `^`.
        (
            "| a | b | c |\n| - | - | - |\n| 1 |\t| 3 |\n",
            [.init(line: 3, severity: .warning, problem: .emptyBodyCell(column: 2))]
        ),
        (
            "| a | b | c |\n| - | - | - |\n| \\^ | | 3 |\n",
            [.init(line: 3, severity: .warning, problem: .emptyBodyCell(column: 2))]
        ),
        // Each empty cell, also after a column span.
        (
            "| a | b | c |\n| - | - | - |\n| 1 | | |\n",
            [
                .init(line: 3, severity: .warning, problem: .emptyBodyCell(column: 2)),
                .init(line: 3, severity: .warning, problem: .emptyBodyCell(column: 3)),
            ]
        ),
        (
            "| a | b | c |\n| - | - | - |\n| 1 || |\n",
            [.init(line: 3, severity: .warning, problem: .emptyBodyCell(column: 3))]
        ),
        // An empty cell that spans the next column itself.
        (
            "| a | b | c |\n| - | - | - |\n| 1 | ||\n",
            [.init(line: 3, severity: .warning, problem: .emptyBodyCell(column: 2))]
        ),
        // For a `^`, an empty cell counts as `||`, so the width of the span has to match with it.
        (
            "| a | b |\n| - | - |\n| 1 | 2 |\n| ^ | |\n",
            [
                .init(
                    line: 4, severity: .error,
                    problem: .rowSpanWidth(
                        .init(column: 1, width: 2, extendedWidth: 1, extendedLine: 3, emptyCell: true))),
                .init(line: 4, severity: .warning, problem: .emptyBodyCell(column: 2)),
            ]
        ),
        (
            "| a | b | c |\n| - | - | - |\n| 1 || 3 |\n| ^ || |\n",
            [
                .init(
                    line: 4, severity: .error,
                    problem: .rowSpanWidth(
                        .init(column: 1, width: 3, extendedWidth: 2, extendedLine: 3, emptyCell: true))),
                .init(line: 4, severity: .warning, problem: .emptyBodyCell(column: 3)),
            ]
        ),
        (
            "| a | b | c |\n| - | - | - |\n| 1 || 3 |\n| ^ | | 4 |\n",
            [.init(line: 4, severity: .warning, problem: .emptyBodyCell(column: 2))]
        ),
        (
            "| a | b |\n| - | - |\n| 1 | |\n| ^ | 2 |\n",
            [
                .init(line: 3, severity: .warning, problem: .emptyBodyCell(column: 2)),
                .init(
                    line: 4, severity: .error,
                    problem: .rowSpanWidth(
                        .init(column: 1, width: 1, extendedWidth: 2, extendedLine: 3, emptyCell: true))),
            ]
        ),
        (
            "| a | b | c | d |\n| - | - | - | - |\n| big ||| 4 |\n| 1 | ^ | x |  |\n",
            [
                .init(
                    line: 4, severity: .error,
                    problem: .rowSpanInsideColumnSpan(
                        .init(
                            column: 2, width: 1, spanColumn: 1, spanWidth: 3, extendedLine: 3, emptyCell: false,
                            nextJoined: true))),
                .init(line: 4, severity: .warning, problem: .emptyBodyCell(column: 4)),
            ]
        ),
        (
            "| a | b |\n| - | - |\n| 1 | |\n| 1 | ^ |\n",
            [
                .init(line: 3, severity: .warning, problem: .emptyBodyCell(column: 2)),
                .init(
                    line: 4, severity: .error,
                    problem: .rowSpanInsideColumnSpan(
                        .init(
                            column: 2, width: 1, spanColumn: 1, spanWidth: 2, extendedLine: 3, emptyCell: true,
                            nextJoined: false))),
            ]
        ),
        (
            "| a | b |\n| - | - |\n| 1 ||\n| ^ | |\n",
            [.init(line: 4, severity: .warning, problem: .emptyBodyCell(column: 2))]
        ),
        (
            "| a | b | c |\n| - | - | - |\n| 色 |  | 赤 |\n| ^ | 1 |  |\n",
            [
                .init(line: 3, severity: .warning, problem: .emptyBodyCell(column: 2)),
                .init(
                    line: 4, severity: .error,
                    problem: .rowSpanWidth(
                        .init(column: 1, width: 1, extendedWidth: 2, extendedLine: 3, emptyCell: true))),
                .init(line: 4, severity: .warning, problem: .emptyBodyCell(column: 3)),
            ]
        ),
        // The span has a `||` and an empty cell, and the `^` is below the empty one.
        (
            "| a | b | c | d |\n| - | - | - | - |\n| 1 || | 4 |\n| 1 | 2 | ^ | 4 |\n",
            [
                .init(line: 3, severity: .warning, problem: .emptyBodyCell(column: 3)),
                .init(
                    line: 4, severity: .error,
                    problem: .rowSpanInsideColumnSpan(
                        .init(
                            column: 3, width: 1, spanColumn: 1, spanWidth: 3, extendedLine: 3, emptyCell: true,
                            nextJoined: false))),
            ]
        ),
        // A cell with only full width spaces is empty too.
        (
            "| a | b |\n| - | - |\n| 1 | \u{3000} |\n| ^ | 2 |\n",
            [
                .init(line: 3, severity: .warning, problem: .emptyBodyCell(column: 2)),
                .init(
                    line: 4, severity: .error,
                    problem: .rowSpanWidth(
                        .init(column: 1, width: 1, extendedWidth: 2, extendedLine: 3, emptyCell: true))),
            ]
        ),
        // An empty first cell is an error, also when it spans columns.
        (
            "| a | b |\n| - | - |\n| | 2 |\n",
            [.init(line: 3, severity: .error, problem: .columnSpanInFirstColumn)]
        ),
        (
            "| a | b | c |\n| - | - | - |\n| || 3 |\n",
            [.init(line: 3, severity: .error, problem: .columnSpanInFirstColumn)]
        ),
        (
            "| a | b |\n| - | - |\n| | |\n",
            [
                .init(line: 3, severity: .error, problem: .columnSpanInFirstColumn),
                .init(line: 3, severity: .warning, problem: .emptyBodyCell(column: 2)),
            ]
        ),
        (
            "| a | b |\n| - | - |\n| 1 | 2 |\n| | ^ |\n",
            [.init(line: 4, severity: .error, problem: .columnSpanInFirstColumn)]
        ),
        (
            "| a | b |\n| - | - |\n|| |\n",
            [
                .init(line: 3, severity: .error, problem: .columnSpanInFirstColumn),
                .init(line: 3, severity: .warning, problem: .emptyBodyCell(column: 2)),
            ]
        ),
        // After a `^` of the first body row.
        (
            "| a | b |\n| - | - |\n| ^ | |\n",
            [
                .init(line: 3, severity: .error, problem: .rowSpanInFirstBodyRow(column: 1)),
                .init(line: 3, severity: .warning, problem: .emptyBodyCell(column: 2)),
            ]
        ),
        // The only cell of a table and of a short row.
        (
            "| a |\n| - |\n| |\n",
            [.init(line: 3, severity: .error, problem: .columnSpanInFirstColumn)]
        ),
        (
            "| a | b |\n| - | - |\n| |\n",
            [
                .init(line: 3, severity: .error, problem: .bodyCellCount(header: 2, cells: 1)),
                .init(line: 3, severity: .error, problem: .columnSpanInFirstColumn),
            ]
        ),
        // A warning on an earlier line comes before an error.
        (
            "| a | b |\n| - | - |\n| 1 | |\n| | 2 |\n",
            [
                .init(line: 3, severity: .warning, problem: .emptyBodyCell(column: 2)),
                .init(line: 4, severity: .error, problem: .columnSpanInFirstColumn),
            ]
        ),
        // On one line, the errors come first.
        (
            "| a | b |\n| - | - |\n| | | 3 |\n",
            [
                .init(line: 3, severity: .error, problem: .bodyCellCount(header: 2, cells: 3)),
                .init(line: 3, severity: .error, problem: .columnSpanInFirstColumn),
                .init(line: 3, severity: .warning, problem: .emptyBodyCell(column: 2)),
            ]
        ),
        // Cells beyond the header's width are not in the table, and neither are the ones that a short row lacks.
        (
            "| a | b |\n| - | - |\n| 1 | 2 | |\n",
            [.init(line: 3, severity: .error, problem: .bodyCellCount(header: 2, cells: 3))]
        ),
        (
            "| a | b |\n| - | - |\n| 1 |\n",
            [.init(line: 3, severity: .error, problem: .bodyCellCount(header: 2, cells: 1))]
        ),
        // An empty header cell is an error without a warning, unlike the body cell below it.
        (
            "| a | |\n| - | - |\n| 1 | |\n",
            [
                .init(line: 1, severity: .error, problem: .emptyHeaderCell(column: 2)),
                .init(line: 3, severity: .warning, problem: .emptyBodyCell(column: 2)),
            ]
        ),
    ]

    /// `check` tries the delimiter rows of all paragraphs in one document, which must give the same result as trying
    /// each row alone in the document as it is.
    @Test(arguments: [1, 2, 3, 4] as [UInt64])
    func triesTheDelimiterRowsOfAllParagraphsAtOnce(seed: UInt64) {
        let lines = [
            "| a | b |\n| - |", "| a |\n| - | - |", "x|\n| - | - |", "| a | b |\n    | - |\n| - |", "| a |", "| - |",
            "| - | - |", "text", "===", "===", "---", "", "", "<b>", "```", "    ```", "```a`b", "@A {", "    @A {",
            "}",
            "2. x", "|",
        ]
        let markers = ["", "", "", "> ", "- ", "  ", "> - ", ">   "]
        // A linear congruential generator, for the same documents in every run.
        var state = seed
        func random(below count: Int) -> Int {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int((state >> 33) % UInt64(count))
        }
        var several = 0
        for _ in 0..<1000 {
            var marker = ""
            let source = (0..<random(below: 20) + 5).map { _ in
                if random(below: 4) == 0 { marker = markers[random(below: markers.count)] }
                return lines[random(below: lines.count)].split(separator: "\n", omittingEmptySubsequences: false)
                    .map { marker + $0 + "\n" }.joined()
            }.joined()
            let expected = DocCTableFormat.suspectParagraphs(in: .init(source)).flatMap(\.delimiterRows).filter { row in
                let changed =
                    source[..<row.content.startIndex] + "|" + String(repeating: " - |", count: row.headerCount)
                    + source[row.content.endIndex...]
                return Self.tables(in: Document(parsing: String(changed), options: .parseBlockDirectives)).contains {
                    DocCTableFormat.lineNumbers(of: $0).lowerBound + 1 == row.line
                }
            }
            let found = DocCTableFormat.check(source).filter {
                if case .headerDelimiterCellCount = $0.problem { true } else { false }
            }
            #expect(found.map(\.line) == expected.map { $0.line - 1 }, "\(source.debugDescription)")
            if found.count > 1 { several += 1 }
        }
        // Documents with one mistake at most would prove nothing.
        #expect(several > 100)
    }

    private static func tables(in markup: any Markup) -> [Markdown.Table] {
        (markup as? Markdown.Table).map { [$0] } ?? markup.children.flatMap { tables(in: $0) }
    }

    @Test(arguments: emptyBodyCells)
    func findsEmptyBodyCells(source: String, diagnostics: [DocCTableFormat.Diagnostic]) {
        #expect(DocCTableFormat.check(source) == diagnostics)
    }

    @Test(arguments: correct)
    func findsNothingInCorrectTables(source: String) {
        #expect(DocCTableFormat.check(source) == [])
    }

    /// swift-markdown also starts a new line at the characters that Markdown does not end a line at.
    @Test(arguments: ["\u{0B}", "\u{0C}", "\u{85}", "\u{2028}", "\u{2029}"])
    func countsOnlyLineEndingsOfMarkdown(separator: String) {
        let above = "a\(separator)b\r\nc\rd\n\n"
        func lines(_ table: String) -> [Int] { DocCTableFormat.check(above + table).map(\.line) }
        #expect(lines("| a | b |\n|---|---|\n| ^ |   |\n") == [7, 7])
        #expect(lines("| a | b |\n|---|\n") == [5])
        #expect(lines("| a | b |\n|---|---|\n| 1 | 2 |\n|\n") == [8])
    }

    /// The paragraph comes first in the file, but tables are checked before paragraphs.
    @Test func keepsTheOrderOfMistakesOnOneLineOfTheFile() {
        let diagnostics = DocCTableFormat.check("| a | b |\u{2028}|-|\u{2028}\u{2028}| a |  |\n|-|-|\n")
        #expect(
            diagnostics == [
                .init(line: 1, severity: .error, problem: .headerDelimiterCellCount(header: 2, delimiter: 1)),
                .init(line: 1, severity: .error, problem: .emptyHeaderCell(column: 2)),
            ])
    }

    /// swift-markdown makes no table of the lines that `check` reports as a header and delimiter row that disagree,
    /// or as a line that ends a table.
    @Test(arguments: documents)
    func reportsOnlyLinesThatAreNotTables(source: String, errors: [(line: Int, problem: Problem)]) {
        let document = Document(parsing: source, options: .parseBlockDirectives)
        let lines = Self.tables(in: document).compactMap(\.range).map { $0.lowerBound.line...$0.upperBound.line }
        for error in errors {
            switch error.problem {
            case .headerDelimiterCellCount:
                #expect(!lines.contains { $0.contains(error.line) || $0.contains(error.line + 1) })
            case .pipeOnlyLine:
                // The range of a table may start at the paragraph right above it, so only the lines after its start
                // are rows.
                #expect(!lines.contains { $0.dropFirst().contains(error.line) })
            default:
                break
            }
        }
    }

    @Test(arguments: [
        (
            Problem.headerDelimiterCellCount(header: 1, delimiter: 2),
            "The header row has 1 cell but the delimiter row has 2, so this is not a table."
        ),
        (
            .headerDelimiterCellCount(header: 2, delimiter: 1),
            "The header row has 2 cells but the delimiter row has 1, so this is not a table."
        ),
        (.emptyHeaderCell(column: 2), "Header cell 2 is empty."),
        (.rowSpanInHeader(column: 1), "Header cell 1 is `^`, which has nothing above it to span."),
        (
            .pipeOnlyLine,
            "A line with only `|` is not a row: it ends the table, so it and the lines below it are not part of it."
        ),
        (.bodyCellCount(header: 2, cells: 1), "This row has 1 cell but the header has 2."),
        (.bodyCellCount(header: 1, cells: 3), "This row has 3 cells but the header has 1."),
        (
            .columnSpanInFirstColumn,
            "The first cell of this row is empty and has no cell on its left to join. Write something in it, such as `-`."
        ),
        (.rowSpanInFirstBodyRow(column: 2), "Cell 2 of the first body row is `^`, which would span into the header."),
        (
            .rowSpanInsideColumnSpan(
                .init(
                    column: 2, width: 1, spanColumn: 1, spanWidth: 2, extendedLine: 3,
                    emptyCell: true, nextJoined: false)),
            """
            Cell 2 is `^` in the middle of a column span: cell 1 on line 3 covers cell 2 too, because cell 2 on that line \
            is empty, which counts as `||`. Write something in cell 2 on line 3, such as `-`, or make cells 1 and 2 of \
            this line one `^`, as in `^ ||`, with as many cells in this line as in the header.
            """
        ),
        (
            .rowSpanInsideColumnSpan(
                .init(
                    column: 3, width: 1, spanColumn: 2, spanWidth: 4, extendedLine: 12,
                    emptyCell: false, nextJoined: false)),
            """
            Cell 3 is `^` in the middle of a column span: cell 2 on line 12 covers cell 3 too, because cell 3 on that line \
            is `||`. Write something in cells 3 and 4 on line 12, such as `-`, or make cells 2 to 5 of this line one `^`, \
            as in `^ ||||`, with as many cells in this line as in the header.
            """
        ),
        (
            .rowSpanInsideColumnSpan(
                .init(
                    column: 2, width: 2, spanColumn: 1, spanWidth: 2, extendedLine: 3,
                    emptyCell: false, nextJoined: true)),
            """
            Cell 2 is `^` in the middle of a column span: cell 1 on line 3 covers cell 2 too, because cell 2 on that line \
            is `||`. Write something in cell 2 on line 3, such as `-`, or make cells 1 and 2 of this line one `^`, as in \
            `^ ||`, with as many cells in this line as in the header. This `^` reaches past that span, so write something \
            in cell 3 of this line too.
            """
        ),
        (
            .rowSpanInsideColumnSpan(
                .init(
                    column: 2, width: 2, spanColumn: 1, spanWidth: 4, extendedLine: 3,
                    emptyCell: false, nextJoined: true)),
            """
            Cell 2 is `^` in the middle of a column span: cell 1 on line 3 covers cell 2 too, because cell 2 on that line \
            is `||`. Write something in cells 2 and 4 on line 3, such as `-`, or make cells 1 to 4 of this line one `^`, \
            as in `^ ||||`, and write something in cell 5 of this line, with as many cells in this line as in the header.
            """
        ),
        (
            .rowSpanWidth(.init(column: 1, width: 1, extendedWidth: 2, extendedLine: 3, emptyCell: true)),
            """
            Cell 1 is `^` spanning 1 column, but the cell it extends, cell 1 on line 3, spans 2. The widths differ because cell 2 \
            on line 3 is empty, which counts as `||`. Write something in cell 2 on line 3, such as `-`, or make \
            this `^` span 2 columns too, as in `^ ||`, with as many cells in this line as in the header.
            """
        ),
        (
            .rowSpanWidth(.init(column: 2, width: 1, extendedWidth: 3, extendedLine: 12, emptyCell: false)),
            """
            Cell 2 is `^` spanning 1 column, but the cell it extends, cell 2 on line 12, spans 3. The widths differ because cell \
            3 on line 12 is `||`. Write something in cell 3 on line 12, such as `-`, or make this `^` span 3 \
            columns too, as in `^ |||`, with as many cells in this line as in the header.
            """
        ),
        (
            .rowSpanWidth(.init(column: 1, width: 2, extendedWidth: 1, extendedLine: 3, emptyCell: false)),
            """
            Cell 1 is `^` spanning 2 columns, but the cell it extends, cell 1 on line 3, spans 1. The widths differ because cell \
            2 of this line is `||`. Write something in cell 2 of this line, such as `-`, or make cell 1 on line \
            3 span 2 columns too, with as many cells in that line as in the header.
            """
        ),
        (
            .rowSpanWidth(.init(column: 1, width: 2, extendedWidth: 1, extendedLine: 3, emptyCell: true)),
            """
            Cell 1 is `^` spanning 2 columns, but the cell it extends, cell 1 on line 3, spans 1. The widths differ \
            because cell 2 of this line is empty, which counts as `||`. Write something in cell 2 of this line, such \
            as `-`, or make cell 1 on line 3 span 2 columns too, with as many cells in that line as in the header.
            """
        ),
        (
            .tabInValue(column: 2),
            "Cell 2 has a tab in a link or image destination or title, or in an HTML attribute value, which formatting "
                + "would turn into spaces. The table is left as it is. Write the tab as `%09` in a destination or `&#9;` in "
                + "a title or attribute value."
        ),
        (
            .emptyBodyCell(column: 2),
            "Cell 2 is empty. In a table without errors, formatting makes it `||`, which joins it to the cell on its left. "
                + "To keep it apart, write `-` or `&nbsp;` in it."
        ),
    ])
    func describesProblems(problem: Problem, message: String) {
        #expect(DocCTableFormat.Diagnostic(line: 1, severity: .error, problem: problem).message == message)
    }

    @Test(arguments: [(4, false), (5, true)])
    func pointsToTheSpansBelowAColumnSpan(line: Int, mentions: Bool) {
        let problem = Problem.rowSpanInsideColumnSpan(
            .init(
                column: 2, width: 1, spanColumn: 1, spanWidth: 2, extendedLine: 3, emptyCell: false, nextJoined: false))
        let message = DocCTableFormat.Diagnostic(line: line, severity: .error, problem: problem).message
        #expect(message.hasSuffix(" If you change line 3, check the `^` lines below it too.") == mentions)
    }

    @Test(arguments: [(4, false), (5, true)])
    func pointsToTheSpansInBetween(line: Int, mentions: Bool) {
        let problem = Problem.rowSpanWidth(
            .init(column: 1, width: 1, extendedWidth: 2, extendedLine: 3, emptyCell: false))
        let message = DocCTableFormat.Diagnostic(line: line, severity: .error, problem: problem).message
        #expect(message.hasSuffix(" If you change line 3, check the `^` lines below it too.") == mentions)
    }

    /// Lines, each with whether swift-cmark's `table_start` scanner takes it for a delimiter row.
    static let delimiterRows = [
        ("| - |", true), ("|-|", true), ("-|-", true), ("|:-:|--:|:--|", true), ("| --- | --- |  ", true),
        ("-- | -", true), ("|-", true), ("-|", true), ("|\t-\t|", true), ("---", true),
        ("", false), ("|", false), ("||", false), ("| - || - |", false), ("| : |", false), ("| -:- |", false),
        ("| - | x |", false), ("| -- - |", false), ("| - |  |", false), ("::-", false),
    ]

    @Test(arguments: delimiterRows)
    func recognizesDelimiterRows(line: String, expected: Bool) {
        #expect(DocCTableFormat.isDelimiterRow(line[...]) == expected)
    }

    /// Below a header with as many cells, swift-markdown makes a table of a line with a pipe if `isDelimiterRow` takes
    /// it for a delimiter row.
    @Test(arguments: delimiterRows.map(\.0).filter { $0.contains("|") })
    func agreesWithSwiftMarkdown(line: String) {
        let count = max(DocCTableFormat.cells(of: line[...]).count, 1)
        let header = "|" + String(repeating: " h |", count: count)
        let document = Document(parsing: header + "\n" + line + "\n")
        #expect((document.child(at: 0) is Markdown.Table) == DocCTableFormat.isDelimiterRow(line[...]))
    }
}
