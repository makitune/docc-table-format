extension DocCTableFormat {
    /// Compares the `^` cells of a table with the cells that they extend, row by row from the first body row.
    ///
    /// Call ``problem(row:column:)`` for the `^` cells of a row, and then ``finish(row:)`` before the next row.
    struct RowSpanChecker {
        /// The cells of each line within the header's width, with the blank body cells after the first one taken as `||`.
        private let rows: [[SourceCell]]
        /// The cells of each line as written.
        private let sourceRows: [[SourceCell]]
        /// The 1-based number of the header line.
        private let firstLine: Int
        /// For each column, the row that a `^` in the next row extends, so that a long span is walked up only once.
        ///
        /// It is the last row above without a `^` there, or the first body row.
        private var extendedRows: [Int]
        /// For each column, the row that has the text of the cell there in `extendedRows`, which differs when that cell
        /// is part of a `^` with a column span.
        private var originRows: [Int]

        init(rows: [[SourceCell]], sourceRows: [[SourceCell]], firstLine: Int) {
            self.rows = rows
            self.sourceRows = sourceRows
            self.firstLine = firstLine
            extendedRows = Array(repeating: 2, count: rows[0].count)
            originRows = extendedRows
        }

        /// What is wrong with the `^` at `index` of `row`, which is below the first body row, or `nil` if it fits the
        /// cell that it extends.
        func problem(row: Int, column index: Int) -> Diagnostic.Problem? {
            let cells = rows[row]
            // As swift-cmark does, go up past the `^` cells to the cell that this one extends.
            let above = rows[extendedRows[index]]
            // A `^` below a `^` of the first body row is part of a span that is already reported, and a shorter row above
            // is reported for its count.
            guard index < above.count, above[index].content != "^" else { return nil }
            if index > 0 && above[index].isColumnSpan {
                // The cell to change is in the row with the text, unless the span that covers this column starts in
                // another column there.
                var extended = originRows[index]
                var start = Self.spanStart(of: above, at: index)
                if !(index < rows[extended].count && Self.spanStart(of: rows[extended], at: index) == start) {
                    extended = extendedRows[index]
                }
                start = Self.spanStart(of: rows[extended], at: index)
                let spanWidth = Self.span(of: rows[extended], at: start)
                let next = start + spanWidth
                return .rowSpanInsideColumnSpan(
                    .init(
                        column: index + 1, width: Self.span(of: cells, at: index), spanColumn: start + 1,
                        spanWidth: spanWidth, extendedLine: firstLine + extended,
                        emptyCell: !sourceRows[extended][index].isColumnSpan,
                        nextJoined: next < cells.count && cells[next].isColumnSpan))
            }
            let width = Self.span(of: cells, at: index)
            let extendedWidth = Self.span(of: above, at: index)
            guard width != extendedWidth else { return nil }
            let widerRow = width > extendedWidth ? row : extendedRows[index]
            return .rowSpanWidth(
                .init(
                    column: index + 1, width: width, extendedWidth: extendedWidth,
                    extendedLine: firstLine + extendedRows[index],
                    // As written, before blank cells were taken as `||`.
                    emptyCell: !sourceRows[widerRow][index + min(width, extendedWidth)].isColumnSpan))
        }

        /// Takes in the cells of `row` for the `^` cells below it.
        mutating func finish(row: Int) {
            let cells = rows[row]
            for index in extendedRows.indices where !(index < cells.count && cells[index].content == "^") {
                if index < cells.count {
                    // A `^` that starts the span keeps its own entry of `extendedRows`, as it is skipped here.
                    let start = Self.spanStart(of: cells, at: index)
                    originRows[index] = cells[start].content == "^" ? extendedRows[start] : row
                }
                extendedRows[index] = row
            }
        }

        /// The index of the first cell of the column span that covers the cell at `index`, which can be `index` itself.
        private static func spanStart(of cells: [SourceCell], at index: Int) -> Int {
            var start = index
            while start > 0 && cells[start].isColumnSpan { start -= 1 }
            return start
        }

        /// The number of columns that the cell at `index` covers: itself and the column spans right after it.
        private static func span(of cells: [SourceCell], at index: Int) -> Int {
            1 + cells[(index + 1)...].prefix(while: \.isColumnSpan).count
        }
    }
}
