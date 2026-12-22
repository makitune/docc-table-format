import Testing

@testable import DocCTableFormat

@Suite struct IgnoreCommentTests {
    static let comment = "<!-- docc-table-ignore -->\n"
    /// A table that formatting would change, with an error and a warning.
    static let table = "| a | b |\n|-|-|\n| ^ | |\n"

    static let ignored: [String] = [
        "\(comment)\(table)",
        "\(comment)\n\n\(table)",
        // A comment ends the paragraph above it.
        "text\n\(comment)\(table)",
        "@A {\n  text\n\n  <!-- docc-table-ignore -->\n  | a | b |\n  |-|-|\n  | ^ | |\n}\n",
        "\(comment)\(table)".replacing("\n", with: "\r\n"),
        "\u{FEFF}\(comment)\(table)",
        // A line with only `|` below the table.
        "\(comment)\(table)|\n| 1 | 2 |\n",
        // Paragraphs that were meant as tables, one of them parsed as a heading.
        "\(comment)| a | b |\n| - |\n",
        "\(comment)| a | b |\n| - |\n---\n",
        // In block quotes and lists.
        "> <!-- docc-table-ignore -->\n> | a | b |\n> |-|-|\n> | ^ | |\n",
        "- <!-- docc-table-ignore -->\n  | a | b |\n  |-|-|\n  | ^ | |\n",
        "- item\n\n  > <!-- docc-table-ignore -->\n  >\n  > | a | b |\n  > |-|-|\n  > | ^ | |\n",
        "> <!-- docc-table-ignore -->\n> | a | b |\n> | - |\n",
    ]

    @Test(arguments: ignored)
    func leavesTheTableAlone(source: String) throws {
        #expect(DocCTableFormat.check(source) == [])
        #expect(try DocCTableFormat.format(source) == source)
    }

    @Test func ignoresOnlyTheTableRightBelow() throws {
        let source = Self.comment + Self.table + "\n" + Self.table
        #expect(DocCTableFormat.check(source).map(\.line) == [8, 8])
        #expect(
            try DocCTableFormat.format(source)
                == Self.comment + Self.table + "\n| a   | b   |\n| --- | --- |\n| ^   |     |\n")
    }

    static let notIgnored: [String] = [
        "\(comment)\ntext\n\n\(table)",
        "\(comment)<!-- other -->\n\(table)",
        "<!-- docc-table-ignore this -->\n\(table)",
        "`<!-- docc-table-ignore -->`\n\n\(table)",
        "\(table)\n\(comment)",
        // The comment must be in the block quote or list item with the table.
        "\(comment)> | a | b |\n> |-|-|\n> | ^ | |\n",
        "> \(comment)\n> | a | b |\n> |-|-|\n> | ^ | |\n",
    ]

    @Test(arguments: notIgnored)
    func checksTheTableOtherwise(source: String) throws {
        #expect(DocCTableFormat.check(source).count == 2)
        #expect(try DocCTableFormat.format(source) != source)
    }
}
