extension DocCTableFormat {
    /// A mistake or a possible mistake in a table that ``DocCTableFormat/check(_:)`` found.
    public struct Diagnostic: Equatable, Sendable {
        public enum Severity: Equatable, Sendable {
            case error
            case warning
        }

        /// What is wrong. Columns count table cells from 1, with each `||` and `^` as one cell.
        public enum Problem: Equatable, Sendable {
            /// The header row and the delimiter row below it have different numbers of cells,
            /// so the lines are a paragraph and not a table.
            case headerDelimiterCellCount(header: Int, delimiter: Int)
            /// A line below a table's delimiter row has only `|`.
            ///
            /// swift-cmark ends the table there, so neither that line nor the rows after it are part of the table.
            case pipeOnlyLine
            /// A header cell is empty.
            ///
            /// A `||` at the start of the header counts as an empty first cell, and so does a cell with only white
            /// space, full width spaces included, in any column.
            case emptyHeaderCell(column: Int)
            /// A header cell is `^`, which has no cell above to span.
            case rowSpanInHeader(column: Int)
            /// A body row has a different number of cells than the header.
            case bodyCellCount(header: Int, cells: Int)
            /// The first cell of a body row is empty, as in `| |` or `||`, or holds only white space.
            ///
            /// It has no cell to its left to join: swift-cmark does not span a first `||`, and the cell disappears
            /// instead.
            case columnSpanInFirstColumn
            /// A cell of the first body row is `^`, which would span into the header.
            case rowSpanInFirstBodyRow(column: Int)
            /// A `^` is in a column that the cell above covers but does not start in.
            ///
            /// `width` is the number of columns of the `^`. `spanColumn` and `spanWidth` are those of the cell above
            /// that covers it, and `extendedLine` is the line of that cell. That line has the text of the cell, or is a
            /// `^` line when the cell starts in another column where its text is. `emptyCell` says that cell `column` of
            /// `extendedLine` is empty and not `||`. `nextJoined` says that the cell of this line right after the
            /// columns of the cell above is `||` or empty.
            case rowSpanInsideColumnSpan(
                column: Int, width: Int, spanColumn: Int, spanWidth: Int, extendedLine: Int, emptyCell: Bool,
                nextJoined: Bool)
            /// A `^` cell spans a different number of columns than the cell that it extends, so the spans overlap.
            ///
            /// The cell that it extends is the first one above it that is not `^`.
            /// Only the columns within the header's width count.
            /// `extendedLine` is the line of the cell that it extends, numbered as ``Diagnostic/line`` is.
            /// `emptyCell` is whether the wider of the two spans is wider because of an empty cell, as in `| |`,
            /// rather than a `||`.
            case rowSpanWidth(column: Int, width: Int, extendedWidth: Int, extendedLine: Int, emptyCell: Bool)
            /// A body cell after the first one is empty or holds only white space, full width spaces included.
            ///
            /// It is not part of the cell on its left, but is likely meant as `||`, so the spans are checked as if it
            /// were one.
            /// An empty first cell is ``columnSpanInFirstColumn`` instead.
            case emptyBodyCell(column: Int)
            /// A cell has a tab in a link or image destination or title, or in an HTML attribute value.
            ///
            /// Formatting turns tabs into spaces, which would change that value, so the table is left as it is.
            case tabInValue(column: Int)
        }

        /// The 1-based number of the line in the document.
        ///
        /// Only `\n`, `\r\n` and `\r` end a line, so the number can be lower than the one in swift-markdown.
        public var line: Int
        public var severity: Severity
        public var problem: Problem

        public init(line: Int, severity: Severity, problem: Problem) {
            self.line = line
            self.severity = severity
            self.problem = problem
        }

