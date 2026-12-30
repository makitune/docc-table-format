import Markdown

extension DocCTableFormat {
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
    static func checkParagraphs(in parsed: ParsedDocument) -> [Diagnostic] {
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
                allTables(in: Document(parsing: changed, options: .parseBlockDirectives)).map {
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
