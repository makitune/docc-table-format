import DocCTableFormat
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

    /// Each group with the options that its files are formatted with.
    @Test(
        arguments: [("format", .init()), ("tight", .init(style: .tight)), ("max-line-width", .init(maxLineWidth: 20))]
            as [(String, DocCTableFormat.FormatOptions)])
    func linesUpThePipes(group: String, options: DocCTableFormat.FormatOptions) throws {
        for name in Golden.cases(group) {
            let input = try Self.text("\(group)/\(name)/input.md")
            let expected = try Self.text("\(group)/\(name)/expected.md")
            let (tables, mistakes) = FormattedOutput.layout(of: expected, from: input, options: options)
            #expect(tables > 0, "\(name)")
            #expect(mistakes.isEmpty, "\(name)\n\(mistakes.joined(separator: "\n"))")
        }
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
