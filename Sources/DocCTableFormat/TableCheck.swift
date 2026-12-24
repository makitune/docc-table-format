import Markdown

extension DocCTableFormat {
    /// Finds the table mistakes in `source` that DocC would render without a complaint, in line order.
    ///
    /// A table right below the comment `<!-- docc-table-ignore -->` is not checked, with or without blank lines between
    /// them.
    public static func check(_ source: String) -> [Diagnostic] {
        var diagnostics: [Diagnostic] = []
        var tables: [SourceTable] = []
        _ = rewriteTables(in: source) { table in
            diagnostics += check(table, in: source)
            tables.append(table)
            return table.lines.map { String($0) }
        }
        diagnostics += checkLines(below: tables, in: source)
        diagnostics += checkParagraphs(in: source)
        guard !diagnostics.isEmpty else { return [] }
        let fileLines = fileLineNumbers(of: source)
        // Sort by line and keep the order of the diagnostics on one line.
        // Sort before changing the numbers, because several lines of swift-markdown can be one line of the file.
        return diagnostics.enumerated()
            .sorted { ($0.element.line, $0.offset) < ($1.element.line, $1.offset) }
            .map { _, diagnostic in
                var diagnostic = diagnostic
                diagnostic.line = fileLines[diagnostic.line - 1]
                return diagnostic
            }
    }

    /// Checks the header, the number of cells in each body row, empty body cells and the cell spans.
    ///
    /// The spans are checked with each empty body cell after the first one taken as `||`.
    ///
    /// - Parameter source: The text that `table` is in, whose indices its lines share.
    static func check(_ table: SourceTable, in source: String) -> [Diagnostic] {
        // The parsed table drops and adds cells to fit the header, so count the cells of the source lines.
        let sourceRows = table.lines.map { cells(of: $0) }
        let header = sourceRows[0]
        // The cells beyond the header's width are reported for their number only, so nothing else looks at them.
        // A span is therefore cut at the header's width, unlike swift-markdown's colspan.
        var rows = sourceRows.map { Array($0.prefix(header.count)) }
        var diagnostics: [Diagnostic] = []
        func report(row: Int, _ problem: Diagnostic.Problem, severity: Diagnostic.Severity = .error) {
            diagnostics.append(Diagnostic(line: table.firstLine + row, severity: severity, problem: problem))
        }

        for (row, column) in tabbedValues(in: table, of: source) {
            report(row: row, .tabInValue(column: column))
        }

        for (index, cell) in header.enumerated() {
            if cell.content == "^" {
                report(row: 0, .rowSpanInHeader(column: index + 1))
            } else if cell.isBlank && (index == 0 || !cell.isColumnSpan) {
                // The cells that a column span covers are empty too, but they belong to the cell on their left, which
                // a first cell does not have.
                report(row: 0, .emptyHeaderCell(column: index + 1))
            }
        }

        // An empty body cell after the first one is likely meant as `||`, so the spans are checked as if it were one.
        for row in rows.indices.dropFirst(2) {
            rows[row] = joiningBlankCells(rows[row])
        }

        // Rows 0 and 1 are the header and the delimiter row, which the parser checked against each other.
        for row in rows.indices.dropFirst(2) {
            let cells = rows[row]
            if sourceRows[row].count != header.count {
                report(row: row, .bodyCellCount(header: header.count, cells: sourceRows[row].count))
            }
            if let first = cells.first, first.isBlank {
                report(row: row, .columnSpanInFirstColumn)
            }
            for (index, cell) in cells.enumerated() where cell.content == "^" {
                if row == 2 {
                    report(row: row, .rowSpanInFirstBodyRow(column: index + 1))
                    continue
                }
                // As swift-cmark does, go up past the `^` cells to the cell that this one extends.
                var extended = row - 1
                while extended > 2, index < rows[extended].count, rows[extended][index].content == "^" {
                    extended -= 1
                }
                let above = rows[extended]
                // A `^` below a `^` of the first body row is part of a span that is already reported, and a shorter
                // row above is reported for its count.
                guard index < above.count, above[index].content != "^" else { continue }
                if index > 0 && above[index].isColumnSpan {
                    report(row: row, .rowSpanInsideColumnSpan(column: index + 1))
                } else if span(of: cells, at: index) != span(of: above, at: index) {
                    report(
                        row: row,
                        .rowSpanWidth(
                            column: index + 1, width: span(of: cells, at: index),
                            extendedWidth: span(of: above, at: index)))
                }
            }
            // `| |` looks like `||` but is not part of the cell on its left, so it may be a mistake with or without
            // spans in the table.
            for (index, cell) in sourceRows[row].prefix(header.count).enumerated().dropFirst()
            where cell.isBlank && !cell.isColumnSpan {
                report(row: row, .emptyBodyCell(column: index + 1), severity: .warning)
            }
        }
        return diagnostics
    }

