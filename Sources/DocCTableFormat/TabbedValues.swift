import Markdown

extension DocCTableFormat {
    /// A cell with a tab in a value, by the first line of its table and its row and column in it.
    struct TabbedCell {
        var table: Int
        /// Counted from 0, over the lines of the table.
        var row: Int
        /// Counted from 1.
        var column: Int
    }

    /// The cells of the tables in `parsed` that have a tab in a value that formatting would change by turning the tab
    /// into spaces: a link destination, a link or image title, or an HTML attribute value.
    ///
    /// Tabs elsewhere in a cell, code spans included, are meant to become spaces.
    /// The document is parsed once more at most, however many tables it has.
    static func tabbedValues(in parsed: ParsedDocument) -> [Int: [TabbedCell]] {
        let source = parsed.source
        // A line without a tab has none in a value either.
        // Searching the bytes is much faster than searching the characters.
        guard source.utf8.contains(UInt8(ascii: "\t")) else { return [:] }
        // The cells whose parsed values have a tab and whose source has one too.
        var candidates: [(cell: TabbedCell, content: Substring, values: [String])] = []
        for table in parsed.tables where table.lines.contains(where: { $0.contains("\t") }) {
            let rows: [[Markdown.Table.Cell]] =
                [Array(table.table.head.cells)] + table.table.body.rows.map { Array($0.cells) }
            for (row, cells) in rows.enumerated() {
                let line = row == 0 ? 0 : row + 1
                let sourceCells = Self.cells(of: table.lines[line])
                for (index, cell) in cells.enumerated() {
                    let values = tabbedValues(in: cell)
                    guard !values.isEmpty, index < sourceCells.count, sourceCells[index].content.contains("\t") else {
                        continue
                    }
                    candidates.append(
                        (
                            TabbedCell(table: table.firstLine, row: line, column: index + 1),
                            sourceCells[index].content, values
                        ))
                }
            }
        }
        guard !candidates.isEmpty else { return [:] }

        // A tab in the source can be in a value, or elsewhere in the cell while the value has its tab from `&#9;` or a
        // link reference defined elsewhere. Turn the tabs of these cells into spaces and parse again: only the values
        // that the tabs of the source made have changed.
        // The lines of a table share their indices with `source`, and the candidates are in the order of the text.
        var changed = ""
        var copied = source.startIndex
        for candidate in candidates {
            changed += source[copied..<candidate.content.startIndex]
            changed += candidate.content.map { $0 == "\t" ? " " : $0 }
            copied = candidate.content.endIndex
        }
        changed += source[copied...]
        var reparsed: [Int: [[Markdown.Table.Cell]]] = [:]
        for table in allTables(in: Document(parsing: changed, options: .parseBlockDirectives)) {
            reparsed[lineNumbers(of: table).lowerBound] =
                [Array(table.head.cells)] + table.body.rows.map { Array($0.cells) }
        }
        var found: [TabbedCell] = []
        for (cell, _, values) in candidates {
            let row = cell.row == 0 ? 0 : cell.row - 1
            if let rows = reparsed[cell.table], row < rows.count, cell.column <= rows[row].count,
                tabbedValues(in: rows[row][cell.column - 1]) == values
            {
                continue
            }
            found.append(cell)
        }
        // Candidates are in the order of the text, so each table's cells are in order of row and column.
        return Dictionary(grouping: found, by: \.table)
    }

    /// The values in `markup` that have a tab and that formatting would change, in order.
    private static func tabbedValues(in markup: any Markup) -> [String] {
        var values: [String] = []
        switch markup {
        case let link as Link:
            values += [link.destination, link.title].compactMap { $0 }.filter { $0.contains("\t") }
        case let image as Image:
            values += [image.source, image.title].compactMap { $0 }.filter { $0.contains("\t") }
        case let html as InlineHTML:
            if hasTabInQuotes(html.rawHTML) { values.append(html.rawHTML) }
        default:
            break
        }
        return values + markup.children.flatMap { tabbedValues(in: $0) }
    }

    /// Whether `tag` has a tab inside a quoted attribute value, as in `<i title="a\tb">`.
    private static func hasTabInQuotes(_ tag: String) -> Bool {
        // Only a tag has attributes, not a comment, a declaration or a processing instruction.
        guard tag.first == "<", let second = tag.dropFirst().first, second.isASCII && (second.isLetter || second == "/")
        else { return false }
        var quote: Character?
        var previous: Character?
        for character in tag {
            if let open = quote {
                if character == open {
                    quote = nil
                } else if character == "\t" {
                    return true
                }
            } else if (character == "\"" || character == "'") && previous == "=" {
                quote = character
            }
            if character != " " && character != "\t" { previous = character }
        }
        return false
    }
}
