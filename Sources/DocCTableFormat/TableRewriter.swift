import Foundation
import Markdown

extension DocCTableFormat {
    /// A table and the source lines it was parsed from.
    struct SourceTable {
        var table: Markdown.Table
        /// The header, delimiter and body lines, without the markers of ``containers``, indentation, byte order mark or
        /// line terminators.
        /// Trailing spaces are kept.
        ///
        /// Build the output and take positions from these lines, not from `table`.
        /// `table` drops the cells beyond the header's width.
        /// With paragraph text right above it, its range starts at that paragraph and the columns of its header cells
        /// are wrong (observed in swift-markdown 0.9.0).
        var lines: [Substring]
        /// The 1-based number of the header line among the lines of ``DocCTableFormat/sourceLines(of:)``.
        var firstLine: Int
        /// The block quotes and list items that the table is in, outermost first.
        var containers: [Container]
    }

    /// A document parsed once, for a check and a rewrite of it to share, as parsing takes most of their time.
    // `@unchecked`: swift-markdown's types are not `Sendable`, but nothing changes a tree after it is parsed (checked in
    // swift-markdown 0.9.0).
    struct ParsedDocument: @unchecked Sendable {
        let source: String
        let document: Document
        /// The lines of ``DocCTableFormat/sourceLines(of:)``.
        let lines: [Substring]
        /// The tables except those right below the comment `<!-- docc-table-ignore -->`, in order.
        let tables: [SourceTable]

        init(_ source: String) {
            self.source = source
            // Cell spans are always on in swift-markdown, so they need no option.
            document = Document(parsing: source, options: .parseBlockDirectives)
            let lines = DocCTableFormat.sourceLines(of: source)
            self.lines = lines
            tables = DocCTableFormat.tables(in: document).map { table, containers in
                let numbers = DocCTableFormat.lineNumbers(of: table)
                let contents = numbers.map {
                    DocCTableFormat.content(of: lines[$0 - 1], number: $0, in: containers)
                }
                return SourceTable(table: table, lines: contents, firstLine: numbers.lowerBound, containers: containers)
            }
        }
    }

    /// A block whose lines start with a marker before the text in it.
    enum Container: Equatable {
        /// A block quote, whose lines start with `>`.
        case blockQuote
        /// A list item, whose first line starts with its bullet or number, and its checkbox if it has one.
        case listItem(firstLine: Int, hasCheckbox: Bool)
    }

    /// Rewrites the tables of `source` and leaves every other byte as it was.
    ///
    /// Tables right below the comment `<!-- docc-table-ignore -->` are not rewritten.
    /// Tables in block quotes and lists are rewritten after the markers that start their lines.
    ///
    /// - Parameter transform: Returns one replacement line, without a line terminator, for each line of the table.
    ///   Keeping the count lets every line keep its indentation and terminator; anything else stops the program.
    static func rewriteTables(in source: String, _ transform: (SourceTable) -> [String]) -> String {
        rewriteTables(in: source) { table, _ in transform(table) }
    }

    /// Rewrites the tables of `source` as ``rewriteTables(in:_:)`` does, and can replace their indentation too.
    ///
    /// - Parameter transform: Also gets the indentation of each line of the table, with the markers of the block quotes
    ///   and list items around it and the byte order mark, which stays as it is unless `transform` changes it.
    static func rewriteTables(in source: String, _ transform: (SourceTable, inout [String]) -> [String]) -> String {
        rewriteTables(in: ParsedDocument(source), transform)
    }

    /// Rewrites the tables of a parsed document as the other two do.
    static func rewriteTables(in parsed: ParsedDocument, _ transform: (SourceTable, inout [String]) -> [String])
        -> String
    {
        let source = parsed.source
        let lines = parsed.lines

        var result = ""
        var copied = source.startIndex
        for table in parsed.tables {
            let contents = table.lines
            var indentations = contents.enumerated().map { index, content in
                String(lines[table.firstLine - 1 + index][..<content.startIndex])
            }
            let replacements = transform(table, &indentations)
            // `fatalError`, not `precondition`: a release build drops the message of a `precondition`.
            guard replacements.count == contents.count, indentations.count == contents.count,
                !replacements.joined().contains(where: \.isNewline), !indentations.joined().contains(where: \.isNewline)
            else {
                fatalError("a table must keep its number of lines")
            }
            for (index, content) in contents.enumerated() {
                result += source[copied..<lines[table.firstLine - 1 + index].startIndex]
                result += indentations[index]
                result += replacements[index]
                copied = content.endIndex
            }
        }
        result += source[copied...]
        return result
    }

