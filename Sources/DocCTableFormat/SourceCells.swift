extension DocCTableFormat {
    /// A cell of a source line, as swift-cmark's `row_from_string` in `extensions/table.c` splits it.
    struct SourceCell: Equatable {
        /// The cell's text without surrounding white space, with its escapes as written.
        ///
        /// It shares indices with the line it came from, so its bounds give the cell's position in that line.
        var content: Substring
        /// Whether nothing at all stands between the pipes around the cell, as in the second cell of `| a || b |`.
        ///
        /// In any but the first cell this is a column span.
        /// swift-cmark does not span a first cell, which then disappears from the output.
        /// `| |` holds an empty cell, not a span.
        var isColumnSpan: Bool

        /// Whether the cell is empty or holds only white space, full width spaces (U+3000) included.
        ///
        /// `content` keeps the full width spaces, as swift-cmark does, but they are as hard to see as other spaces.
        var isBlank: Bool {
            content.unicodeScalars.allSatisfy { $0 == "\u{3000}" || $0.isASCII && isSpace(UInt8($0.value)) }
        }
    }

    /// Splits a table line into its cells, as swift-cmark does, for a check to count them and a rewrite to keep them.
    ///
    /// It works on header, delimiter and body rows, and on any paragraph line that may look like one.
    /// Unlike the parsed table, it keeps the cells beyond the header's width.
    /// A pipe splits cells inside code spans too, and a pipe right after a backslash does not split them.
    /// A cell that is exactly `^` is a row span; this function leaves that to its callers.
    ///
    /// - Parameter line: One line, without indentation or line terminator.
    static func cells(of line: Substring) -> [SourceCell] {
        let bytes = line.utf8
        var cells: [SourceCell] = []
        // The optional leading pipe and the white space after it.
        var offset = pipeEnd(in: bytes, from: bytes.startIndex)
        while offset < bytes.endIndex {
            let contentEnd = cellEnd(in: bytes, from: offset)
            let next = pipeEnd(in: bytes, from: contentEnd)
            cells.append(
                SourceCell(
                    content: trimmed(line[offset..<contentEnd]),
                    // An empty cell right after a pipe: `pipeEnd` took no white space before it.
                    isColumnSpan: contentEnd == offset && offset > bytes.startIndex
                        && bytes[bytes.index(before: offset)] == UInt8(ascii: "|")))
            // Without a pipe after it, the cell ran to the end of the line.
            if next == contentEnd { break }
            offset = next
        }
        return cells
    }

    /// The cells of a body row with each blank cell after the first one taken as a column span.
    ///
    /// A blank cell there is likely meant as `||`.
    /// The check looks at the spans this way, and formatting writes them so.
    static func joiningBlankCells(_ cells: [SourceCell]) -> [SourceCell] {
        var cells = cells
        for index in cells.indices.dropFirst() where cells[index].isBlank {
            cells[index].isColumnSpan = true
        }
        return cells
    }

    /// Whether `line` is a single `|` with at most white space after it, which ends a table instead of making a row.
    ///
    /// `| |` and `||` are rows with one empty cell.
    ///
    /// - Parameter line: One line, without indentation or line terminator.
    static func isPipeOnly(_ line: Substring) -> Bool {
        // A line that swift-cmark splits into no cells, unlike a blank line, has a pipe.
        line.contains("|") && cells(of: line).isEmpty
    }

    /// The end of a pipe and the white space after it, or `start` when no pipe is there (`table_cell_end`).
    private static func pipeEnd(in bytes: Substring.UTF8View, from start: String.Index) -> String.Index {
        guard start < bytes.endIndex, bytes[start] == UInt8(ascii: "|") else { return start }
        var index = bytes.index(after: start)
        while index < bytes.endIndex, isSpace(bytes[index]) { index = bytes.index(after: index) }
        return index
    }

    /// The end of a cell's text: the next pipe without a backslash right before it, or the end of the line.
    ///
    /// swift-cmark's `table_cell` takes a backslash and a punctuation character as one, but it also takes a backslash
    /// alone, and it takes the longest match, so a backslash before a pipe always escapes it, even in `\\|`.
    private static func cellEnd(in bytes: Substring.UTF8View, from start: String.Index) -> String.Index {
        var index = start
        while index < bytes.endIndex,
            bytes[index] != UInt8(ascii: "|")
                || (index > start && bytes[bytes.index(before: index)] == UInt8(ascii: "\\"))
        {
            index = bytes.index(after: index)
        }
        return index
    }

    /// The text without the white space around it, which swift-cmark trims from a cell.
    private static func trimmed(_ text: Substring) -> Substring {
        let bytes = text.utf8
        guard let first = bytes.firstIndex(where: { !isWhiteSpace($0) }),
            let last = bytes.lastIndex(where: { !isWhiteSpace($0) })
        else { return text[text.endIndex...] }
        return text[first..<bytes.index(after: last)]
    }

    /// `spacechar` in swift-cmark's scanners.
    static func isSpace(_ byte: UInt8) -> Bool {
        byte == 0x20 || byte == 0x09 || byte == 0x0B || byte == 0x0C
    }

    /// `cmark_isspace`, which `cmark_strbuf_trim` uses.
    private static func isWhiteSpace(_ byte: UInt8) -> Bool {
        isSpace(byte) || byte == 0x0A || byte == 0x0D
    }
}
