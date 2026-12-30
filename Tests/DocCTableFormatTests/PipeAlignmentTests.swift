import Foundation
import Markdown
import Testing

/// Looks at the golden files themselves, so that a wrong output saved as `expected.md` does not pass.
/// Article: Formatting-Rules.md「列の幅」「スタイル」「入れ子の表」「整形の安全性」
@Suite struct PipeAlignmentTests {
    private static let paths = ["format", "tight", "max-line-width"].flatMap { group in
        Golden.cases(group).map { "\(group)/\($0)" }
    }

    private static func text(_ path: String) throws -> String {
        try String(contentsOf: Golden.fixturesURL.appendingPathComponent(path), encoding: .utf8)
    }

    @Test(arguments: paths)
    func linesUpThePipes(path: String) throws {
        let (tables, mistakes) = FormattedOutput.layout(of: try Self.text("\(path)/expected.md"))
        #expect(tables > 0)
        #expect(mistakes.isEmpty, "\(mistakes.joined(separator: "\n"))")
    }

    @Test(arguments: paths)
    func keepsTheStructureOfTheInput(path: String) throws {
        let outlines = try ["input", "expected"].map {
            let text = try Self.text("\(path)/\($0).md")
            return FormattedOutput.outline(of: Document(parsing: text, options: .parseBlockDirectives))
        }
        #expect(outlines[1] == outlines[0])
    }
}
