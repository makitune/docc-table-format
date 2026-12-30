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
                if case .rowSpanWidth(let column, let width, let extendedWidth, let line, let emptyCell) =
                    diagnostic.problem
                {
                    diagnostic.problem = .rowSpanWidth(
                        column: column, width: width, extendedWidth: extendedWidth, extendedLine: fileLines[line - 1],
                        emptyCell: emptyCell)
                }
                if case .rowSpanInsideColumnSpan(
                    let column, let width, let spanColumn, let spanWidth, let line, let emptyCell, let nextJoined) =
                    diagnostic.problem
                {
                    diagnostic.problem = .rowSpanInsideColumnSpan(
                        column: column, width: width, spanColumn: spanColumn, spanWidth: spanWidth,
                        extendedLine: fileLines[line - 1], emptyCell: emptyCell, nextJoined: nextJoined)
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

        // For each column, the row that a `^` in the next row extends, so that a long span is walked up only once.
        // It is the last row above without a `^` there, or the first body row.
        var extendedRows = Array(repeating: 2, count: header.count)
        // For each column, the row that has the text of the cell there in `extendedRows`, which differs when that cell
        // is part of a `^` with a column span.
        var originRows = extendedRows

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
                let above = rows[extendedRows[index]]
                // A `^` below a `^` of the first body row is part of a span that is already reported, and a shorter
                // row above is reported for its count.
                guard index < above.count, above[index].content != "^" else { continue }
                if index > 0 && above[index].isColumnSpan {
                    // The cell to change is in the row with the text, unless the span that covers this column starts in
                    // another column there.
                    var extended = originRows[index]
                    var start = spanStart(of: above, at: index)
                    if !(index < rows[extended].count && spanStart(of: rows[extended], at: index) == start) {
                        extended = extendedRows[index]
                    }
                    start = spanStart(of: rows[extended], at: index)
                    let spanWidth = span(of: rows[extended], at: start)
                    let next = start + spanWidth
                    report(
                        row: row,
                        .rowSpanInsideColumnSpan(
                            column: index + 1, width: span(of: cells, at: index), spanColumn: start + 1,
                            spanWidth: spanWidth,
                            extendedLine: table.firstLine + extended,
                            emptyCell: !sourceRows[extended][index].isColumnSpan,
                            nextJoined: next < cells.count && cells[next].isColumnSpan))
                } else {
                    let width = span(of: cells, at: index)
                    let extendedWidth = span(of: above, at: index)
                    guard width != extendedWidth else { continue }
                    let widerRow = width > extendedWidth ? row : extendedRows[index]
                    report(
                        row: row,
                        .rowSpanWidth(
                            column: index + 1, width: width, extendedWidth: extendedWidth,
                            extendedLine: table.firstLine + extendedRows[index],
                            // As written, before blank cells were taken as `||`.
                            emptyCell: !sourceRows[widerRow][index + min(width, extendedWidth)].isColumnSpan))
                }
            }
            // `| |` looks like `||` but is not part of the cell on its left, so it may be a mistake with or without
            // spans in the table.
            for (index, cell) in sourceRows[row].prefix(header.count).enumerated().dropFirst()
            where cell.isBlank && !cell.isColumnSpan {
                report(row: row, .emptyBodyCell(column: index + 1), severity: .warning)
            }
            for index in extendedRows.indices where !(index < cells.count && cells[index].content == "^") {
                if index < cells.count {
                    // A `^` that starts the span keeps its own entry of `extendedRows`, as it is skipped here.
                    let start = spanStart(of: cells, at: index)
                    originRows[index] = cells[start].content == "^" ? extendedRows[start] : row
                }
                extendedRows[index] = row
            }
        }
        return diagnostics
    }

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
        for table in tables(in: Document(parsing: changed, options: .parseBlockDirectives)) {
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

    /// A paragraph or setext heading with lines that have the form of a delimiter row below a line with another number
    /// of cells.
    struct SuspectParagraph {
        /// A line that has the form of a delimiter row.
        struct DelimiterRow {
            /// The 1-based number of the line.
            var line: Int
            /// The line without its indentation and the markers of the block quotes and list items around it.
            var content: Substring
            var cellCount: Int
            /// The number of cells of the line above.
            var headerCount: Int
        }

        /// In line order, at least one.
        var delimiterRows: [DelimiterRow]
        /// The 1-based number of the first line.
        var firstLine: Int
        /// The 1-based number of the last line of text.
        var lastLine: Int
        /// The underline of a setext heading, without its indentation and the markers around it.
        var underline: Substring?
    }

    /// Finds the paragraphs that were meant to be tables but whose header and delimiter rows have different numbers
    /// of cells, which keeps swift-cmark from parsing them as tables.
    private static func checkParagraphs(in parsed: ParsedDocument) -> [Diagnostic] {
        let source = parsed.source
        // swift-cmark does not try a line indented as code, nor any line of a paragraph after a failed try
        // (`CMARK_NODE__TABLE_VISITED`).
        // A delimiter row of the header's width makes a table only on a line that it tries, so the count is the mistake
        // only if it does.
        // Parsing is the slow part, so each round tries one row of every paragraph that is left.
        // Another round is needed only for a paragraph whose row was not tried and that has one more.
        var diagnostics: [Diagnostic] = []
        var paragraphs = suspectParagraphs(in: parsed)
        var round = 0
        while !paragraphs.isEmpty {
            let (changed, lines) = fittingDelimiterRows(at: round, of: paragraphs, in: source)
            let tableLines = Set(
                tables(in: Document(parsing: changed, options: .parseBlockDirectives)).map {
                    lineNumbers(of: $0).lowerBound + 1
                })
            var left: [SuspectParagraph] = []
            for (paragraph, line) in zip(paragraphs, lines) {
                if tableLines.contains(line) {
                    let row = paragraph.delimiterRows[round]
                    diagnostics.append(
                        Diagnostic(
                            line: row.line - 1, severity: .error,
                            problem: .headerDelimiterCellCount(header: row.headerCount, delimiter: row.cellCount)))
                } else if round + 1 < paragraph.delimiterRows.count {
                    left.append(paragraph)
                }
            }
            paragraphs = left
            round += 1
        }
        return diagnostics
    }

    /// The paragraphs and setext headings of `parsed` that may be tables with a mistake in the delimiter row, in order.
    static func suspectParagraphs(in parsed: ParsedDocument) -> [SuspectParagraph] {
        let document = parsed.document
        let lines = parsed.lines
        lazy var blockStarts = Set(blockStartLines(in: document))
        return paragraphLines(in: document).compactMap { numbers, containers, isHeading, isBelowComment in
            func content(at number: Int) -> Substring {
                self.content(of: lines[number - 1], number: number, in: containers)
            }
            // The first line has no header above it, and the comment leaves out the table that has it as its header.
            let rows = numbers.dropFirst(isBelowComment ? 2 : 1).compactMap {
                number -> SuspectParagraph.DelimiterRow? in
                let row = content(at: number)
                guard row.contains("|") && isDelimiterRow(row) else { return nil }
                let cellCount = cells(of: row).count
                let headerCount = cells(of: content(at: number - 1)).count
                guard headerCount != cellCount else { return nil }
                return .init(line: number, content: row, cellCount: cellCount, headerCount: headerCount)
            }
            guard !rows.isEmpty else { return nil }
            var lastLine = numbers.upperBound
            var underline: Substring?
            if isHeading {
                // The range of a setext heading ends one line below its underline, or at the underline if nothing is
                // below it, so `numbers` may lack the underline.
                let below = content(at: lastLine + 1)
                let endsAtUnderline = !blockStarts.contains(lastLine + 1) && isSetextUnderline(below)
                underline = endsAtUnderline ? below : content(at: lastLine)
                if !endsAtUnderline { lastLine -= 1 }
            }
            return SuspectParagraph(
                delimiterRows: rows, firstLine: numbers.lowerBound, lastLine: lastLine, underline: underline)
        }
    }

    /// The 1-based numbers of the lines that the blocks in `markup` start at.
    private static func blockStartLines(in markup: any Markup) -> [Int] {
        markup.children.filter { $0 is any BlockMarkup }.flatMap {
            ($0.range.map { [$0.lowerBound.line] } ?? []) + blockStartLines(in: $0)
        }
    }

    /// Whether `line`, without its indentation, has the form of the underline of a setext heading.
    private static func isSetextUnderline(_ line: Substring) -> Bool {
        let marks = line.prefix { $0 != " " && $0 != "\t" }
        return !marks.isEmpty && line[marks.endIndex...].allSatisfy { $0 == " " || $0 == "\t" }
            && (marks.allSatisfy { $0 == "=" } || marks.allSatisfy { $0 == "-" })
    }

    /// `source` with one delimiter row of each paragraph as wide as its header, and the 1-based numbers of these rows
    /// in the result.
    ///
    /// A paragraph that becomes a table must not change how the text below the paragraph is parsed, as other paragraphs
    /// are tried there.
    /// The rest of its lines could do so: for one, `<b>` cannot interrupt a paragraph, but below a table it starts an
    /// HTML block, which can hide the start of a code block.
    /// They are left out, not made blank, because a blank line without `>` ends a block quote.
    ///
    /// - Parameter index: The index of the row to change in the delimiter rows of each paragraph, which all have it.
    private static func fittingDelimiterRows(at index: Int, of paragraphs: [SuspectParagraph], in source: String)
        -> (text: String, lines: [Int])
    {
        let sourceLines = sourceLines(of: source)
        var text = ""
        var copied = source.startIndex
        // How many more lines `text` has than the part of `source` that it was made from.
        var addedLines = 0
        var rowLines: [Int] = []
        for paragraph in paragraphs {
            let row = paragraph.delimiterRows[index]
            let line = sourceLines[row.line - 1]
            // swift-markdown takes these lines for the start or end of a code block when it looks for block directives,
            // even where swift-cmark takes them for text, so without them it could miss a directive below.
            // Above the row they are still text of the paragraph.
            let fences = sourceLines[row.line..<paragraph.lastLine].filter {
                let content = withoutIndentation($0)
                return content.hasPrefix("```") || content.hasPrefix("~~~")
            }
            let fenceText = fences.map { $0 + "\n" }.joined()
            let indentation = line[..<row.content.startIndex]
            let header = sourceLines[row.line - 2]
            // The first line may have the marker of a list item, so nothing can go above it.
            // A line with `@` or `}` may be text only because swift-markdown takes it to be in a code block.
            let staysBelowFences =
                row.line - 1 > paragraph.firstLine && !["@", "}"].contains(withoutIndentation(header).first)
            if staysBelowFences {
                text += source[copied..<header.startIndex] + fenceText + source[header.startIndex..<line.startIndex]
            } else {
                text += source[copied..<line.startIndex]
                if !fences.isEmpty {
                    // Put the lines below the header, and another header below them.
                    text += fenceText + indentation + "|" + String(repeating: " h |", count: row.headerCount) + "\n"
                    addedLines += 1
                }
            }
            text += indentation + "|" + String(repeating: " - |", count: row.headerCount)
            addedLines += fences.count
            rowLines.append(row.line + addedLines)
            addedLines -= paragraph.lastLine - row.line
            copied = sourceLines[paragraph.lastLine - 1].endIndex
            if let underline = paragraph.underline {
                // Any line can follow a heading, and right below a table it would be a row.
                // `---` is a thematic break below a table, and still an underline below a paragraph.
                text += source[copied..<underline.startIndex] + "---"
                copied = underline.endIndex
            }
        }
        text += source[copied...]
        return (text, rowLines)
    }

    /// The 1-based numbers of the text lines of each paragraph and setext heading, which swift-cmark parses as a
    /// paragraph until it finds the underline, with the block quotes and list items that it is in, outermost first,
    /// whether it is a heading, whose lines may include the underline, and whether it is right below the comment
    /// `<!-- docc-table-ignore -->`, which leaves out the paragraph that it starts with as a table, and only that one.
    ///
    /// - Parameter isBelowComment: Whether `markup` is right below the comment.
    private static func paragraphLines(
        in markup: any Markup, containers: [Container] = [], isBelowComment: Bool = false
    ) -> [(lines: ClosedRange<Int>, containers: [Container], isHeading: Bool, isBelowComment: Bool)] {
        // A paragraph that swift-cmark split from the table below it has no range.
        if let range = markup.range, markup is Paragraph || markup is Heading {
            let first = range.lowerBound.line
            // The range of a setext heading ends at its underline or one line below it.
            let last = markup is Heading ? range.upperBound.line - 1 : range.upperBound.line
            return first < last ? [(first...last, containers, markup is Heading, isBelowComment)] : []
        }
        let containers = adding(markup, to: containers)
        return childrenBelowComment(of: markup).flatMap {
            paragraphLines(in: $0.child, containers: containers, isBelowComment: $0.isBelowComment)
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
