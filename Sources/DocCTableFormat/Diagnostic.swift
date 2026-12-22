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
            /// A `^` cell extends a cell that a column span covers, which is the middle of that span.
            case rowSpanInsideColumnSpan(column: Int)
            /// A `^` cell spans a different number of columns than the cell that it extends, so the spans overlap.
            ///
            /// The cell that it extends is the first one above it that is not `^`.
            /// Only the columns within the header's width count.
            case rowSpanWidth(column: Int, width: Int, extendedWidth: Int)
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
            case .rowSpanInsideColumnSpan(let column):
                "Cell \(column) is `^` below the middle of a column span."
            case .rowSpanWidth(let column, let width, let extendedWidth):
                "Cell \(column) is `^` spanning \(count(width, "column")) below a cell spanning \(extendedWidth)."
            case .emptyBodyCell(let column):
                "Cell \(column) is empty. In a table without errors, formatting makes it `||`, which joins it to the cell on its "
                    + "left. To keep it apart, write `-` or `&nbsp;` in it."
            case .tabInValue(let column):
                "Cell \(column) has a tab in a link or image destination or title, or in an HTML attribute value, which "
                    + "formatting would turn into spaces. The table is left as it is. Write the tab as `%09` in a destination "
                    + "or `&#9;` in a title or attribute value."
            }
        }

        private func count(_ number: Int, _ noun: String) -> String {
            number == 1 ? "1 \(noun)" : "\(number) \(noun)s"
        }
    }
}