    /// The lines of `source`, split as swift-markdown does when it parses block directives, so that line numbers agree.
    static func sourceLines(of source: String) -> [Substring] {
        source.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
    }

    /// The 1-based number in the file, as editors and GitHub count, of the line that each of ``sourceLines(of:)`` is in.
    ///
    /// swift-markdown also starts a new line at characters such as a form feed and `U+2028`.
    static func fileLineNumbers(of source: String) -> [Int] {
        var number = 1
        return sourceLines(of: source).map { line in
            defer {
                if line.endIndex < source.endIndex, source[line.endIndex].isMarkdownLineEnding { number += 1 }
            }
            return number
        }
    }

    /// The line without its indentation or byte order mark.
    static func withoutIndentation(_ line: Substring) -> Substring {
        // Drop scalars, not characters: a combining mark right after the indentation joins it in one `Character`.
        Substring(line.unicodeScalars.drop { $0 == " " || $0 == "\t" || $0 == "\u{FEFF}" })
    }

    /// The text of a line, without the markers of `containers`, its indentation or a byte order mark.
    ///
    /// - Parameters:
    ///   - number: The 1-based number of the line, which tells whether it is the first line of a list item.
    ///   - containers: The block quotes and list items that the line is in, outermost first.
    static func content(of line: Substring, number: Int, in containers: [Container]) -> Substring {
        // Drop scalars, not characters: a combining mark right after the indentation joins it in one `Character`.
        var rest = line.unicodeScalars[...]
        func dropSpaces() { rest = rest.drop { $0 == " " || $0 == "\t" || $0 == "\u{FEFF}" } }
        for container in containers {
            dropSpaces()
            switch container {
            case .blockQuote:
                // A line below a table, which may be out of the quote, may have no `>`.
                if rest.first == ">" { rest = rest.dropFirst() }
            case .listItem(let firstLine, let hasCheckbox):
                // The other lines of a list item have only indentation.
                guard number == firstLine else { continue }
                // A bullet, or a number and `.` or `)`.
                rest = rest.drop { "0"..."9" ~= $0 }.dropFirst()
                if hasCheckbox {
                    dropSpaces()
                    // `[ ]`, `[x]` or `[X]`.
                    rest = rest.dropFirst(3)
                }
            }
        }
        return withoutIndentation(Substring(rest))
    }

    /// The tables in `markup`, each with the block quotes and list items that it is in, outermost first.
    fileprivate static func tables(in markup: any Markup, containers: [Container] = [])
        -> [(table: Markdown.Table, containers: [Container])]
    {
        if let table = markup as? Markdown.Table { return [(table, containers)] }
        let containers = adding(markup, to: containers)
        return childrenBelowComment(of: markup).filter { !($0.isBelowComment && $0.child is Markdown.Table) }
            .flatMap { tables(in: $0.child, containers: containers) }
    }

    /// `containers` with `markup` after them if it is a block quote or a list item, whose markers start the lines in it.
    static func adding(_ markup: any Markup, to containers: [Container]) -> [Container] {
        if markup is BlockQuote { return containers + [.blockQuote] }
        guard let item = markup as? ListItem else { return containers }
        // swift-cmark gives every list item a position; without one, no line is taken for the first.
        let firstLine = item.range?.lowerBound.line ?? 0
        return containers + [.listItem(firstLine: firstLine, hasCheckbox: item.checkbox != nil)]
    }

    /// The children of `markup`, each with whether it is right below the comment `<!-- docc-table-ignore -->`.
    static func childrenBelowComment(of markup: any Markup) -> [(child: any Markup, isBelowComment: Bool)] {
        var isBelowComment = false
        return markup.children.map { child in
            defer {
                isBelowComment =
                    (child as? HTMLBlock)?.rawHTML.trimmingCharacters(in: .whitespacesAndNewlines)
                    == "<!-- docc-table-ignore -->"
            }
            return (child, isBelowComment)
        }
    }

    /// The 1-based numbers of the lines from the header to the last row.
    static func lineNumbers(of table: Markdown.Table) -> ClosedRange<Int> {
        // Count from the end of the table, which has a line for each body row below the header and delimiter rows.
        // With paragraph text right above, `table.range` starts at that paragraph, and in an indented table, a row on a
        // line shorter than the indentation has no range.
        guard let last = table.range?.upperBound.line else {
            // Skipping the table would let it pass a check unseen.
            // `fatalError` keeps the message in a release build, which `preconditionFailure` drops.
            fatalError("a table has no source position")
        }
        return (last - table.body.childCount - 1)...last
    }
}

extension Character {
    /// Whether this is one of the line endings of CommonMark.
    package var isMarkdownLineEnding: Bool { self == "\n" || self == "\r\n" || self == "\r" }
}
