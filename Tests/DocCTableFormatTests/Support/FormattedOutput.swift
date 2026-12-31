import DocCTableFormat
import Markdown

/// Looks at formatted text from the outside, with none of the functions that format it, since a mistake in one of them
/// could be on both sides.
/// Only which tables have errors comes from the check, which has tests of its own.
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

    /// The number of tables in `source` that formatting has to line up, and what is wrong with them in `text`, which is
    /// `source` after formatting with `options`.
    ///
    /// A table whose rows differ in their number of cells, or with `||` in its first column, must stay as it was.
    /// The other tables that formatting leaves alone, those to ignore and those with a tab in a value, are not
    /// supported here.
    static func layout(of text: String, from source: String, options: DocCTableFormat.FormatOptions)
        -> (tables: Int, mistakes: [String])
    {
        let old = tables(in: source)
        let new = tables(in: text)
        guard old.count == new.count else { return (0, ["another number of tables"]) }
        let errors = DocCTableFormat.check(source).filter { $0.severity == .error }
        /// Whether the check finds an error in the table or a line with only `|` right below it.
        func hasError(_ table: (table: Markdown.Table, lines: [Substring])) -> Bool {
            let below = table.table.range!.upperBound.line + 1
            return errors.contains {
                (below - table.lines.count..<below).contains($0.line)
                    || $0.line == below && $0.problem == .pipeOnlyLine
            }
        }
        var count = 0
        var mistakes: [String] = []
        for (old, new) in zip(old, new) {
            let columns = old.table.columnAlignments.count
            var mistake: String?
            // With the tabs expanded, as they are in a table that is formatted.
            let prefixes = new.lines.map { prefix(of: expandingTabs(in: $0)) }
            let expanded = old.lines.map { expandingTabs(in: $0) }
            // The text of a row without a pipe before it may look like a marker, so take the prefix of the result,
            // where the pipe is always there.
            let rows = zip(expanded, prefixes).map { Row($0.dropFirst($1.count)) }
            if rows.allSatisfy({ $0.cells.count == columns && !$0.startsWithSpan }) {
                count += 1
                if zip(expanded, prefixes).contains(where: { !$0.hasPrefix($1) || $0.dropFirst($1.count).first == " " })
                {
                    mistake = "another indentation"
                } else if new.lines.contains(where: { $0.contains("\t") }) {
                    mistake = "a tab"
                } else {
                    let newRows = zip(new.lines, prefixes).map { Row($0.dropFirst($1.count)) }
                    mistake = Self.mistake(
                        in: newRows, from: rows, alignments: old.table.columnAlignments,
                        longest: new.lines.map { width(of: String($0)) }.max()!, hasError: hasError(old),
                        options: options)
                }
            } else if new.lines != old.lines {
                mistake = "a change in a table to leave alone"
            }
            if let mistake { mistakes.append("\(mistake):\n\(new.lines.joined(separator: "\n"))") }
        }
        return (count, mistakes)
    }

    /// The tables of a document, each with its lines.
    private static func tables(in text: String) -> [(table: Markdown.Table, lines: [Substring])] {
        func tables(in markup: any Markup) -> [Markdown.Table] {
            (markup as? Markdown.Table).map { [$0] } ?? markup.children.flatMap { tables(in: $0) }
        }
        let lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        return tables(in: Document(parsing: text, options: .parseBlockDirectives)).map { table in
            // Count from the end, as the range of a table right below a paragraph starts at the paragraph.
            let end = table.range!.upperBound.line
            return (table, Array(lines[(end - table.body.childCount - 2)..<end]))
        }
    }

    /// The indentation and the markers of block quotes and list items at the start of a line.
    private static func prefix(of line: String) -> Substring {
        line.prefixMatch(of: #/(?:[ >]|(?:[-*+]|\d+[.)]) (?:\[[ xX]\] )?)*/#)!.output
    }

    /// A line of a table without its prefix.
    private struct Row {
        /// What stands between the pipes that split cells, which are those without a backslash before them.
        /// It is empty for a column span.
        var cells: [String]
        /// Whether the row has a pipe at both ends and nothing after the last one.
        var hasOuterPipes: Bool
        var startsWithSpan: Bool

        init(_ content: Substring) {
            cells = [""]
            var previous: Character?
            for character in content {
                if character == "|" && previous != "\\" {
                    cells.append("")
                } else {
                    cells[cells.count - 1].append(character)
                }
                previous = character
            }
            let endsWithPipe = cells.last!.allSatisfy { $0 == " " }
            hasOuterPipes = content.hasPrefix("|") && cells.last!.isEmpty
            startsWithSpan = content.hasPrefix("||")
            if endsWithPipe { cells.removeLast() }
            if content.hasPrefix("|") { cells = Array(cells.dropFirst()) }
        }
    }

    /// What is wrong with the rows of a formatted table, which had the rows `source`, and whose longest line, with its
    /// prefix, takes `longest` columns.
    ///
    /// - Parameter hasError: Whether the table has an error, so that its blank cells must not become column spans.
    private static func mistake(
        in rows: [Row], from source: [Row], alignments: [Markdown.Table.ColumnAlignment?], longest: Int,
        hasError: Bool, options: DocCTableFormat.FormatOptions
    ) -> String? {
        guard rows.allSatisfy({ $0.hasOuterPipes && $0.cells.count == alignments.count }) else {
            return "a missing pipe or cell, or white space after a row"
        }

        // The delimiter row has a cell for each column.
        let widths = rows[1].cells.map(width(of:))
        let margin = rows[1].cells[0].hasPrefix(" ") ? 1 : 0
        guard widths.allSatisfy({ $0 >= 3 + 2 * margin }) else { return "a column narrower than three" }
        let space = String(repeating: " ", count: margin)
        for (cell, alignment) in zip(rows[1].cells, alignments) {
            let left = alignment == .left || alignment == .center ? ":" : ""
            let right = alignment == .right || alignment == .center ? ":" : ""
            let dashes = width(of: cell) - 2 * margin - left.count - right.count
            guard dashes > 0, cell == space + left + String(repeating: "-", count: dashes) + right + space else {
                return "a wrong delimiter"
            }
        }
        switch (options.style, options.maxLineWidth) {
        case (.tight, _):
            guard margin == 0 else { return "not tight" }
        case (.spaced, let limit?):
            // The spaced style takes at most two more for each column, and less with some spans and backslashes.
            // So this does not find every switch to the tight style that is a few columns too early.
            guard margin == 1 ? longest <= limit : longest + 2 * alignments.count > limit else {
                return "the wrong style for the limit"
            }
        case (.spaced, nil):
            guard margin == 1 else { return "not spaced" }
        }

        // The columns that some text fills. The other columns must have the least width.
        var filled = Set(widths.indices.filter { widths[$0] == 3 + 2 * margin })
        for (index, (row, sourceRow)) in zip(rows, source).enumerated() where index != 1 {
            for (column, (cell, old)) in zip(row.cells, sourceRow.cells).enumerated() {
                let isBlank = old.allSatisfy { $0 == " " || $0 == "\u{3000}" }
                if index > 1 && column > 0 && isBlank && !old.isEmpty {
                    guard cell.isEmpty != hasError else { return "a blank cell joined or kept by mistake" }
                } else if cell.isEmpty != old.isEmpty {
                    return "a column span lost or added"
                }
                if cell.isEmpty { continue }

                let last = column + row.cells[(column + 1)...].prefix { $0.isEmpty }.count
                let text = String(old.trimmingPrefix { $0 == " " }.reversed().trimmingPrefix { $0 == " " }.reversed())
                // A backslash needs a space after it, also in the tight style.
                let end = text.hasSuffix("\\") ? 1 : margin
                // The last pipe of a span takes the place where the last column that it covers ends, and each other
                // one takes the place of one column of text.
                let free = widths[column...last].reduce(0, +) - margin - width(of: text) - end
                guard free >= 0 else { return "a column narrower than its text" }
                let leading =
                    switch options.alignsCellContents ? alignments[column] : nil {
                    case .right: free
                    case .center: free / 2
                    case .left, nil: 0
                    }
                let expected =
                    String(repeating: " ", count: margin + leading) + text
                    + String(repeating: " ", count: free - leading + end)
                guard cell.utf8.elementsEqual(expected.utf8) else { return "a pipe or a text out of place" }
                if free == 0 { filled.insert(last) }
            }
        }
        return filled.count == alignments.count ? nil : "a column wider than its text"
    }

    /// The line with each tab replaced by spaces up to the next multiple of four columns.
    private static func expandingTabs(in line: Substring) -> String {
        line.split(separator: "\t", omittingEmptySubsequences: false).dropFirst()
            .reduce(String(line.prefix { $0 != "\t" })) { expanded, rest in
                expanded + String(repeating: " ", count: 4 - width(of: expanded) % 4) + rest
            }
    }

    /// The display width of the characters that the tests put in tables.
    private static func width(of text: String) -> Int {
        text.reduce(0) { width, character in
            let first = character.unicodeScalars.first!
            let isWide =
                first.properties.isEmojiPresentation || character.unicodeScalars.contains("\u{FE0F}")
                || ("\u{3000}"..."\u{9FFF}").contains(first) || ("\u{FF01}"..."\u{FF60}").contains(first)
            return width + (isWide ? 2 : 1)
        }
    }
}