    /// The rows and columns, both counted from 1 for the column and from 0 for the row, of the cells that have a tab in
    /// a value that formatting would change by turning the tab into spaces: a link destination, a link or image title,
    /// or an HTML attribute value.
    ///
    /// Tabs elsewhere in a cell, code spans included, are meant to become spaces.
    ///
    /// - Parameter source: The text that `table` is in, whose indices its lines share.
    static func tabbedValues(in table: SourceTable, of source: String) -> [(row: Int, column: Int)] {
        // A line without a tab has none in a value either, and parsing is the slow part.
        guard table.lines.contains(where: { $0.contains("\t") }) else { return [] }
        let rows: [[Markdown.Table.Cell]] =
            [Array(table.table.head.cells)] + table.table.body.rows.map { Array($0.cells) }
        // The cells whose parsed values have a tab and whose source has one too.
        var candidates: [(row: Int, column: Int, content: Substring, values: [String])] = []
        for (row, cells) in rows.enumerated() {
            let line = row == 0 ? 0 : row + 1
            let sourceCells = Self.cells(of: table.lines[line])
            for (index, cell) in cells.enumerated() {
                let values = tabbedValues(in: cell)
                guard !values.isEmpty, index < sourceCells.count, sourceCells[index].content.contains("\t") else {
                    continue
                }
                candidates.append((line, index + 1, sourceCells[index].content, values))
            }
        }
        guard !candidates.isEmpty else { return [] }

        // A tab in the source can be in a value, or elsewhere in the cell while the value has its tab from `&#9;` or a
        // link reference defined elsewhere. Turn the tabs of these cells into spaces and parse again: only the values
        // that the tabs of the source made have changed.
        var changed = ""
        var copied = source.startIndex
        for candidate in candidates {
            changed += source[copied..<candidate.content.startIndex]
            changed += candidate.content.map { $0 == "\t" ? " " : $0 }
            copied = candidate.content.endIndex
        }
        changed += source[copied...]
        let reparsed = tables(in: Document(parsing: changed, options: .parseBlockDirectives))
            .first { lineNumbers(of: $0).lowerBound == table.firstLine }
        let reparsedRows: [[Markdown.Table.Cell]] =
            reparsed.map { [Array($0.head.cells)] + $0.body.rows.map { Array($0.cells) } } ?? []
        return candidates.compactMap { candidate in
            let row = candidate.row == 0 ? 0 : candidate.row - 1
            guard row < reparsedRows.count, candidate.column <= reparsedRows[row].count else {
                return (candidate.row, candidate.column)
            }
            let values = tabbedValues(in: reparsedRows[row][candidate.column - 1])
            return values == candidate.values ? nil : (candidate.row, candidate.column)
        }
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

    /// The number of columns that the cell at `index` covers: itself and the column spans right after it.
    private static func span(of cells: [SourceCell], at index: Int) -> Int {
        1 + cells[(index + 1)...].prefix(while: \.isColumnSpan).count
    }

    /// Finds the lines with only `|` below the delimiter row of a table.
    ///
    /// swift-cmark ends the table at such a line, so it and the rows after it are only in the source lines.
    /// They are in the paragraph that starts right below the table, and the search stops where that paragraph does: the
    /// lines of a code block or an HTML block that interrupts it are not rows meant for the table.
    private static func checkLines(below tables: [SourceTable], in source: String) -> [Diagnostic] {
        let sourceLines = sourceLines(of: source)
        let headerLines = Set(tables.map(\.firstLine))
        let paragraphEnds = paragraphEnds(in: Document(parsing: source, options: .parseBlockDirectives))

        var diagnostics: [Diagnostic] = []
        for table in tables {
            // The lines below are in the table's block quotes and list items, or out of them without their markers.
            let lines = sourceLines.indices.lazy.map {
                content(of: sourceLines[$0], number: $0 + 1, in: table.containers)
            }
            // The index of a line is its number minus one.
            var index = table.firstLine - 1 + table.lines.count
            guard index < lines.count, isPipeOnly(lines[index]) else { continue }
            // A paragraph that swift-cmark split from the table below it has no range, and a line indented as code is no
            // paragraph; their rows are searched up to the next table, or a line without a pipe.
            let end = paragraphEnds[index + 1] ?? Int.max
            // The rows below were meant for the table too, up to a line without a pipe, the next table or the end of
            // the paragraph.
            while index < min(lines.count, end), lines[index].contains("|"), !headerLines.contains(index + 1) {
                if isPipeOnly(lines[index]) {
                    diagnostics.append(Diagnostic(line: index + 1, severity: .error, problem: .pipeOnlyLine))
                }
                index += 1
            }
        }
        return diagnostics
    }

    /// The 1-based number of the last line of each paragraph, by the number of its first line.
    private static func paragraphEnds(in markup: any Markup) -> [Int: Int] {
        var ends: [Int: Int] = [:]
        if markup is Paragraph, let range = markup.range {
            ends[range.lowerBound.line] = range.upperBound.line
        }
        for child in markup.children {
            ends.merge(paragraphEnds(in: child)) { first, _ in first }
        }
        return ends
    }

    /// Finds the paragraphs that were meant to be tables but whose header and delimiter rows have different numbers
    /// of cells, which keeps swift-cmark from parsing them as tables.
    private static func checkParagraphs(in source: String) -> [Diagnostic] {
        let document = Document(parsing: source, options: .parseBlockDirectives)
        let lines = sourceLines(of: source)
        var diagnostics: [Diagnostic] = []
        for (numbers, containers) in paragraphLines(in: document) {
            // The first line has no header above it.
            for number in numbers.dropFirst() {
                let delimiter = content(of: lines[number - 1], number: number, in: containers)
                guard delimiter.contains("|") && isDelimiterRow(delimiter) else { continue }
                let headerCount = cells(of: content(of: lines[number - 2], number: number - 1, in: containers)).count
                let delimiterCount = cells(of: delimiter).count
                // swift-cmark does not try a line indented as code, nor any line of a paragraph after a failed try
                // (`CMARK_NODE__TABLE_VISITED`).
                // A delimiter row of the header's width makes a table only on a line that it tries, so the count is
                // the mistake only if it does.
                guard headerCount != delimiterCount,
                    makesTable(in: source, replacing: delimiter, at: number, cells: headerCount)
                else { continue }
                diagnostics.append(
                    Diagnostic(
                        line: number - 1, severity: .error,
                        problem: .headerDelimiterCellCount(header: headerCount, delimiter: delimiterCount)))
            }
        }
        return diagnostics
    }

    /// The 1-based numbers of the text lines of each paragraph and setext heading, which swift-cmark parses as a
    /// paragraph until it finds the underline, with the block quotes and list items that it is in, outermost first.
    ///
    /// - Parameter isBelowComment: Whether `markup` is right below the comment `<!-- docc-table-ignore -->`, which
    ///   leaves out the paragraph that it starts with as a table, and only that one.
    private static func paragraphLines(
        in markup: any Markup, containers: [Container] = [], isBelowComment: Bool = false
    ) -> [(lines: ClosedRange<Int>, containers: [Container])] {
        // A paragraph that swift-cmark split from the table below it has no range.
        if let range = markup.range, markup is Paragraph || markup is Heading {
            // The first line is a header only for a delimiter row on the line below it.
            let first = range.lowerBound.line + (isBelowComment ? 1 : 0)
            // The last line of a setext heading is its underline.
            let last = markup is Heading ? range.upperBound.line - 1 : range.upperBound.line
            return first < last ? [(first...last, containers)] : []
        }
        let containers = adding(markup, to: containers)
        return childrenBelowComment(of: markup).flatMap {
            paragraphLines(in: $0.child, containers: containers, isBelowComment: $0.isBelowComment)
        }
    }

    /// Whether `source` has a table with its delimiter row at line `number` once `delimiter`, a part of that line, is a
    /// delimiter row with `count` cells.
    private static func makesTable(in source: String, replacing delimiter: Substring, at number: Int, cells count: Int)
        -> Bool
    {
        let row = "|" + String(repeating: " - |", count: count)
        let changed = String(source[..<delimiter.startIndex]) + row + String(source[delimiter.endIndex...])
        return tables(in: Document(parsing: changed, options: .parseBlockDirectives)).contains { table in
            lineNumbers(of: table).lowerBound + 1 == number
        }
    }

    private static func tables(in markup: any Markup) -> [Markdown.Table] {
        if let table = markup as? Markdown.Table { return [table] }
        return markup.children.flatMap { tables(in: $0) }
    }

    /// Whether `line` has the form of a delimiter row, as swift-cmark's `scan_table_start` in `ext_scanners.re` has it.
    ///
    /// - Parameter line: One line, without indentation or line terminator.
    static func isDelimiterRow(_ line: Substring) -> Bool {
        let bytes = Array(line.utf8)
        var index = 0
        func skip(_ byte: Character) -> Bool {
            guard index < bytes.count, bytes[index] == byte.asciiValue else { return false }
            index += 1
            return true
        }
        func skipSpaces() {
            while index < bytes.count, isSpace(bytes[index]) { index += 1 }
        }
        // `table_marker`: white space, an optional colon, dashes, an optional colon and white space.
        func skipMarker() -> Bool {
            skipSpaces()
            _ = skip(":")
            guard skip("-") else { return false }
            while skip("-") {}
            _ = skip(":")
            skipSpaces()
            return true
        }

        _ = skip("|")
        guard skipMarker() else { return false }
        while index < bytes.count && bytes[index] == UInt8(ascii: "|") {
            let pipe = index
            index += 1
            // Without a marker after it, the pipe is the optional one that ends the row.
            if !skipMarker() {
                index = pipe
                break
            }
        }
        _ = skip("|")
        skipSpaces()
        return index == bytes.count
    }
}
