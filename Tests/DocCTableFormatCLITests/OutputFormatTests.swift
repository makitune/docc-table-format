import DocCTableFormat
import Foundation
import Testing

@testable import docc_table_format

/// The `--output-format` of `lint`.
/// Article: Output-And-Exit-Codes.md の「出力形式を選ぶ」から「整形の差分だけを見る」まで
@Suite struct OutputFormatTests {
    static let loose = CommandTests.loose
    static let withError = CommandTests.withError

    @Test func textIsTheDefault() throws {
        let workspace = try Workspace(["a.md": Self.withError])
        let text = try workspace.run("lint", "--output-format", "text", "a.md")
        #expect(text == (try workspace.run("lint", "a.md")))
    }

    @Test func jsonShowsTheFindingsOfEachFile() throws {
        let workspace = try Workspace(["a.md": Self.withError, "b.md": CommandTests.formatted, "c.md": Self.loose])
        let output = try workspace.run("lint", "--output-format", "json", "a.md", "b.md", "c.md")
        #expect(output.status == 1)
        #expect(output.standardError == "")
        #expect(
            output.standardOutput == """
                [
                  {
                    "changes" : [

                    ],
                    "diagnostics" : [
                      {
                        "column" : 1,
                        "line" : 3,
                        "message" : "Cell 1 of the first body row is `^`, which would span into the header.",
                        "problem" : "rowSpanInFirstBodyRow",
                        "severity" : "error"
                      }
                    ],
                    "path" : "a.md"
                  },
                  {
                    "changes" : [
                      {
                        "count" : 3,
                        "line" : 3,
                        "new" : [
                          "| a   | b   |",
                          "| --- | --- |",
                          "| 長い     ||"
                        ],
                        "old" : [
                          "| a | b |",
                          "|-|-|",
                          "| 長い || "
                        ]
                      }
                    ],
                    "diagnostics" : [

                    ],
                    "path" : "c.md"
                  }
                ]

                """)
    }

    @Test func jsonShowsATableThatCannotBeFormatted() throws {
        let output = try Workspace(["a.md": CommandTests.unformattable]).run("lint", "--output-format", "json", "a.md")
        #expect(output.status == 1)
        let files = try #require(
            JSONSerialization.jsonObject(with: Data(output.standardOutput.utf8)) as? [[String: Any]])
        let error = try #require(files.first?["formatError"] as? [String: Any])
        #expect(error["line"] as? Int == 4)
        #expect((error["message"] as? String)?.hasPrefix("Formatting the table that starts here") == true)
        #expect((files.first?["changes"] as? [Any])?.isEmpty == true)
    }

    @Test func jsonIsAnEmptyArrayWithoutFindings() throws {
        let output = try Workspace(["a.md": CommandTests.formatted]).run("lint", "--output-format", "json", "a.md")
        #expect(output == .init(status: 0, standardOutput: "[\n\n]\n", standardError: ""))
    }

    @Test func jsonStaysValidWhenAFileCannotBeRead() throws {
        let output = try Workspace(["a.md": Self.withError]).run(
            "lint", "--output-format", "json", "a.md", "missing.md")
        #expect(output.status == 2)
        #expect(output.standardError.hasPrefix("missing.md: error:"))
        let files = try #require(
            JSONSerialization.jsonObject(with: Data(output.standardOutput.utf8)) as? [[String: Any]])
        #expect(files.count == 1)
    }

    @Test(arguments: ["json", "github", "diff"])
    func errorsOfInputsGoToTheStandardError(format: String) throws {
        let output = try Workspace(["empty/a.txt": ""])
            .run("lint", "--output-format", format, "missing.md", "x*.md", "empty")
        #expect(output.status == 2)
        #expect(!output.standardOutput.contains("error"))
        let errors = output.standardError.split(separator: "\n").map { $0.prefix { $0 != ":" } }
        #expect(errors == ["missing.md", "x*.md", "empty"])
    }

    @Test func diffLeavesOutCarriageReturns() throws {
        let output = try Workspace(["a.md": "| a |\r\n|-|\r\n"]).run("lint", "--output-format", "diff", "a.md")
        #expect(output.standardOutput.hasPrefix("--- a.md\n"))
        #expect(!output.standardOutput.utf8.contains(UInt8(ascii: "\r")))
    }

    @Test func githubAnnotatesTheLines() throws {
        let source = "| a   | b   |\n| --- | --- |\n| 1   |     |\n| 2   | 3 |\n"
        let output = try Workspace(["a.md": source]).run("lint", "--output-format", "github", "a.md")
        #expect(output.status == 1)
        #expect(
            output.standardOutput == """
                ::warning file=a.md,line=3::Cell 2 is empty. In a table without errors, formatting makes it `||`, which joins it to the cell on its left. To keep it apart, write `-` or `&nbsp;` in it.
                ::error file=a.md,line=3,endLine=4::Formatting would change these lines. Run `docc-table-format format --write`.

                """)
    }

    @Test func githubAnnotatesAnError() throws {
        let output = try Workspace(["a.md": Self.withError]).run("lint", "--output-format", "github", "a.md")
        #expect(
            output.standardOutput
                == "::error file=a.md,line=3::Cell 1 of the first body row is `^`, which would span into the header.\n")
    }

    @Test func githubAnnotatesATableThatCannotBeFormatted() throws {
        let output = try Workspace(["a.md": CommandTests.unformattable]).run(
            "lint", "--output-format", "github", "a.md")
        #expect(output.standardOutput.hasPrefix("::error file=a.md,line=4::Formatting the table that starts here"))
    }

    @Test func githubEscapesWhatWouldChangeTheCommand() throws {
        let line = CheckReport(
            source: "x", diagnostics: [.init(line: 2, severity: .error, problem: .pipeOnlyLine)],
            formatted: .success("x")
        )
        .annotations(path: "d:1,2%\r\n/a.md")
        #expect(line.hasPrefix("::error file=d%3A1%2C2%25%0D%0A/a.md,line=2::"))
    }

    @Test func githubPrintsNothingWithoutFindings() throws {
        let output = try Workspace(["a.md": CommandTests.formatted]).run("lint", "--output-format", "github", "a.md")
        #expect(output == .init(status: 0, standardOutput: "", standardError: ""))
    }

    /// Editors and GitHub do not start a new line at a form feed.
    @Test func countsTheLinesOfTheFile() throws {
        let workspace = try Workspace(["a.md": "a\u{0C}b\r\nc\u{2028}\n\n| a |\n|-|\n|long|\n"])
        let text = try workspace.run("lint", "a.md").standardOutput
        #expect(text.hasPrefix("a.md:4: warning: Formatting would change lines 4 to 6."))
        let github = try workspace.run("lint", "--output-format", "github", "a.md").standardOutput
        #expect(github.hasPrefix("::error file=a.md,line=4,endLine=6::"))
        let json = try workspace.run("lint", "--output-format", "json", "a.md").standardOutput
        #expect(json.contains("\"line\" : 4,"))
    }

    @Test func splitsLinesAtEachLineEnding() {
        let report = CheckReport(
            source: "a\rb\r\nc\n\u{301}d\r\r\ne\n\rf\r", diagnostics: [],
            formatted: .success("a\rB\r\nc\n\u{301}D\r\r\nE\n\rF\r"))
        #expect(
            report.hunks == [
                .init(line: 2, old: ["b"], new: ["B"]),
                .init(line: 4, old: ["\u{301}d"], new: ["\u{301}D"]),
                .init(line: 6, old: ["e"], new: ["E"]),
                .init(line: 8, old: ["f"], new: ["F"]),
            ])
    }

    @Test func jsonNamesATabInAValueWithItsColumn() throws {
        let source = "| a   | b   |\n| --- | --- |\n| x | [x](<p\tq>) |\n"
        let json = try Workspace(["a.md": source]).run("lint", "--output-format", "json", "a.md").standardOutput
        #expect(json.contains("\"problem\" : \"tabInValue\""))
        #expect(json.contains("\"column\" : 2"))
    }

    /// Other tools read these names, so they must stay as the article on the problems lists them.
    @Test func jsonNamesEveryProblem() throws {
        let source = """
            | a | b |
            | - |

            | ^ | |
            | - | - |
            | ^ | |

            | a | b | c |
            | - | - | - |
            | 1 | 2 |
            | | 2 | 3 |
            | x || 3 |
            | ^ | y | 3 |

            | a | b | c |
            | - | - | - |
            | x || 3 |
            | 1 | ^ | [x](<p\tq>) |
            |

            """
        let output = try Workspace(["a.md": source]).run("lint", "--output-format", "json", "a.md")
        let files = try #require(
            JSONSerialization.jsonObject(with: Data(output.standardOutput.utf8)) as? [[String: Any]])
        let diagnostics = try #require(files.first?["diagnostics"] as? [[String: Any]])
        let problems = diagnostics.map { "\($0["line"] ?? "-") \($0["problem"] ?? "-") \($0["column"] ?? "-")" }
        #expect(
            problems == [
                "1 headerDelimiterCellCount -",
                "4 rowSpanInHeader 1",
                "4 emptyHeaderCell 2",
                "6 rowSpanInFirstBodyRow 1",
                "6 emptyBodyCell 2",
                "10 bodyCellCount -",
                "11 columnSpanInFirstColumn 1",
                "13 rowSpanWidth 1",
                "18 tabInValue 3",
                "18 rowSpanInsideColumnSpan 2",
                "19 pipeOnlyLine -",
            ])
    }

    @Test func githubEscapesThePercentSignInAMessage() throws {
        let source = "| a   | b   |\n| --- | --- |\n| x | [x](<p\tq>) |\n"
        let output = try Workspace(["a.md": source]).run("lint", "--output-format", "github", "a.md")
        #expect(output.standardOutput.contains("Write the tab as `%2509` in a destination"))
    }

    @Test func rejectsAnUnknownFormat() throws {
        let output = try Workspace(["a.md": Self.withError]).run("lint", "--output-format", "xml", "a.md")
        #expect(output.status == 64)
    }
}
