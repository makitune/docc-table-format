import DocCTableFormat
import Foundation
import Testing

@testable import DocCTableFormatCLI

/// The settings file, `.docc-table-format.json`.
@Suite struct ConfigurationTests {
    static let source = "| a | b |\n|-|-:|\n| 長い | 1 |\n"
    static let spaced = "| a    |   b |\n| ---- | --: |\n| 長い |   1 |\n"
    static let tight = "|a   |  b|\n|----|--:|\n|長い|  1|\n"
    static let unaligned = "| a    | b   |\n| ---- | --: |\n| 長い | 1   |\n"

    private func format(_ configuration: String?, _ options: String...) throws -> String {
        let files = configuration.map { [Configuration.fileName: $0, "a.md": Self.source] } ?? ["a.md": Self.source]
        return try Workspace(files).run(["format"] + options + ["a.md"]).standardOutput
    }

    // MARK: Each setting changes the result

    @Test func withoutAFileTheDefaultsApply() throws {
        #expect(try format(nil) == Self.spaced)
        #expect(try format("{}") == Self.spaced)
    }

    @Test func styleChangesTheStyle() throws {
        #expect(try format(#"{"style": "tight"}"#) == Self.tight)
        #expect(try format(#"{"style": "spaced"}"#) == Self.spaced)
    }

    @Test func alignCellContentsChangesThePlacement() throws {
        #expect(try format(#"{"alignCellContents": false}"#) == Self.unaligned)
        #expect(try format(#"{"alignCellContents": true}"#) == Self.spaced)
    }

    @Test func maxLineWidthChangesTheStyleOfWideTables() throws {
        #expect(try format(#"{"maxLineWidth": 12}"#) == Self.tight)
        #expect(try format(#"{"maxLineWidth": 14}"#) == Self.spaced)
    }

    // MARK: Required headers

    static let withNames = "| Name | Notes |\n| ---- | ----- |\n| a    | b     |\n"

    @Test func aTableWithTheRequiredHeadersPasses() throws {
        let workspace = try Workspace([
            Configuration.fileName: #"{"requiredHeaders": ["Name", "Notes"]}"#, "a.md": Self.withNames,
        ])
        #expect(try workspace.run("check", "a.md") == .init(status: 0, standardOutput: "", standardError: ""))
    }

