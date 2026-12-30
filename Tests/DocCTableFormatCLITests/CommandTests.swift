import DocCTableFormat
import Foundation
import Testing

@testable import docc_table_format

/// Runs the built command.
@Suite struct CommandTests {
    static let loose = "# 見出し\n\n| a | b |\n|-|-|\n| 長い || \n\ntext\n"
    static let formatted = "# 見出し\n\n| a   | b   |\n| --- | --- |\n| 長い     ||\n\ntext\n"
    /// Lined up, with an error.
    static let withError = "| a   |\n| --- |\n| ^   |\n"
    /// Formatting would make this table a code block.
    static let unformattable = "@A {\n\ttext\n\n\t\t| a |\n\t\t| - |\n}\n"

    // MARK: without a subcommand
    // Article: Commands-And-Plugins.md「サブコマンドの省略」

    @Test(arguments: [
        [], ["a.md"], ["--style", "tight", "a.md"], ["--write", "a.md"], ["a.md", "--write"], ["--write"],
        ["missing.md"], ["--unknown"],
    ])
    func withoutASubcommandIsFormat(arguments: [String]) throws {
        let implicit = try Workspace(["a.md": Self.loose])
        let explicit = try Workspace(["a.md": Self.loose])
        let input = Data(Self.loose.utf8)
        let output = try implicit.run(arguments, input: input)
        #expect(try output == explicit.run(["format"] + arguments, input: input))
        #expect(try implicit.text("a.md") == explicit.text("a.md"))
    }

    /// A file with the name of a subcommand is passed as a path.
    @Test(arguments: ["lint", "check", "format", "help"])
    func aPathIsNotTakenAsASubcommand(name: String) throws {
        let workspace = try Workspace([name: Self.loose])
        let output = try workspace.run("./\(name)")
        #expect(output == .init(status: 0, standardOutput: Self.formatted, standardError: ""))
        // Without `./`, `help` shows the help.
        if name != "help" {
            #expect(try workspace.run(name) == .init(status: 0, standardOutput: "", standardError: ""))
        }
    }

    @Test func helpShowsThatTheSubcommandCanBeLeftOut() throws {
        let output = try Workspace().run("--help")
        #expect(output.status == 0)
        #expect(output.standardOutput.contains("\nUSAGE: docc-table-format [<subcommand>] [<arguments>]\n"))
        #expect(output.standardError == "")
    }

    /// The usage line of the command does not replace those of its subcommands.
    @Test(arguments: ["lint", "format"])
    func helpOfASubcommandShowsItsOwnUsage(subcommand: String) throws {
        let output = try Workspace().run(subcommand, "--help")
        #expect(output.standardOutput.contains("\nUSAGE: docc-table-format \(subcommand) "))
    }

    // MARK: lint
    // Article: Getting-Started.md「表を検査する」、Output-And-Exit-Codes.md「終了コード」「整形の差分だけを見る」

    @Test(arguments: [
        [], ["a.md"], ["--output-format", "json", "a.md"], ["--style", "tight", "a.md"], ["missing.md"], ["--write"],
        ["--help"],
    ])
    func checkIsLint(arguments: [String]) throws {
        let workspace = try Workspace(["a.md": Self.loose])
        let input = Data(Self.loose.utf8)
        let output = try workspace.run(["lint"] + arguments, input: input)
        #expect(try output == workspace.run(["check"] + arguments, input: input))
        #expect(try workspace.text("a.md") == Self.loose)
    }

    @Test func helpShowsThatCheckIsAnAlias() throws {
        let output = try Workspace().run("--help")
        #expect(output.standardOutput.contains("lint, check"))
        #expect(try Workspace().run("help", "lint") == Workspace().run("help", "check"))
    }

    @Test func checkPassesWithoutFindings() throws {
        let output = try Workspace(["a.md": Self.formatted]).run("lint", "a.md")
        #expect(output == .init(status: 0, standardOutput: "", standardError: ""))
    }