        public var message: String {
            switch problem {
            case .headerDelimiterCellCount(let header, let delimiter):
                "The header row has \(count(header, "cell")) but the delimiter row has \(delimiter), so this is not a table."
            case .pipeOnlyLine:
                "A line with only `|` is not a row: it ends the table, so it and the lines below it are not part of it."
            case .emptyHeaderCell(let column):
                "Header cell \(column) is empty."
            case .rowSpanInHeader(let column):
                "Header cell \(column) is `^`, which has nothing above it to span."
            case .bodyCellCount(let header, let cells):
                "This row has \(count(cells, "cell")) but the header has \(header)."
            case .columnSpanInFirstColumn:
                "The first cell of this row is empty and has no cell on its left to join. Write something in it, such as `-`."
            case .rowSpanInFirstBodyRow(let column):
                "Cell \(column) of the first body row is `^`, which would span into the header."
            case .rowSpanInsideColumnSpan(
                let column, let width, let spanColumn, let spanWidth, let extendedLine, let emptyCell, let nextJoined):
                rowSpanInsideColumnSpanMessage(
                    column: column, width: width, spanColumn: spanColumn, spanWidth: spanWidth,
                    extendedLine: extendedLine, emptyCell: emptyCell,
                    nextJoined: nextJoined)
            case .rowSpanWidth(let column, let width, let extendedWidth, let extendedLine, let emptyCell):
                rowSpanWidthMessage(
                    column: column, width: width, extendedWidth: extendedWidth, extendedLine: extendedLine,
                    emptyCell: emptyCell)
            case .emptyBodyCell(let column):
                "Cell \(column) is empty. In a table without errors, formatting makes it `||`, which joins it to the cell on its "
                    + "left. To keep it apart, write `-` or `&nbsp;` in it."
            case .tabInValue(let column):
                "Cell \(column) has a tab in a link or image destination or title, or in an HTML attribute value, which "
                    + "formatting would turn into spaces. The table is left as it is. Write the tab as `%09` in a destination "
                    + "or `&#9;` in a title or attribute value."
            }
        }

        /// Says which cell makes the span above cover the `^`, and gives the two ways to fix it.
        private func rowSpanInsideColumnSpanMessage(
            column: Int, width: Int, spanColumn: Int, spanWidth: Int, extendedLine: Int, emptyCell: Bool,
            nextJoined: Bool
        ) -> String {
            let last = column + width - 1
            let spanLast = spanColumn + spanWidth - 1
            let cells = "cells \(spanColumn) \(spanWidth == 2 ? "and" : "to") \(spanLast)"
            // Writing in cell `column` alone would leave the span from there wider than the `^`.
            let written = last < spanLast ? "cells \(column) and \(last + 1)" : "cell \(column)"
            // A `||` there would join the new `^`. A wider `^` has one too, which both ways need to end.
            let after =
                nextJoined && last <= spanLast ? ", and write something in cell \(spanLast + 1) of this line" : ""
            return
                "Cell \(column) is `^` in the middle of a column span: cell \(spanColumn) on line \(extendedLine) covers "
                + "cell \(column) too, because cell \(column) on that line is \(cause(emptyCell)). "
                + "Write something in \(written) on line \(extendedLine), such as `-`, or make \(cells) of this line "
                + "one `^`, as in `\(rowSpan(spanWidth))`\(after), with as many cells in this line as in the header."
                // Either way, a `^` that is also wider than the span has to end where the span does.
                + (last > spanLast
                    ? " This `^` reaches past that span, so write something in cell \(spanLast + 1) of this line too."
                    : "")
                + checkBelow(extendedLine)
        }

        /// Says which cell makes one span wider than the other, and gives the two ways to make them equal.
        private func rowSpanWidthMessage(
            column: Int, width: Int, extendedWidth: Int, extendedLine: Int, emptyCell: Bool
        ) -> String {
            // The first cell that only the wider span covers: writing something in it ends that span there.
            let cell = column + min(width, extendedWidth)
            let place = width > extendedWidth ? "of this line" : "on line \(extendedLine)"
            // Telling to add `||` alone is not enough, as the row would then have too many cells.
            let widen =
                width > extendedWidth
                ? "make cell \(column) on line \(extendedLine) span \(width) columns too, with as many cells in that line as in the header"
                : "make this `^` span \(extendedWidth) columns too, as in `\(rowSpan(extendedWidth))`, "
                    + "with as many cells in this line as in the header"
            return
                "Cell \(column) is `^` spanning \(count(width, "column")), but the cell it extends, cell \(column) on line "
                + "\(extendedLine), spans \(extendedWidth). The widths differ because cell \(cell) \(place) is \(cause(emptyCell)). "
                + "Write something in cell \(cell) \(place), such as `-`, or \(widen)."
                + checkBelow(extendedLine)
        }

        private func cause(_ emptyCell: Bool) -> String {
            emptyCell ? "empty, which counts as `||`" : "`||`"
        }

        /// A `^` cell that spans `width` columns, as written between the outer pipes.
        private func rowSpan(_ width: Int) -> String {
            "^ \(String(repeating: "|", count: max(0, width)))"
        }

        /// The `^` lines in between have the width of the extended cell, so changing it breaks them.
        private func checkBelow(_ extendedLine: Int) -> String {
            line - extendedLine > 1 ? " If you change line \(extendedLine), check the `^` lines below it too." : ""
        }

        private func count(_ number: Int, _ noun: String) -> String {
            number == 1 ? "1 \(noun)" : "\(number) \(noun)s"
        }
    }
}