    @Test func aTableWithoutARequiredHeaderIsAnError() throws {
        let workspace = try Workspace([
            Configuration.fileName: #"{"requiredHeaders": ["Name", "Description", "Type"]}"#, "a.md": Self.withNames,
        ])
        let output = try workspace.run("check", "a.md")
        #expect(output.status == 1)
        #expect(
            output.standardOutput == """
                a.md:1: error: The header has no cell `Description`, which is required.
                a.md:1: error: The header has no cell `Type`, which is required.

                """)
    }

    @Test func theJSONNamesTheProblem() throws {
        let workspace = try Workspace([
            Configuration.fileName: #"{"requiredHeaders": ["Type"]}"#, "a.md": Self.withNames,
        ])
        let output = try workspace.run("check", "--output-format", "json", "a.md")
        #expect(output.standardOutput.contains(#""problem" : "missingRequiredHeader""#))
        #expect(!output.standardOutput.contains(#""column""#))
    }

    @Test func aHeaderNameMustMatchAWholeCell() throws {
        let workspace = try Workspace([
            Configuration.fileName: #"{"requiredHeaders": ["Nam", "name"]}"#, "a.md": Self.withNames,
        ])
        #expect(try workspace.run("check", "a.md").standardOutput.split(separator: "\n").count == 2)
    }

    @Test func anIgnoredTableNeedsNoRequiredHeader() throws {
        let workspace = try Workspace([
            Configuration.fileName: #"{"requiredHeaders": ["Type"]}"#,
            "a.md": "<!-- docc-table-ignore -->\n" + Self.withNames,
        ])
        #expect(try workspace.run("check", "a.md").status == 0)
    }

    @Test func formatIgnoresRequiredHeaders() throws {
        #expect(try format(#"{"requiredHeaders": ["Type"]}"#) == Self.spaced)
    }

    @Test func aNameListedTwiceIsReportedOnce() throws {
        let workspace = try Workspace([
            Configuration.fileName: #"{"requiredHeaders": ["Type", "Type"]}"#, "a.md": Self.withNames,
        ])
        #expect(try workspace.run("check", "a.md").standardOutput.split(separator: "\n").count == 1)
    }

    @Test func aNameIsComparedWithTheSourceOfTheCell() throws {
        let source = "| **Name** | A\\|B |\n| -------- | ---- |\n"
        let workspace = try Workspace([
            Configuration.fileName: #"{"requiredHeaders": ["**Name**", "A\\|B"]}"#, "a.md": source,
        ])
        #expect(try workspace.run("check", "a.md").status == 0)
        let plain = try Workspace([Configuration.fileName: #"{"requiredHeaders": ["Name"]}"#, "a.md": source])
        #expect(try plain.run("check", "a.md").status == 1)
    }

    @Test func requiredHeadersWorkWithTheOtherOutputsAndInputs() throws {
        let workspace = try Workspace([Configuration.fileName: #"{"requiredHeaders": ["Type"]}"#])
        let source = "> | Name |\n> | ---- |\n"
        let github = try workspace.run(["check", "--output-format", "github"], input: Data(source.utf8))
        #expect(github.standardOutput.hasPrefix("::error file=<stdin>,line=1::The header has no cell `Type`"))
    }

    /// Found errors are listed in line order, whichever check found them.
    @Test func requiredHeadersComeInLineOrder() throws {
        let source = "| A   | B   |\n| --- | --- |\n| ^   | x   |\n"
        let workspace = try Workspace([Configuration.fileName: #"{"requiredHeaders": ["Name"]}"#, "a.md": source])
        let lines = try workspace.run("check", "a.md").standardOutput.split(separator: "\n").map { $0.prefix(6) }
        #expect(lines == ["a.md:1", "a.md:3"])
    }

    // MARK: Command line and file

    @Test func checkTakesTheSettingsToo() throws {
        let workspace = try Workspace([Configuration.fileName: #"{"style": "tight"}"#, "a.md": Self.spaced])
        #expect(try workspace.run("check", "a.md").status == 1)
        #expect(try workspace.run("check", "--no-tight", "a.md").status == 0)
        let width = try Workspace(["a.md": Self.spaced, "ci.json": #"{"maxLineWidth": 12}"#])
        #expect(try width.run("check", "a.md").status == 0)
        #expect(try width.run("check", "--config", "ci.json", "a.md").status == 1)
    }

    @Test func onlyTheFileInTheCurrentFolderIsRead() throws {
        let workspace = try Workspace([
            Configuration.fileName: #"{"style": "tight"}"#, "docs/a.md": Self.source,
            "docs/\(Configuration.fileName)": #"{"maxLineWidth": 1}"#,
        ])
        #expect(try workspace.run("format", "docs/a.md").standardOutput == Self.tight)
    }

    @Test func aFileWithAByteOrderMarkIsRead() throws {
        let workspace = try Workspace(["a.md": Self.source])
        try workspace.write(Data([0xEF, 0xBB, 0xBF] + Array(#"{"style": "tight"}"#.utf8)), to: Configuration.fileName)
        #expect(try workspace.run("format", "a.md").standardOutput == Self.tight)
    }

    @Test func aFolderAsTheConfigFileStopsTheCommand() throws {
        let workspace = try Workspace(["a.md": Self.source, "dir/x": ""])
        #expect(try workspace.run("check", "--config", "dir", "a.md").status == 64)
    }

    @Test func theCommandLineWinsOverTheFile() throws {
        #expect(try format(#"{"style": "tight"}"#, "--no-tight") == Self.spaced)
        #expect(try format(#"{"style": "spaced"}"#, "--tight") == Self.tight)
        #expect(try format(#"{"alignCellContents": false}"#, "--align-cell-contents") == Self.spaced)
        #expect(try format(#"{"alignCellContents": true}"#, "--no-align-cell-contents") == Self.unaligned)
        #expect(try format(#"{"maxLineWidth": 12}"#, "--max-line-width", "14") == Self.spaced)
        #expect(try format(#"{"maxLineWidth": 14}"#, "--max-line-width", "12") == Self.tight)
    }

    @Test func theFileKeepsWhatTheCommandLineLeavesOpen() throws {
        #expect(try format(#"{"style": "tight"}"#, "--no-align-cell-contents") == "|a   |b  |\n|----|--:|\n|長い|1  |\n")
    }

    @Test func configNamesAnotherFile() throws {
        let workspace = try Workspace(["a.md": Self.source, "ci/style.json": #"{"style": "tight"}"#])
        #expect(try workspace.run("format", "--config", "ci/style.json", "a.md").standardOutput == Self.tight)
    }

    @Test func configIsUsedInsteadOfTheFileInTheCurrentFolder() throws {
        let workspace = try Workspace([
            "a.md": Self.source, Configuration.fileName: #"{"style": "tight"}"#, "other.json": "{}",
        ])
        #expect(try workspace.run("format", "--config", "other.json", "a.md").standardOutput == Self.spaced)
    }

    // MARK: Mistakes in the file

    @Test(arguments: [
        ("{", "was not valid JSON"),
        ("[]", "found an array"),
        (
            #"{"stile": "tight"}"#,
            "Unknown key `stile`. The keys are alignCellContents, style, maxLineWidth, requiredHeaders."
        ),
        (#"{"style": "loose"}"#, "`style`: "),
        (#"{"maxLineWidth": 0}"#, "`maxLineWidth`: It must be a whole number, at least 1."),
        (#"{"maxLineWidth": 1.5}"#, "`maxLineWidth`: It must be a whole number, at least 1."),
        (#"{"maxLineWidth": 99999999999999999999}"#, "`maxLineWidth`: It must be a whole number, at least 1."),
        (#"{"requiredHeaders": ["Name", " "]}"#, "`requiredHeaders`: A name must not be empty."),
        (#"{"maxLineWidth": "wide"}"#, "`maxLineWidth`: "),
        (#"{"requiredHeaders": "Name"}"#, "`requiredHeaders`: "),
    ])
    func aBadFileStopsTheCommand(contents: String, message: String) throws {
        let workspace = try Workspace([Configuration.fileName: contents, "a.md": Self.source])
        for command in ["check", "format"] {
            let output = try workspace.run(command, "a.md")
            #expect(output.status == 64)
            #expect(output.standardOutput == "")
            #expect(output.standardError.contains("Error: \(Configuration.fileName): "))
            #expect(output.standardError.contains(message))
        }
    }

    @Test func aMissingConfigFileStopsTheCommand() throws {
        let output = try Workspace(["a.md": Self.source]).run("check", "--config", "none.json", "a.md")
        #expect(output.status == 64)
        #expect(output.standardError.contains("Error: none.json: "))
    }

    // MARK: Settling the options

    /// The command line, then the file, then the default, for each of the options.
    @Test(arguments: [
        (nil as Bool?, nil as Configuration.Style?, false),
        (nil, .spaced, false), (nil, .tight, true),
        (false, .tight, false), (true, .spaced, true), (true, nil, true), (false, nil, false),
    ])
    func settlesTheStyle(tight: Bool?, file: Configuration.Style?, isTight: Bool) {
        var configuration = Configuration()
        configuration.style = file
        let settings = Settings(configuration: configuration, tight: tight, alignCellContents: nil, maxLineWidth: nil)
        #expect(settings.format.style == (isTight ? .tight : .spaced))
    }

    @Test(arguments: [
        (nil as Bool?, nil as Bool?, true), (nil, false, false), (nil, true, true),
        (false, true, false), (true, false, true),
    ])
    func settlesTheAlignment(option: Bool?, file: Bool?, expected: Bool) {
        var configuration = Configuration()
        configuration.alignCellContents = file
        let settings = Settings(configuration: configuration, tight: nil, alignCellContents: option, maxLineWidth: nil)
        #expect(settings.format.alignsCellContents == expected)
    }

    @Test(arguments: [(nil as Int?, nil as Int?, nil as Int?), (nil, 30, 30), (20, nil, 20), (20, 30, 20)])
    func settlesTheWidth(option: Int?, file: Int?, expected: Int?) {
        var configuration = Configuration()
        configuration.maxLineWidth = file
        let settings = Settings(configuration: configuration, tight: nil, alignCellContents: nil, maxLineWidth: option)
        #expect(settings.format.maxLineWidth == expected)
    }
}
