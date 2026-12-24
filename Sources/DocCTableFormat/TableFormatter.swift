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
        /// Tabs count as the spaces that formatting turns them into.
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
    /// Cell text stays as written, escapes included, except for tabs, and white space after a row is removed.
    /// Each tab in the lines of a table, in the indentation and in cells, code spans included, becomes spaces up to the
    /// next multiple of four columns, counted by display width in the line as it was.
    /// Each line keeps the width of its indentation, so the pipes of a table whose lines are indented differently do not
    /// line up.
    /// In block quotes and lists the markers count as indentation, so `>| a |` and `> | a |` do not line up either.
    /// In a block directive, which swift-markdown unindents by characters and not by columns, this can turn a table
    /// into a code block, for one when tabs indent it deeper than the text of the directive.
    /// Such a change of the structure throws an error.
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
    /// Such a table keeps its tabs too.
    /// So does a table with a tab in a link destination, a link or image title, or an HTML attribute value, which
    /// spaces would change, and the check reports an error for it.
    ///
    /// A table right below the comment `<!-- docc-table-ignore -->` stays as it is, with or without blank lines between
    /// them.
    /// Tables in block quotes and lists keep the markers that start their lines, such as `>`.
    ///
    /// - Throws: ``FormatError`` if the result would be parsed into another structure than `source`, apart from the
    ///   empty cells that become column spans and the tabs in cells that become spaces.
    public static func format(_ source: String, options: FormatOptions = FormatOptions()) throws(FormatError) -> String
    {
        let parsed = ParsedDocument(source)
        return try format(parsed, tabbed: tabbedValues(in: parsed), options: options)
    }

    /// What ``check(_:)`` and ``format(_:options:)`` give for `source`, which is parsed once for both.
    package static func checkAndFormat(_ source: String, options: FormatOptions)
        -> (diagnostics: [Diagnostic], formatted: Result<String, FormatError>)
    {
        let parsed = ParsedDocument(source)
        let tabbed = tabbedValues(in: parsed)
        let diagnostics = Background { check(parsed, tabbed: tabbed) }
        let formatted = Result { () throws(FormatError) in try format(parsed, tabbed: tabbed, options: options) }
        return (diagnostics.wait(), formatted)
    }

    /// Formats a parsed document as ``format(_:options:)`` does.
    private static func format(_ parsed: ParsedDocument, tabbed: [Int: [TabbedCell]], options: FormatOptions)
        throws(FormatError) -> String
    {
        let source = parsed.source
        let lines = parsed.lines
        // The source with only the changes to its structure that are meant.
        var reference = ""
        var copied = source.startIndex
        // The header lines of the tables whose lines differ between the result and `reference`.
        var changedHeaderLines: [Int] = []
        let result = rewriteTables(in: parsed) { table, indentations in
            // Turning a tab in a value into spaces would change the value, so leave the table as it is.
            guard tabbed[table.firstLine] == nil else { return table.lines.map { String($0) } }
            // Columns are counted from the start of the line, so expand whole lines.
            let expanded = table.firstLine..<(table.firstLine + table.lines.count)
            let wholeLines = expanded.map { expandingTabs(lines[$0 - 1]) }
            var spaced = table
            spaced.lines = zip(expanded, wholeLines).map { content(of: $1[...], number: $0, in: table.containers) }
            // The index of a line is its number minus one.
            let below = table.firstLine - 1 + table.lines.count
            // The check of a single table does not see the line below it.
            let hasError =
                below < lines.count && isPipeOnly(content(of: lines[below], number: below + 1, in: table.containers))
                || check(table, tabbed: tabbed).contains { $0.severity == .error }
            func formatted(_ style: TableStyle) -> [String]? {
                formattedLines(of: spaced, joiningBlankCells: !hasError, style: style, options: options)
            }
            guard var result = formatted(options.style) else { return table.lines.map { String($0) } }
            // The indentation of `reference` keeps its tabs, so that a change of the structure by expanding them shows.
            let oldIndentations = indentations
            // The first two rows are the header and the delimiter row.
            let referenceLines = spaced.lines.enumerated().map { row, line in
                row < 2 || hasError ? String(line) : writingBlankCellsAsSpans(in: line)
            }
            for (line, referenceLine) in zip(table.lines, referenceLines) {
                reference += source[copied..<line.startIndex]
                reference += referenceLine
                copied = line.endIndex
            }
            indentations = zip(wholeLines, spaced.lines).map { String($0[..<$1.startIndex]) }
            if options.style == .spaced, let limit = options.maxLineWidth {
                let isTooLong = zip(indentations, result).contains { indentation, row in
                    indentation.displayWidth + row.displayWidth > limit
                }
                if isTooLong {
                    result = formatted(.tight) ?? result
                }
            }
            if result.indices.contains(where: {
                indentations[$0] != oldIndentations[$0] || !result[$0].utf8.elementsEqual(referenceLines[$0].utf8)
            }) {
                changedHeaderLines.append(table.firstLine)
            }
            return result
        }
        reference += source[copied...]
        if let line = firstChange(of: result, from: reference, parsed: parsed, headerLines: changedHeaderLines) {
            throw FormatError(line: fileLineNumbers(of: source)[line - 1])
        }
        return result
    }

    /// The header line of a table whose formatting gives `formatted` another structure than `reference`, or `nil` if
    /// the structures are the same.
    ///
    /// - Parameters:
    ///   - reference: A document with the same lines as `formatted` outside of the tables, and as many lines in them.
    ///   - parsed: The source, whose document stands for the one of `reference` if the two have the same text.
    ///   - headerLines: The 1-based numbers of the header lines of the tables whose lines differ between the two, in
    ///     order.
    private static func firstChange(
        of formatted: String, from reference: String, parsed: ParsedDocument, headerLines: [Int]
    ) -> Int? {
        // Parsing takes most of the time, and a document that was formatted before does not change.
        guard formatted != reference else { return nil }
        // Without a blank cell to join or a tab to expand, `reference` is the source.
        // Compare the bytes, as `==` also takes composed and decomposed text as equal.
        let parsedReference =
            reference.utf8.elementsEqual(parsed.source.utf8)
            ? nil : Background { Document(parsing: reference, options: .parseBlockDirectives) }
        let result = Document(parsing: formatted, options: .parseBlockDirectives)
        let structure = parsedReference?.wait() ?? parsed.document
        guard !result.hasSameStructure(as: structure) else { return nil }

        // Search for a table that changes the structure when it is formatted after all tables above it.
        // Parsing each table's change on its own would take too long in a document with many tables.
        let formattedLines = sourceLines(of: formatted)
        let referenceLines = sourceLines(of: reference)
        var unchanged = 0
        var changed = headerLines.count
        while changed - unchanged > 1 {
            let count = (unchanged + changed) / 2
            let next = headerLines[count] - 1
            let text =
                String(formatted[..<formattedLines[next].startIndex]) + reference[referenceLines[next].startIndex...]
            if Document(parsing: text, options: .parseBlockDirectives).hasSameStructure(as: structure) {
                unchanged = count
            } else {
                changed = count
            }
        }
        return headerLines[changed - 1]
    }

    /// The body row with each cell that ``joiningBlankCells(_:)`` takes as a column span written as `||`, and everything
    /// else as it was.
    ///
    /// Formatting builds whole rows from their cells.
    /// This changes as little as possible, so that a change of the structure by the rest of the formatting shows.
    private static func writingBlankCellsAsSpans(in line: Substring) -> String {
        let bytes = line.utf8
        let pipe = UInt8(ascii: "|")
        var result = ""
        var copied = line.startIndex
        for cell in cells(of: line).dropFirst() where cell.isBlank && !cell.isColumnSpan {
            // A cell after the first one has a pipe before it, and only white space between them.
            let before = bytes[..<cell.content.startIndex].lastIndex(of: pipe)!
            result += line[copied..<bytes.index(after: before)]
            // The last cell of a row may have no pipe after it, but a span needs one.
            if let after = bytes[cell.content.endIndex...].firstIndex(of: pipe) {
                copied = after
            } else {
                result += "|"
                copied = line.endIndex
            }
        }
        return result + line[copied...]
    }

    /// The line with each tab replaced by spaces up to the next multiple of four columns, as Markdown counts tabs.
    private static func expandingTabs(_ line: Substring) -> String {
        guard line.utf8.contains(UInt8(ascii: "\t")) else { return String(line) }
        var result = ""
        var column = 0
        for character in line {
            if character == "\t" {
                let count = 4 - column % 4
                result += String(repeating: " ", count: count)
                column += count
            } else {
                result.append(character)
                column += character.displayWidth
            }
        }
        return result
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
