import Markdown

extension DocCTableFormat {
    /// How the cells of a table are set between their pipes.
    public enum TableStyle: Sendable {
        /// At least one space on either side of the text, as in `| a |`.
        case spaced
        /// No space around the text, as in `|a|`.
        /// The columns are still lined up, so shorter text is padded on the side its column's alignment leaves free.
        case tight
    }

    /// Settings for ``DocCTableFormat/format(_:options:)``.
    public struct FormatOptions: Sendable {
        /// Whether each cell's text sits where its column's alignment puts it.
        ///
        /// When `true`, the text goes to the right in a `--:` column and to the middle in a `:-:` column.
        /// When `false`, the text of every cell starts at the left.
        /// The delimiter row keeps each column's alignment either way.
        public var alignsCellContents: Bool
        /// The style of the tables.
        public var style: TableStyle
        /// The longest line a ``TableStyle/spaced`` table may have, or `nil` for no limit.
        ///
        /// A table with a longer line takes the ``TableStyle/tight`` style, even if its lines stay longer than this.
        /// The length is the display width of the whole line, indentation included.
        /// A tab counts as no columns, so lines with tabs look longer in an editor than they count.
        public var maxLineWidth: Int?

        public init(alignsCellContents: Bool = true, style: TableStyle = .spaced, maxLineWidth: Int? = nil) {
            self.alignsCellContents = alignsCellContents
            self.style = style
            self.maxLineWidth = maxLineWidth
        }
    }

    /// Lines up the columns of every table in `source` and leaves every other byte as it was.
    ///
    /// The pipes of all rows line up in a monospaced font, where full width characters and most emoji take two columns.
    /// Each cell has at least one space on either side in the ``TableStyle/spaced`` style and none is added in the
    /// ``TableStyle/tight`` style, except after text that ends with a backslash, which would escape the pipe.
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
            func formatted(_ style: TableStyle) -> [String]? {
                formattedLines(of: table, joiningBlankCells: !hasError, style: style, options: options)
            }
            guard var result = formatted(options.style) else { return table.lines.map { String($0) } }
            if options.style == .spaced, let limit = options.maxLineWidth {
                let isTooLong = zip(table.lines, result).enumerated().contains { offset, row in
                    // What stands before the table's part of the line stays there.
                    let line = lines[table.firstLine - 1 + offset]
                    return String(line[..<row.0.startIndex]).displayWidth + row.1.displayWidth > limit
                }
                if isTooLong {
                    result = formatted(.tight) ?? result
                }
            }
            return result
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
        of table: SourceTable, joiningBlankCells joinsBlankCells: Bool, style: TableStyle, options: FormatOptions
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
        let margin = style == .spaced ? " " : ""
        if style == .tight {
            // A backslash right before a pipe would escape it, so keep a space after one.
            for row in blockRows.indices {
                for index in blockRows[row].indices
                where blockRows[row][index].content.utf8.last == UInt8(ascii: "\\") {
                    blockRows[row][index].content += " "
                }
            }
        }
        let widths = columnWidths(of: blockRows, count: alignments.count, margin: margin.count)

        var lines = blockRows.map { blocks in
            "|"
                + blocks.map { block in
                    let alignment = options.alignsCellContents ? alignments[block.columns.lowerBound] : nil
                    let width = width(of: block.columns, in: widths, margin: margin.count)
                    let text = padded(block.content, to: width, alignment: alignment)
                    return margin + text + margin + String(repeating: "|", count: block.columns.count)
                }.joined()
        }
        let delimiters = zip(widths, alignments).map { margin + delimiter(width: $0, alignment: $1) + margin + "|" }
        lines.insert("|" + delimiters.joined(), at: 1)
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

    /// The width of the text in each column, without the margins around it.
    private static func columnWidths(of rows: [[Block]], count: Int, margin: Int) -> [Int] {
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
            let shortfall = span.content.displayWidth - width(of: span.columns, in: widths, margin: margin)
            if shortfall > 0 {
                widths[span.columns.upperBound - 1] += shortfall
            }
        }
        return widths
    }

    /// The width of the text of a cell that covers `columns`.
    ///
    /// Joining two columns removes the pipe between them and the margin on either side, and adds a pipe after the
    /// cell, so each column after the first adds its width and two margins.
    private static func width(of columns: Range<Int>, in widths: [Int], margin: Int) -> Int {
        widths[columns].reduce(0, +) + 2 * margin * (columns.count - 1)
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
