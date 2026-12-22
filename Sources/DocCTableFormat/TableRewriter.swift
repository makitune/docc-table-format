import Foundation
import Markdown

extension DocCTableFormat {
    /// A table and the source lines it was parsed from.
    struct SourceTable {
        var table: Markdown.Table
        /// The header, delimiter and body lines, without indentation, byte order mark or line terminators.
        /// Trailing spaces are kept.
        ///
        /// Build the output and take positions from these lines, not from `table`.
        /// `table` drops the cells beyond the header's width.
        /// With paragraph text right above it, its range starts at that paragraph and the columns of its header cells
        /// are wrong (observed in swift-markdown 0.9.0).
        var lines: [Substring]
        /// The 1-based number of the header line among the lines of ``DocCTableFormat/sourceLines(of:)``.
        var firstLine: Int
    }

    /// Rewrites the tables of `source` and leaves every other byte as it was.
    ///
    /// Tables right below the comment `<!-- docc-table-ignore -->` are not rewritten.
    /// Tables in block quotes and lists are not rewritten yet.
    ///
    /// - Parameter transform: Returns one replacement line, without a line terminator, for each line of the table.
    ///   Keeping the count lets every line keep its indentation and terminator; anything else stops the program.
    static func rewriteTables(in source: String, _ transform: (SourceTable) -> [String]) -> String {
        rewriteTables(in: source) { table, _ in transform(table) }
    }

    /// Rewrites the tables of `source` as ``rewriteTables(in:_:)`` does, and can replace their indentation too.
    ///
    /// - Parameter transform: Also gets the indentation of each line of the table, byte order mark included, which
    ///   stays as it is unless `transform` changes it.
    static func rewriteTables(in source: String, _ transform: (SourceTable, inout [String]) -> [String]) -> String {
        // Cell spans are always on in swift-markdown, so they need no option.
        let document = Document(parsing: source, options: .parseBlockDirectives)
        let lines = sourceLines(of: source)

        var result = ""
        var copied = source.startIndex
        for table in tables(in: document) {
            let numbers = lineNumbers(of: table)
            let contents = numbers.map { withoutIndentation(lines[$0 - 1]) }
            var indentations = zip(numbers, contents).map { number, content in
                String(lines[number - 1][..<content.startIndex])
            }
            let replacements = transform(
                SourceTable(table: table, lines: contents, firstLine: numbers.lowerBound), &indentations)
            // `fatalError`, not `precondition`: a release build drops the message of a `precondition`.
            guard replacements.count == contents.count, indentations.count == contents.count,
                !replacements.joined().contains(where: \.isNewline), !indentations.joined().contains(where: \.isNewline)
            else {
                fatalError("a table must keep its number of lines")
            }
            for (index, content) in contents.enumerated() {
                result += source[copied..<lines[numbers.lowerBound - 1 + index].startIndex]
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

    private static func tables(in markup: any Markup) -> [Markdown.Table] {
        // Lines of a quoted or listed table start with markers that must not be part of the table.
        if markup is BlockQuote || markup is ListItem { return [] }
        if let table = markup as? Markdown.Table { return [table] }
        return childrenNotIgnored(of: markup).flatMap { tables(in: $0) }
    }

    /// The children of `markup` without each table, or paragraph that may be meant as one, right below the comment
    /// `<!-- docc-table-ignore -->`.
    static func childrenNotIgnored(of markup: any Markup) -> [any Markup] {
        var isBelowComment = false
        return markup.children.filter { child in
            defer {
                isBelowComment =
                    (child as? HTMLBlock)?.rawHTML.trimmingCharacters(in: .whitespacesAndNewlines)
                    == "<!-- docc-table-ignore -->"
            }
            // An underline turns a paragraph into a heading.
            return !(isBelowComment && (child is Markdown.Table || child is Paragraph || child is Heading))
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
