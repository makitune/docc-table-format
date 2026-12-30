import Foundation
import Testing

@testable import DocCTableFormat

/// Article: Formatting-Rules.md「列の幅」
@Suite struct PipeAlignmentTests {
    /// The display columns of the pipes that split cells, taking only the last pipe of a column span `||`.
    private static func pipeColumns(of line: Substring) -> Set<Int> {
        var columns: Set<Int> = []
        var column = 0
        var previous: Character?
        for (character, next) in zip(line, line.dropFirst().map(Optional.some) + [nil]) {
            if character == "|" && previous != "\\" && next != "|" { columns.insert(column) }
            column += String(character).displayWidth
            previous = character
        }
        return columns
    }

    /// Whether the line is a delimiter row after the markers of block quotes and lists, if any.
    private static func isDelimiterRow(_ line: Substring) -> Bool {
        // A line with only `|` has no dash.
        line.contains("|") && line.contains("-") && line.drop { $0 != "|" }.allSatisfy { "|-: ".contains($0) }
    }

    /// Those pipes stand where the delimiter row, which has one for each column, has one.
    ///
    /// The columns count from the start of the line, markers included, since those are where the pipes show.
    @Test(
        arguments: ["tight", "max-line-width"].flatMap { group in
            Golden.cases(group).map { "\(group)/\($0)" }
        } + ["format/nested-quote", "format/nested-list"])
    func linesUpThePipes(path: String) throws {
        let url = Golden.fixturesURL.appendingPathComponent("\(path)/expected.md")
        let lines = try String(contentsOf: url, encoding: .utf8).split(omittingEmptySubsequences: false) { $0 == "\n" }
        // A table runs from the line above its delimiter row to a line without a pipe or the next table.
        let delimiters = lines.indices.filter { Self.isDelimiterRow(lines[$0]) }
        #expect(!delimiters.isEmpty)
        for delimiter in delimiters {
            let boundaries = Self.pipeColumns(of: lines[delimiter])
            var index = delimiter - 1
            while index < lines.count, lines[index].contains("|"),
                index < delimiter || !delimiters.contains(index + 1)
            {
                #expect(Self.pipeColumns(of: lines[index]).isSubset(of: boundaries), "\(lines[index])")
                index += 1
            }
        }
    }
}
