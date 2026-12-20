import Markdown

extension DocCTableFormat {
    /// Settings for ``DocCTableFormat/format(_:options:)``.
    public struct FormatOptions: Sendable {
        /// Whether each cell's text sits where its column's alignment puts it.
        ///
        /// When `true`, the text goes to the right in a `--:` column and to the middle in a `:-:` column.
        /// When `false`, the text of every cell starts at the left.
        /// The delimiter row keeps each column's alignment either way.
        public var alignsCellContents: Bool

        public init(alignsCellContents: Bool = true) {
            self.alignsCellContents = alignsCellContents
        }
    }

    /// Lines up the columns of every table in `source` and leaves every other byte as it was.
    ///
    /// Each cell has at least one space on either side, and the pipes of all rows line up in a monospaced font, where
    /// full width characters and most emoji take two columns.
    /// The last pipe of a column span `||` lines up with the boundary of the column where the span ends.
    /// Cell text stays as written, escapes included, and white space after a row is removed.
    /// Each line keeps its indentation, so the pipes of a table whose lines are indented differently do not line up.
    ///
    /// A body cell after the first one that is empty or holds only white space, full width spaces included, becomes a
    /// column span `||`, which joins it to the cell on its left.
    /// To keep such a cell apart, write `-` or `&nbsp;` in it.
    /// If the check finds an error in the table, with those cells taken as `||`, or a line with only `|` right below
    /// the table, all of its empty cells stay empty cells, and at most the columns are lined up.
    ///
    /// Not even the columns are lined up when a row has more or fewer cells than the header, or a column span in
    /// its first column, and the check reports both as errors.
    /// Extra cells have no column to line up with, and the first column's `||` must stay as written: DocC drops that
    /// cell, but with a space in it, the cell would become an empty cell that DocC shows.
    /// Tables in block quotes and lists are not formatted yet.
    public static func format(_ source: String, options: FormatOptions = FormatOptions()) -> String {
        let lines = sourceLines(of: source)
        return rewriteTables(in: source) { table in
            // The index of a line is its number minus one.
            let below = table.firstLine - 1 + table.lines.count
            // The check of a single table does not see the line below it.
            let hasError =
                below < lines.count && isPipeOnly(withoutIndentation(lines[below]))
                || check(table).contains { $0.severity == .error }
            return formattedLines(of: table, joiningBlankCells: !hasError, options: options)
                ?? table.lines.map { String($0) }
        }
    }

    /// A cell and the columns it covers: its own and one for each column span `||` right after it.
    private struct Block {
        var content: Substring
        var columns: Range<Int>
    }

    /// The table's lines with its columns lined up, or `nil` to leave the table as it is.
    ///
    /// - Parameter joinsBlankCells: Whether blank body cells after the first one become column spans.
    private static func formattedLines(
        of table: SourceTable, joiningBlankCells joinsBlankCells: Bool, options: FormatOptions
    ) -> [String]? {
        let alignments = table.table.columnAlignments
        var rows = table.lines.map { cells(of: $0) }
        // Leave alone rows with more or fewer cells than the columns, and rows that start with a span, which has no
        // cell to its left to join.
        guard rows.allSatisfy({ $0.count == alignments.count && $0.first?.isColumnSpan == false }) else { return nil }

        if joinsBlankCells {
            // The first two rows are the header and the delimiter row.
            for row in rows.indices.dropFirst(2) {
                rows[row] = joiningBlankCells(rows[row])
            }
        }

        // The delimiter row, the second line, has no text to fit.
        var blockRows = rows.map(blocks(of:))
        blockRows.remove(at: 1)
        let widths = columnWidths(of: blockRows, count: alignments.count)

        var lines = blockRows.map { blocks in
            "|"
                + blocks.map { block in
                    let alignment = options.alignsCellContents ? alignments[block.columns.lowerBound] : nil
                    let text = padded(block.content, to: width(of: block.columns, in: widths), alignment: alignment)
                    return " \(text) " + String(repeating: "|", count: block.columns.count)
                }.joined()
        }
        lines.insert("|" + zip(widths, alignments).map { " \(delimiter(width: $0, alignment: $1)) |" }.joined(), at: 1)
        return lines
    }

    /// The cells of a row, each with the column spans right after it joined to it.
    ///
    /// The first cell must not be a span, which has no cell to its left to join.
    private static func blocks(of cells: [SourceCell]) -> [Block] {
        var blocks: [Block] = []
        for (column, cell) in cells.enumerated() {
            if cell.isColumnSpan {
                blocks[blocks.count - 1].columns = blocks[blocks.count - 1].columns.lowerBound..<(column + 1)
            } else {
                blocks.append(Block(content: cell.content, columns: column..<(column + 1)))
            }
        }
        return blocks
    }

    /// The width of the text in each column, without the spaces around it.
    private static func columnWidths(of rows: [[Block]], count: Int) -> [Int] {
        // Three fits the shortest delimiter with an alignment, `:-:`.
        var widths = Array(repeating: 3, count: count)
        for block in rows.joined() where block.columns.count == 1 {
            widths[block.columns.lowerBound] = max(widths[block.columns.lowerBound], block.content.displayWidth)
        }
        // A span whose text does not fit widens its last column.
        // Taking the spans in the order of their last columns, the other columns of each span are already settled.
        let spans = rows.joined().filter { $0.columns.count > 1 }.sorted {
            $0.columns.upperBound < $1.columns.upperBound
        }
        for span in spans {
            let shortfall = span.content.displayWidth - width(of: span.columns, in: widths)
            if shortfall > 0 {
                widths[span.columns.upperBound - 1] += shortfall
            }
        }
        return widths
    }

    /// The width of the text of a cell that covers `columns`.
    ///
    /// Joining two columns removes the pipe between them and the space on either side, and adds a pipe after the
    /// cell, so each column after the first adds its width and two.
    private static func width(of columns: Range<Int>, in widths: [Int]) -> Int {
        widths[columns].reduce(0, +) + 2 * (columns.count - 1)
    }

    /// The text with spaces around it to fill `width`, placed by `alignment`, or at the left without one.
    private static func padded(_ text: Substring, to width: Int, alignment: Table.ColumnAlignment?) -> String {
        let space = width - text.displayWidth
        let leading =
            switch alignment {
            case .right: space
            case .center: space / 2
            case .left, nil: 0
            }
        return String(repeating: " ", count: leading) + text + String(repeating: " ", count: space - leading)
    }

    private static func delimiter(width: Int, alignment: Table.ColumnAlignment?) -> String {
        switch alignment {
        case .left: ":" + String(repeating: "-", count: width - 1)
        case .right: String(repeating: "-", count: width - 1) + ":"
        case .center: ":" + String(repeating: "-", count: width - 2) + ":"
        case nil: String(repeating: "-", count: width)
        }
    }
}
