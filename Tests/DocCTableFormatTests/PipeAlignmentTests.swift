import Foundation
import Testing

@testable import DocCTableFormat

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

    /// Those pipes stand where the delimiter row, which has one for each column, has one.
    @Test(
        arguments: ["tight", "max-line-width"].flatMap { group in
            Golden.cases(group).map { "\(group)/\($0)" }
        })
    func linesUpThePipes(path: String) throws {
        let url = Golden.fixturesURL.appendingPathComponent("\(path)/expected.md")
        let lines = try String(contentsOf: url, encoding: .utf8).split(omittingEmptySubsequences: false) { $0 == "\n" }
        let tables = lines.split { !$0.drop { $0 == " " }.hasPrefix("|") }
        #expect(!tables.isEmpty)
        for table in tables {
            let boundaries = Self.pipeColumns(of: table[table.startIndex + 1])
            for line in table {
                #expect(Self.pipeColumns(of: line).isSubset(of: boundaries), "\(line)")
            }
        }
    }
}