    @Test func checkShowsTheChangesAndFails() throws {
        let workspace = try Workspace(["a.md": Self.loose])
        let output = try workspace.run("lint", "a.md")
        #expect(output.status == 1)
        #expect(
            output.standardOutput == """
                a.md:3: warning: Formatting would change lines 3 to 5. Run `docc-table-format format --write`.

                """)
        #expect(output.standardError == "")
        #expect(try workspace.text("a.md") == Self.loose)
    }

    @Test func checkShowsEachRunOfChangedLines() throws {
        let source = "| a   |\n|-|\n| 1   |\n| 2 |\n"
        let output = try Workspace(["a.md": source]).run("lint", "a.md")
        #expect(
            output.standardOutput == """
                a.md:2: warning: Formatting would change this line. Run `docc-table-format format --write`.
                a.md:4: warning: Formatting would change this line. Run `docc-table-format format --write`.

                """)
    }

    @Test func checkShowsTheChangesWithAnyLineTerminator() throws {
        let output = try Workspace().run("lint", input: Data(Self.loose.replacing("\n", with: "\r\n").utf8))
        #expect(
            output.standardOutput
                == "<stdin>:3: warning: Formatting would change lines 3 to 5. Run `docc-table-format format --write`.\n"
        )
    }

    @Test func checkDiffShowsOnlyTheChanges() throws {
        // The empty cell is a warning, which the diff leaves out.
        let source = "| a   |\n|-|\n| 1   |\n| 2 |\n\n| b   | c   |\n| --- | --- |\n| 3   |     |\n"
        let workspace = try Workspace(["a.md": source, "b.md": Self.formatted])
        let output = try workspace.run("lint", "--output-format", "diff", "a.md", "b.md")
        #expect(
            output
                == .init(
                    status: 1,
                    standardOutput: """
                        --- a.md
                        +++ a.md (formatted)
                        @@ -2,1 +2,1 @@
                        -|-|
                        +| --- |
                        @@ -4,1 +4,1 @@
                        -| 2 |
                        +| 2   |
                        @@ -8,1 +8,1 @@
                        -| 3   |     |
                        +| 3        ||

                        """, standardError: ""))
        #expect(try workspace.text("a.md") == source)
    }

    @Test func checkDiffPassesWithoutFindings() throws {
        let output = try Workspace(["a.md": Self.formatted]).run("lint", "--output-format", "diff", "a.md")
        #expect(output == .init(status: 0, standardOutput: "", standardError: ""))
    }

    /// The exit status is the same as in the other formats.
    @Test func checkDiffFailsSilentlyForAnErrorWithoutChanges() throws {
        let output = try Workspace(["a.md": Self.withError]).run("lint", "--output-format", "diff", "a.md")
        #expect(output == .init(status: 1, standardOutput: "", standardError: ""))
    }

    @Test func checkDiffReportsATableThatCannotBeFormatted() throws {
        // The next file still gets its diff, without the error in its table.
        let workspace = try Workspace(["a.md": Self.unformattable, "b.md": "| a | b |\n|-|-|\n| ^ | 1 |\n"])
        let output = try workspace.run("lint", "--output-format", "diff", "a.md", "b.md")
        #expect(output.status == 1)
        #expect(
            output.standardOutput == """
                --- b.md
                +++ b.md (formatted)
                @@ -1,3 +1,3 @@
                -| a | b |
                -|-|-|
                -| ^ | 1 |
                +| a   | b   |
                +| --- | --- |
                +| ^   | 1   |

                """)
        #expect(output.standardError.hasPrefix("a.md:4: error: Formatting the table that starts here"))
    }

    @Test func checkFailsForAnErrorWithoutChanges() throws {
        let output = try Workspace(["a.md": Self.withError]).run("lint", "a.md")
        #expect(output.status == 1)
        #expect(
            output.standardOutput
                == "a.md:3: error: Cell 1 of the first body row is `^`, which would span into the header.\n")
    }

    /// An empty cell is only a warning, but formatting changes it.
    @Test func checkFailsForAnEmptyCell() throws {
        let source = "| a   | b   |\n| --- | --- |\n| 1   |     |\n"
        let output = try Workspace(["a.md": source]).run("lint", "a.md")
        #expect(output.status == 1)
        #expect(output.standardOutput.hasPrefix("a.md:3: warning: Cell 2 is empty."))
        #expect(
            output.standardOutput.hasSuffix(
                "\na.md:3: warning: Formatting would change this line. Run `docc-table-format format --write`.\n"))
    }

    /// No document has only a warning today, because formatting changes every empty cell that is not near an error.
    @Test func aWarningAloneIsNoFailure() {
        let warning = DocCTableFormat.Diagnostic(line: 3, severity: .warning, problem: .emptyBodyCell(column: 2))
        let error = DocCTableFormat.Diagnostic(line: 3, severity: .error, problem: .pipeOnlyLine)
        #expect(!CheckReport(source: "a", diagnostics: [warning], formatted: .success("a")).isFailure)
        #expect(CheckReport(source: "a", diagnostics: [warning, error], formatted: .success("a")).isFailure)
        #expect(CheckReport(source: "a", diagnostics: [warning], formatted: .success("b")).isFailure)
        #expect(CheckReport(source: "a", diagnostics: [warning], formatted: .failure(.init(line: 1))).isFailure)
    }

    @Test func checkReportsATableThatCannotBeFormatted() throws {
        let output = try Workspace(["a.md": Self.unformattable]).run("lint", "a.md")
        #expect(output.status == 1)
        #expect(output.standardOutput.hasPrefix("a.md:4: error: Formatting the table that starts here would change"))
    }

    /// A file that cannot be processed wins over what is found in the others, whichever comes first.
    @Test(arguments: [["lint"], ["lint", "--output-format", "diff"], ["format"]])
    func exitsWith2ForAFailureBesideAMistake(command: [String]) throws {
        let workspace = try Workspace(["a.md": Self.unformattable])
        #expect(try workspace.run(command + ["a.md"]).status == 1)
        #expect(try workspace.run(command + ["a.md", "missing.md"]).status == 2)
        #expect(try workspace.run(command + ["missing.md", "a.md"]).status == 2)
    }

    @Test func checkReportsEveryFile() throws {
        let workspace = try Workspace(["a.md": Self.withError, "b.md": Self.formatted, "c.md": Self.withError])
        let output = try workspace.run("lint", "a.md", "b.md", "c.md")
        #expect(output.status == 1)
        let files = output.standardOutput.split(separator: "\n").map { $0.prefix { $0 != ":" } }
        #expect(files == ["a.md", "c.md"])
    }

    // MARK: format
    // Article: Getting-Started.md「表を整形する」、Commands-And-Plugins.md「ファイルの読み書き」

    /// More files than are processed at a time, the first of which takes the longest, and arguments that fail.
    @Test(arguments: ["lint", "lint --output-format github", "format"])
    func showsTheResultsInTheOrderOfTheArguments(command: String) throws {
        var files = ["0.md": "| a | b |\n|-|-|\n" + String(repeating: "| 1 | |\n", count: 1000), "folder/a.md": ""]
        for number in 1...30 {
            files["\(number).md"] = number % 7 == 0 ? Self.unformattable : "| \(number) | b |\n|-|-|\n"
        }
        let workspace = try Workspace(files)
        try workspace.write(Data([0xFF]), to: "invalid.md")
        try workspace.write(Data(), to: "empty/a.txt")
        var arguments = (0...30).map { "\($0).md" }
        for (index, argument) in [(3, "missing.md"), (9, "empty"), (15, "'no*.md'"), (20, "invalid.md")] {
            arguments.insert(argument, at: index)
        }
        // One pipe for both outputs shows the order between them too.
        func run(_ arguments: [String]) throws -> String {
            try workspace.runScript("\"$0\" \(command) \(arguments.joined(separator: " ")) 2>&1").standardOutput
        }
        #expect(try run(arguments) == arguments.map { try run([$0]) }.joined())
    }

    @Test func jsonKeepsTheOrderOfTheArguments() throws {
        let paths = (0..<30).map { "\($0).md" }
        var files = Dictionary(uniqueKeysWithValues: paths.map { ($0, Self.loose) })
        files["0.md"] = "| a | b |\n|-|-|\n" + String(repeating: "| 1 | |\n", count: 1000)
        let output = try Workspace(files).run(["lint", "--output-format", "json"] + paths)
        let results = try #require(
            try JSONSerialization.jsonObject(with: Data(output.standardOutput.utf8)) as? [[String: Any]])
        #expect(results.map { $0["path"] as? String } == paths)
    }

    @Test func formatRewritesTheFilesAroundThoseItCannot() throws {
        let paths = (0..<30).map { "\($0).md" }
        var files = Dictionary(uniqueKeysWithValues: paths.map { ($0, Self.loose) })
        files["7.md"] = Self.unformattable
        let workspace = try Workspace(files)
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o444], ofItemAtPath: workspace.url.appendingPathComponent("14.md").path)
        let output = try workspace.run(["format", "--write"] + paths)
        #expect(output.status == 2)
        let errors = output.standardError.split(separator: "\n").map { $0.prefix { $0 != ":" } }
        #expect(errors == ["7.md", "14.md"])
        for path in paths {
            let expected = ["7.md": Self.unformattable, "14.md": Self.loose][path] ?? Self.formatted
            #expect(try workspace.text(path) == expected)
        }
    }

    /// With fewer cores, the files are processed one after the other.
    @Test(.enabled(if: ProcessInfo.processInfo.activeProcessorCount >= 4))
    func formatWritesAFileWhileAnEarlierOneIsFormatted() throws {
        // A file that waited for its turn would undo what another program saves in the meantime.
        let large = "| a | b |\n|-|-|\n" + String(repeating: "| 1 | |\n", count: 10_000)
        let workspace = try Workspace(["a.md": large, "a-old.md": large, "b.md": Self.loose, "b-old.md": Self.loose])
        let script = """
            "$0" format --write a.md b.md &
            while cmp -s b.md b-old.md && kill -0 $! 2>/dev/null; do sleep 0.01; done
            cmp -s a.md a-old.md; echo $?
            wait
            """
        #expect(try workspace.runScript(script).standardOutput == "0\n")
        #expect(try workspace.text("b.md") == Self.formatted)
    }

    /// Parsing needs more stack for deeper nesting than most threads have.
    @Test(arguments: ["lint", "format"])
    func handlesDeepNesting(command: String) throws {
        let quote = String(repeating: ">", count: 1000)
        // The blank cell makes formatting parse a reference on a thread of its own.
        let source = "\(quote)| a | b |\n\(quote)|---|---|\n\(quote)| c | |\n"
        let output = try Workspace().run(command, input: Data(source.utf8))
        #expect(output.standardError == "")
        let expected = command == "lint" ? "<stdin>:1: warning: Formatting would change" : "\(quote)| c        ||\n"
        #expect(output.standardOutput.contains(expected))
    }

    @Test func formatWritesTheResultToTheStandardOutput() throws {
        let workspace = try Workspace(["a.md": Self.loose])
        let output = try workspace.run("format", "a.md")
        #expect(output == .init(status: 0, standardOutput: Self.formatted, standardError: ""))
        #expect(try workspace.text("a.md") == Self.loose)
    }

    @Test func formatDoesNotReportMistakes() throws {
        let output = try Workspace(["a.md": Self.withError]).run("format", "a.md")
        #expect(output == .init(status: 0, standardOutput: Self.withError, standardError: ""))
    }

    @Test func formatRewritesTheFile() throws {
        let workspace = try Workspace(["a.md": Self.loose])
        let path = workspace.url.appendingPathComponent("a.md").path
        try FileManager.default.setAttributes([.posixPermissions: 0o750], ofItemAtPath: path)
        let output = try workspace.run("format", "--write", "a.md")
        #expect(output == .init(status: 0, standardOutput: "", standardError: ""))
        #expect(try workspace.text("a.md") == Self.formatted)
        #expect(try FileManager.default.attributesOfItem(atPath: path)[.posixPermissions] as? Int == 0o750)
        #expect(try workspace.run("lint", "a.md").status == 0)
    }

    @Test func formatKeepsAFileItCannotFormatAndGoesOn() throws {
        let workspace = try Workspace(["a.md": Self.unformattable, "b.md": Self.loose])
        let output = try workspace.run("format", "--write", "a.md", "b.md")
        #expect(output.status == 1)
        #expect(output.standardOutput == "")
        #expect(output.standardError.hasPrefix("a.md:4: error: "))
        #expect(try workspace.text("a.md") == Self.unformattable)
        #expect(try workspace.text("b.md") == Self.formatted)
    }

    @Test func formatGoesOnWithoutAStandardError() throws {
        let workspace = try Workspace(["a.md": Self.unformattable, "b.md": Self.loose])
        #expect(try workspace.runScript("exec \"$0\" format --write a.md b.md 2>&-").status == 1)
        #expect(try workspace.text("b.md") == Self.formatted)
    }

    @Test(arguments: ["2>&-", ">&- 2>&-", "<&- >&- 2>&-"])
    func formatKeepsErrorsOutOfTheFilesWithoutAStandardError(redirections: String) throws {
        let names = (0..<300).map { "\($0).md" }
        let workspace = try Workspace(Dictionary(uniqueKeysWithValues: names.map { ($0, Self.loose) }))
        let arguments = names.map { "\($0) missing-\($0)" }.joined(separator: " ")
        #expect(try workspace.runScript("exec \"$0\" format --write \(arguments) \(redirections)").status == 2)
        for name in names { #expect(try workspace.text(name) == Self.formatted) }
    }

    @Test func formatWritesNothingForADocumentItCannotFormat() throws {
        let output = try Workspace().run("format", input: Data(Self.unformattable.utf8))
        #expect(output.status == 1)
        #expect(output.standardOutput == "")
        #expect(output.standardError.hasPrefix("<stdin>:4: error: "))
    }

    @Test func formatKeepsLinksAndReadOnlyFiles() throws {
        let workspace = try Workspace(["a.md": Self.loose, "b.md": Self.loose])
        let link = workspace.url.appendingPathComponent("link.md").path
        try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: "a.md")
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o444], ofItemAtPath: workspace.url.appendingPathComponent("b.md").path)
        let output = try workspace.run("format", "--write", "link.md", "b.md")
        #expect(output.status == 2)
        #expect(output.standardError.hasPrefix("b.md: error: "))
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: link) == "a.md")
        #expect(try workspace.text("a.md") == Self.formatted)
        #expect(try workspace.text("b.md") == Self.loose)
    }

    @Test func formatKeepsTheFileWhenWritingFails() throws {
        let source = "| a | b |\n|-|-|\n" + String(repeating: "| 1 | 2 |\n", count: 500)
        let workspace = try Workspace(["a.md": source])
        // A limit on the size of files stands for a full disk.
        let output = try workspace.runScript("trap '' XFSZ; ulimit -f 4; exec \"$0\" format --write a.md")
        #expect(output.status == 2)
        #expect(output.standardError.hasPrefix("a.md: error: "))
        #expect(try workspace.text("a.md") == source)
    }

    @Test(arguments: ["lint", "format"])
    func failsWhenTheStandardOutputCannotBeWritten(command: String) throws {
        let source = "| a | b |\n|-|-|\n" + String(repeating: "| 1 | 2 |\n", count: 500)
        let workspace = try Workspace(["a.md": source])
        let output = try workspace.runScript(
            "trap '' XFSZ; ulimit -f 4; \"$0\" \(command) a.md > out; echo $?; \"$0\" \(command) a.md >&-; echo $?")
        // The one line of `lint` fits within the limit, so only its finding shows.
        #expect(output.standardOutput == (command == "lint" ? "1\n2\n" : "2\n2\n"))
        #expect(output.standardError.hasPrefix("a.md: error: "))
    }

    /// `..` after a link leads to the folder above the link's target, and not back to the folder of the link.
    @Test(arguments: ["link/../a.md", "link/../*.md"])
    func followsALinkBeforeGoingUp(path: String) throws {
        let workspace = try Workspace(["a.md": "| root |\n|-|\n", "docs/a.md": "| docs |\n|-|\n", "docs/sub/b.md": ""])
        try FileManager.default.createSymbolicLink(
            atPath: workspace.url.appendingPathComponent("link").path, withDestinationPath: "docs/sub")
        #expect(try workspace.run("format", "--write", path, "--exclude", "docs").status == 0)
        #expect(try workspace.text("docs/a.md") == "| docs |\n|-|\n")
        #expect(try workspace.run("lint", path, "--exclude", "a.md").status == 1)
        #expect(try workspace.run("lint", "docs/a.md", "--exclude", "link/../a.md").status == 0)
        #expect(try workspace.run("format", "--write", path).status == 0)
        #expect(try workspace.text("docs/a.md") == "| docs |\n| ---- |\n")
        #expect(try workspace.text("a.md") == "| root |\n|-|\n")
    }

    @Test(arguments: [
        (["--style", "tight"], "|a   |  b|\n|----|--:|\n|長い|  1|\n"),
        (["--max-line-width", "12"], "|a   |  b|\n|----|--:|\n|長い|  1|\n"),
        (["--max-line-width", "14"], "| a    |   b |\n| ---- | --: |\n| 長い |   1 |\n"),
        (["--no-align-cell-contents"], "| a    | b   |\n| ---- | --: |\n| 長い | 1   |\n"),
    ])
    func formatTakesTheStyle(options: [String], expected: String) throws {
        let source = "| a | b |\n|-|-:|\n| 長い | 1 |\n"
        let workspace = try Workspace(["a.md": source])
        let arguments = options + ["a.md"]
        let output = try workspace.run(["format"] + arguments)
        #expect(output.standardOutput == expected)
        #expect(try workspace.run(["format", "--write"] + arguments).status == 0)
        #expect(try workspace.run(["lint"] + arguments).status == 0)
    }

    // MARK: Input
    // Article: Commands-And-Plugins.md「ファイルの読み書き」

    @Test func readsTheStandardInput() throws {
        let workspace = try Workspace()
        let input = Data(Self.loose.utf8)
        #expect(
            try workspace.run("format", input: input)
                == .init(status: 0, standardOutput: Self.formatted, standardError: ""))
        let check = try workspace.run("lint", input: input)
        #expect(check.status == 1)
        #expect(check.standardOutput.hasPrefix("<stdin>:3: warning: "))
        #expect(try workspace.run("lint").status == 0)
    }

    @Test func keepsTheByteOrderMarkAndLineTerminators() throws {
        let source = "\u{FEFF}" + Self.loose.replacing("\n", with: "\r\n")
        let expected = "\u{FEFF}" + Self.formatted.replacing("\n", with: "\r\n")
        let workspace = try Workspace(["a.md": source])
        #expect(try workspace.run("format", input: Data(source.utf8)).standardOutput == expected)
        #expect(try workspace.run("format", "--write", "a.md").status == 0)
        #expect(try workspace.data("a.md") == Data(expected.utf8))
        #expect(try workspace.run("lint", "a.md").status == 0)
    }

    @Test func rejectsInvalidUTF8() throws {
        let workspace = try Workspace(["b.md": Self.loose])
        // The first byte of a two-byte character alone, and a document in UTF-16.
        let documents = [Data("| a |\n|-|\n| ".utf8) + [0xC3] + Data(" |\n".utf8), Self.loose.data(using: .utf16)!]
        for data in documents {
            try workspace.write(data, to: "a.md")
            for arguments in [["lint", "a.md"], ["format", "a.md"], ["format", "--write", "a.md", "b.md"]] {
                let output = try workspace.run(arguments)
                #expect(
                    output
                        == .init(
                            status: 2, standardOutput: "", standardError: "a.md: error: This is not valid UTF-8.\n"))
            }
            #expect(try workspace.data("a.md") == data)
            #expect(try workspace.text("b.md") == Self.formatted)
            #expect(try workspace.run("format", input: data).status == 2)
        }
    }

    @Test func failsWhenTheJSONCannotBeWritten() throws {
        let workspace = try Workspace(["a.md": Self.formatted, "b.md": Self.loose])
        // Without a finding, with one and with a failure before the writing.
        for paths in ["a.md", "b.md", "a.md missing.md"] {
            let output = try workspace.runScript("exec \"$0\" lint --output-format json \(paths) >&-")
            #expect(output.status == 2)
        }
    }

    @Test func leavesOutIgnoredTables() throws {
        let source = "<!-- docc-table-ignore -->\n| a |\n|-|\n| ^ |\n"
        let workspace = try Workspace(["a.md": source])
        #expect(try workspace.run("lint", "a.md") == .init(status: 0, standardOutput: "", standardError: ""))
        #expect(try workspace.run("format", "a.md").standardOutput == source)
    }

    // MARK: Choosing files
    // Article: Choosing-Tables.md「フォルダーで選ぶ」「パターンで選ぶ」「ファイルを除外する」

    @Test func expandsPatternsAndLeavesOutFiles() throws {
        let workspace = try Workspace([
            "a.md": Self.loose, "docs/b.md": Self.loose, "docs/old/c.md": Self.loose, "docs/d.txt": Self.loose,
        ])
        func files(_ arguments: String...) throws -> [String] {
            let output = try workspace.run(["lint"] + arguments)
            #expect(output.standardError == "")
            return output.standardOutput.split(separator: "\n").map { String($0.prefix { $0 != ":" }) }
        }
        #expect(try files("**/*.md") == ["a.md", "docs/b.md", "docs/old/c.md"])
        #expect(try files("**/**/c.md") == ["docs/old/c.md"])
        #expect(try files("*.md", "./a.md", "**/b.md") == ["a.md", "docs/b.md"])
        #expect(try files("**/*.md", "--exclude", "docs/old") == ["a.md", "docs/b.md"])
        #expect(try files("**/*.md", "--exclude", "**/b.md", "--exclude", "a.md") == ["docs/old/c.md"])
        #expect(try files("a.md", "docs/b.md", "--exclude", "docs/**") == ["a.md"])
        // Nothing left is no mistake, unlike a pattern that matches nothing.
        #expect(try files("**/*.md", "--exclude", "**/*.md") == [])
    }

    @Test func takesTheMarkdownFilesInAFolder() throws {
        let workspace = try Workspace([
            "docs/a.md": Self.loose, "docs/old/c.md": Self.loose, "docs/d.txt": Self.loose,
            "docs/.hidden.md": Self.loose, "docs/.build/e.md": Self.loose, ".github/f.md": Self.loose,
            // The name of a folder is not a pattern.
            "a*/g.md": Self.loose, "ab/h.md": Self.loose,
        ])
        try FileManager.default.createSymbolicLink(
            atPath: workspace.url.appendingPathComponent("link").path, withDestinationPath: "docs")
        func files(_ arguments: String...) throws -> [String] {
            let output = try workspace.run(["lint"] + arguments)
            #expect(output.standardError == "")
            let files = output.standardOutput.split(separator: "\n").map { String($0.prefix { $0 != ":" }) }
            #expect(output.status == (files.isEmpty ? 0 : 1))
            return files
        }
        #expect(try files("docs") == ["docs/a.md", "docs/old/c.md"])
        #expect(try files("link") == ["link/a.md", "link/old/c.md"])
        let absolute = workspace.url.appendingPathComponent("docs").path
        #expect(try files(absolute) == ["\(absolute)/a.md", "\(absolute)/old/c.md"])
        #expect(try files("docs/", "docs/a.md", "docs/**/*.md") == ["docs/a.md", "docs/old/c.md"])
        #expect(try files(".github") == [".github/f.md"])
        #expect(try files("a*") == ["a*/g.md"])
        #expect(try files(".") == ["./a*/g.md", "./ab/h.md", "./docs/a.md", "./docs/old/c.md"])
        #expect(try files("docs", "--exclude", "docs/old") == ["docs/a.md"])
        // Nothing left is no mistake.
        #expect(try files("docs", "--exclude", "docs") == [])
        #expect(try files("docs", "--exclude", "docs/**") == [])
    }

    @Test func formatsTheFilesInAFolder() throws {
        let workspace = try Workspace(["docs/a.md": Self.loose, "docs/old/c.md": Self.loose, "b.md": Self.loose])
        #expect(try workspace.run("format", "--write", "docs").status == 0)
        #expect(try workspace.text("docs/a.md") == Self.formatted)
        #expect(try workspace.text("docs/old/c.md") == Self.formatted)
        #expect(try workspace.text("b.md") == Self.loose)
    }

    @Test(arguments: [
        // A link to a file that is left out, in the same folder or in one that is left out.
        ["*.md", "--exclude", "a.md"],
        ["docs/link.md", "--exclude", "old"],
        // A link that is left out itself, or the folder it is in.
        ["link.md", "--exclude", "link.md"],
        ["docs/link.md", "--exclude", "docs"],
        ["linked/c.md", "--exclude", "linked"],
        ["linked/c.md", "--exclude", "linked/*.md"],
        ["linked/c.md", "--exclude", "old"],
    ])
    func leavesOutLinks(arguments: [String]) throws {
        let workspace = try Workspace(["a.md": Self.loose, "old/c.md": Self.loose, "docs/b.md": ""])
        let links = ["link.md": "a.md", "docs/link.md": "../old/c.md", "linked": "old"]
        for (link, target) in links {
            try FileManager.default.createSymbolicLink(
                atPath: workspace.url.appendingPathComponent(link).path, withDestinationPath: target)
        }
        #expect(try workspace.run(["lint"] + arguments) == .init(status: 0, standardOutput: "", standardError: ""))
    }

    /// To leave out a link is not to leave out the file that it leads to.
    @Test(arguments: [("link.md", "a.md"), ("linked", "old/c.md"), ("linked/", "old/c.md"), ("linked/.", "old/c.md")])
    func checksTheTargetOfALinkThatIsLeftOut(link: String, target: String) throws {
        let workspace = try Workspace(["a.md": Self.loose, "old/c.md": Self.loose])
        for (link, target) in ["link.md": "a.md", "linked": "old"] {
            try FileManager.default.createSymbolicLink(
                atPath: workspace.url.appendingPathComponent(link).path, withDestinationPath: target)
        }
        let output = try workspace.run("lint", target, "--exclude", link)
        #expect(output.standardOutput.hasPrefix("\(target):3: warning: "))
    }

    static let ignoresCase: Bool = {
        let url = FileManager.default.temporaryDirectory
        return (try? url.resourceValues(forKeys: [.volumeSupportsCaseSensitiveNamesKey]))?
            .volumeSupportsCaseSensitiveNames == false
    }()

    @Test(.enabled(if: ignoresCase), arguments: ["A.md", "Docs", "Docs/B.md"])
    func leavesOutAFileWhateverTheCaseOfItsName(pattern: String) throws {
        let workspace = try Workspace(["a.md": Self.formatted, "docs/b.md": Self.formatted, "c.md": Self.formatted])
        let excluded = pattern == "A.md" ? "a.md" : "docs/b.md"
        try workspace.write(Data(Self.loose.utf8), to: excluded)
        #expect(try workspace.run("lint", "**/*.md", "--exclude", pattern).status == 0)
    }

    /// The shell's `$PWD` can lead through a link that the current folder of a process does not show.
    @Test func leavesOutFilesWithAbsolutePaths() throws {
        let workspace = try Workspace(["real/docs/a.md": Self.loose])
        let link = workspace.url.appendingPathComponent("link").path
        try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: "real")
        for arguments in [
            "'\(link)/docs/a.md' --exclude docs", "docs/a.md --exclude '\(link)/docs'",
            "'\(link)/docs/a.md' --exclude '\(link)/*/a.md'",
        ] {
            #expect(try workspace.runScript("cd link && \"$0\" lint \(arguments)").status == 0)
        }
    }

    @Test func goesOnAfterAFolderItCannotRead() throws {
        let workspace = try Workspace(["a.md": Self.loose, "secret/b.md": "", "z/c.md": Self.loose])
        let secret = workspace.url.appendingPathComponent("secret").path
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: secret)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: secret) }
        let output = try workspace.run("format", "--write", "**/*.md")
        #expect(output.status == 2)
        #expect(output.standardError.hasPrefix("secret: error: "))
        #expect(try workspace.text("a.md") == Self.formatted)
        #expect(try workspace.text("z/c.md") == Self.formatted)
        for pattern in ["*/b.md", "secret/*/b.md", "**/b.md"] {
            let output = try workspace.run("lint", pattern)
            #expect(output.status == 2)
            #expect(output.standardError.contains("secret"))
            #expect(!output.standardError.contains("No file matches"))
        }
        // A folder that is left out is not read.
        let excluding = try workspace.run("lint", "**/*.md", "--exclude", "secret")
        #expect(excluding == .init(status: 0, standardOutput: "", standardError: ""))
        // Nothing but folders that are left out is no mistake either.
        #expect(try workspace.run("lint", "secret/*.md", "--exclude", "secret").status == 0)
        let folder = try workspace.run("lint", "secret")
        #expect(folder.status == 2)
        #expect(folder.standardError.hasPrefix("secret: error: "))
        #expect(!folder.standardError.contains("has no .md file"))
    }

    @Test(arguments: [
        ("missing.md", "missing.md: error: "),
        ("*.txt", "*.txt: error: No file matches this pattern.\n"),
        ("empty", "empty: error: This folder has no .md file.\n"),
    ])
    func failsForAPathWithoutAFile(path: String, message: String) throws {
        let workspace = try Workspace(["a.md": Self.loose, "empty/.hidden.md": Self.loose])
        let output = try workspace.run("format", "--write", path, "a.md")
        #expect(output.status == 2)
        #expect(output.standardError.hasPrefix(message))
        #expect(try workspace.text("a.md") == Self.formatted)
    }

    @Test(arguments: [
        ["format", "--write"], ["format", "--max-line-width", "0"], ["lint", "a.md", "--exclude", ""],
    ])
    func rejectsArgumentsThatMakeNoSense(arguments: [String]) throws {
        let output = try Workspace(["a.md": Self.loose]).run(arguments)
        #expect(output.status == 64)
        #expect(output.standardOutput == "")
    }
}
