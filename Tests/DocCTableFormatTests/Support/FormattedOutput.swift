import Markdown

/// Looks at formatted text from the outside, with none of the functions that format it, since a mistake in one of them
/// could be on both sides.
enum FormattedOutput {
    /// The structure of a document, with the same text for an empty cell and a column span, and without the white space
    /// in cells, which formatting may change.
    static func outline(of markup: any Markup) -> String {
        if let table = markup as? Markdown.Table {
            let rows = [Array(table.head.cells)] + table.body.rows.map { Array($0.cells) }
            let cells = rows.map { row in
                row.map { cell in
                    let content = cell.children.map { $0.debugDescription() }.joined()
                        .filter { !$0.isWhitespace }.replacing("└─Text\"\"", with: "")
                    return cell.rowspan == 0 ? "^" : content
                }
            }
            return "Table \(table.columnAlignments) \(cells)"
        }
        if markup is Paragraph || markup.childCount == 0 { return markup.debugDescription() }
        return "\(type(of: markup)) [" + markup.children.map { outline(of: $0) }.joined(separator: "\n") + "]"
    }

    /// The number of tables in `text` that formatting has to line up, and what is wrong with the layout of each.
    ///
    /// A table whose rows differ in their number of cells, or with `||` in its first column, does not count.
    static func layout(of text: String) -> (tables: Int, mistakes: [String]) {
        let lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        var count = 0
        var mistakes: [String] = []
        for table in tables(in: Document(parsing: text, options: .parseBlockDirectives)) {
            // Count from the end, as the range of a table right below a paragraph starts at the paragraph.
            let end = table.range!.upperBound.line
            // Without the indentation and the markers of block quotes and list items.
            // Lines where these differ in width line up only without them.
            let rows = lines[(end - table.body.childCount - 2)..<end].map {
                $0.trimmingPrefix(#/(?:[ \t>]|- (?:\[ \] )?|\d+\. )*/#)
            }
            let columns = table.columnAlignments.count
            guard rows.allSatisfy({ cellCount(of: $0) == columns && !$0.hasPrefix("||") }) else { continue }
            count += 1
            if let mistake = mistake(in: rows, columns: columns) {
                mistakes.append("\(mistake):\n\(lines[(end - rows.count)..<end].joined(separator: "\n"))")
            }
            if lines[(end - rows.count)..<end].contains(where: { $0.contains("\t") }) { mistakes.append("a tab") }
        }
        return (count, mistakes)
    }

    private static func tables(in markup: any Markup) -> [Markdown.Table] {
        (markup as? Markdown.Table).map { [$0] } ?? markup.children.flatMap { tables(in: $0) }
    }

    /// The text before, between and after the pipes that split cells, which are those without a backslash before them.
    private static func pieces(of row: Substring) -> [Substring] {
        var pieces: [Substring] = []
        var start = row.startIndex
        for index in row.indices where row[index] == "|" && !row[..<index].hasSuffix("\\") {
            pieces.append(row[start..<index])
            start = row.index(after: index)
        }
        return pieces + [row[start...]]
    }

    /// The number of cells in a row, with or without its outer pipes.
    private static func cellCount(of row: Substring) -> Int {
        let pieces = pieces(of: row)
        let hasOuterEnd = pieces.last!.allSatisfy { $0 == " " || $0 == "\t" }
        return pieces.count - (row.hasPrefix("|") ? 1 : 0) - (hasOuterEnd ? 1 : 0)
    }

    private static func mistake(in rows: [Substring], columns: Int) -> String? {
        let rowPieces = rows.map { pieces(of: $0) }
        guard rowPieces.allSatisfy({ $0.first!.isEmpty && $0.last!.isEmpty }) else {
            return "a row without its outer pipes, or with white space after them"
        }
        // The delimiter row has a cell for each column.
        let delimiters = rowPieces[1].dropFirst().dropLast()
        let widths = delimiters.map(width(of:))
        let margin = delimiters.first!.hasPrefix(" ") ? 1 : 0
        guard widths.allSatisfy({ $0 >= 3 + 2 * margin }) else { return "a column narrower than three" }

        // The columns that some text fills. Any other column must have the least width.
        var filled = Set(widths.indices.filter { widths[$0] == 3 + 2 * margin })
        for (index, pieces) in rowPieces.enumerated() where index != 1 {
            var column = 0
            let cells = pieces.dropFirst().dropLast()
            for (position, cell) in zip(cells.indices, cells) where !cell.isEmpty {
                // Each empty piece after a cell is a column span, whose pipe takes the place of one column of text.
                let spans = cells[(position + 1)...].prefix { $0.isEmpty }.count
                let covered = column...(column + spans)
                column += spans + 1
                // The last pipe of a span is where the last column that it covers ends.
                guard width(of: cell) == widths[covered].reduce(0, +) else { return "a pipe out of line" }
                let text = cell.drop { $0 == " " }
                let trailing = text.reversed().prefix { $0 == " " }.count
                guard margin == 0 || (cell.hasPrefix(" ") && cell.hasSuffix(" ")) else { return "no space at a pipe" }
                // A backslash needs a space after it, also in the tight style.
                let needed = text.dropLast(trailing).hasSuffix("\\") ? 1 : margin
                if width(of: text.dropLast(trailing)) + margin + needed == width(of: cell) {
                    filled.insert(covered.upperBound)
                }
            }
        }
        return filled.count == columns ? nil : "a column wider than its text"
    }

    /// The display width of the characters that the tests put in tables.
    private static func width(of text: Substring) -> Int {
        text.reduce(0) { width, character in
            let first = character.unicodeScalars.first!
            let isWide =
                first.properties.isEmojiPresentation || character.unicodeScalars.contains("\u{FE0F}")
                || ("\u{3000}"..."\u{9FFF}").contains(first) || ("\u{FF01}"..."\u{FF60}").contains(first)
            return width + (isWide ? 2 : 1)
        }
    }
}
