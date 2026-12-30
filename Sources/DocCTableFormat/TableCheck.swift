import Markdown

extension DocCTableFormat {
    /// Finds the table mistakes in `source` that DocC would render without a complaint, in line order.
    ///
    /// A table right below the comment `<!-- docc-table-ignore -->` is not checked, with or without blank lines between
    /// them.
    public static func check(_ source: String) -> [Diagnostic] {
        let parsed = ParsedDocument(source)
        return check(parsed, tabbed: tabbedValues(in: parsed))
    }

    /// Finds the mistakes of ``check(_:)`` in a parsed document.
    static func check(_ parsed: ParsedDocument, tabbed: [Int: [TabbedCell]]) -> [Diagnostic] {
        var diagnostics = parsed.tables.flatMap { check($0, tabbed: tabbed) }
        diagnostics += checkLines(below: parsed)
        diagnostics += checkParagraphs(in: parsed)
        guard !diagnostics.isEmpty else { return [] }
        let fileLines = fileLineNumbers(of: parsed.source)
        // Sort by line and keep the order of the diagnostics on one line.
        // Sort before changing the numbers, because several lines of swift-markdown can be one line of the file.
        return diagnostics.enumerated()
            .sorted { ($0.element.line, $0.offset) < ($1.element.line, $1.offset) }
            .map { _, diagnostic in
                var diagnostic = diagnostic
                diagnostic.line = fileLines[diagnostic.line - 1]
                switch diagnostic.problem {
                case .rowSpanInsideColumnSpan(var mistake):
                    mistake.extendedLine = fileLines[mistake.extendedLine - 1]
                    diagnostic.problem = .rowSpanInsideColumnSpan(mistake)
                case .rowSpanWidth(var mistake):
                    mistake.extendedLine = fileLines[mistake.extendedLine - 1]
                    diagnostic.problem = .rowSpanWidth(mistake)
                default: break
                }
                return diagnostic
            }
    }

    /// Checks the header, the number of cells in each body row, empty body cells and the cell spans.
    ///
    /// The spans are checked with each empty body cell after the first one taken as `||`.
    ///
    /// - Parameter tabbed: The cells with a tab in a value, from ``tabbedValues(in:)``, by the first line of their table.
    static func check(_ table: SourceTable, tabbed: [Int: [TabbedCell]]) -> [Diagnostic] {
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

        for cell in tabbed[table.firstLine] ?? [] {
            report(row: cell.row, .tabInValue(column: cell.column))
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

        var rowSpans = RowSpanChecker(rows: rows, sourceRows: sourceRows, firstLine: table.firstLine)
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
                if let problem = rowSpans.problem(row: row, column: index) { report(row: row, problem) }
            }
            // `| |` looks like `||` but is not part of the cell on its left, so it may be a mistake with or without
            // spans in the table.
            for (index, cell) in sourceRows[row].prefix(header.count).enumerated().dropFirst()
            where cell.isBlank && !cell.isColumnSpan {
                report(row: row, .emptyBodyCell(column: index + 1), severity: .warning)
            }
            rowSpans.finish(row: row)
        }
        return diagnostics
    }

    /// Finds the lines with only `|` below the delimiter row of a table.
    ///
    /// swift-cmark ends the table at such a line, so it and the rows after it are only in the source lines.
    /// They are in the paragraph that starts right below the table, and the search stops where that paragraph does: the
    /// lines of a code block or an HTML block that interrupts it are not rows meant for the table.
    private static func checkLines(below parsed: ParsedDocument) -> [Diagnostic] {
        let tables = parsed.tables
        let sourceLines = parsed.lines
        let headerLines = Set(tables.map(\.firstLine))
        let paragraphEnds = paragraphEnds(in: parsed.document)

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

    /// The tables in `markup`, also those below the comment `<!-- docc-table-ignore -->`.
    static func allTables(in markup: any Markup) -> [Markdown.Table] {
        if let table = markup as? Markdown.Table { return [table] }
        return markup.children.flatMap { allTables(in: $0) }
    }
}
