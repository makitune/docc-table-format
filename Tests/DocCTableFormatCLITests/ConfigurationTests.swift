import DocCTableFormat
import Foundation
import Testing

@testable import docc_table_format

/// The settings file, `.docc-table-format.json`.
/// Article: Style-And-Settings.md「オプション」「設定ファイル」「優先順位」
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

    // MARK: Command line and file

    @Test func checkTakesTheSettingsToo() throws {
        let workspace = try Workspace([Configuration.fileName: #"{"style": "tight"}"#, "a.md": Self.spaced])
        #expect(try workspace.run("lint", "a.md").status == 1)
        #expect(try workspace.run("lint", "--style", "spaced", "a.md").status == 0)
        let width = try Workspace(["a.md": Self.spaced, "ci.json": #"{"maxLineWidth": 12}"#])
        #expect(try width.run("lint", "a.md").status == 0)
        #expect(try width.run("lint", "--config", "ci.json", "a.md").status == 1)
    }

    @Test func onlyTheFileInTheCurrentFolderIsRead() throws {
        let workspace = try Workspace([
            Configuration.fileName: #"{"style": "tight"}"#, "docs/a.md": Self.source,
            "docs/\(Configuration.fileName)": #"{"alignCellContents": false}"#,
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
        #expect(try workspace.run("lint", "--config", "dir", "a.md").status == 64)
    }

    @Test func theCommandLineWinsOverTheFile() throws {
        #expect(try format(#"{"style": "tight"}"#, "--style", "spaced") == Self.spaced)
        #expect(try format(#"{"style": "spaced"}"#, "--style", "tight") == Self.tight)
        #expect(try format(#"{"alignCellContents": false}"#, "--align-cell-contents") == Self.spaced)
        #expect(try format(#"{"alignCellContents": true}"#, "--no-align-cell-contents") == Self.unaligned)
        #expect(try format(#"{"maxLineWidth": 12}"#, "--max-line-width", "14") == Self.spaced)
        #expect(try format(#"{"maxLineWidth": 14}"#, "--max-line-width", "12") == Self.tight)
    }

    @Test func styleTakesTheTwoStyles() throws {
        #expect(try format(nil, "--style", "tight") == Self.tight)
        #expect(try format(nil, "--style", "spaced") == Self.spaced)
        // A width limit still turns a spaced table tight, and a limit it fits in leaves it as it is.
        #expect(try format(nil, "--style", "spaced", "--max-line-width", "12") == Self.tight)
        #expect(try format(nil, "--style", "tight", "--max-line-width", "14") == Self.tight)
    }

    @Test(arguments: [["--style", "loose"], ["--style", "Tight"], ["--tight"], ["--no-tight"]])
    func aWrongStyleOptionIsAnArgumentError(options: [String]) throws {
        let workspace = try Workspace(["a.md": Self.source])
        for command in ["lint", "format"] {
            let output = try workspace.run([command] + options + ["a.md"])
            #expect(output.status == 64)
            #expect(output.standardOutput == "")
        }
    }

    @Test func styleNeedsAValue() throws {
        let workspace = try Workspace(["a.md": Self.source])
        #expect(try workspace.run("format", "a.md", "--style").status == 64)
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

    @Test func settingsOfTheParentFolderAreNotRead() throws {
        let workspace = try Workspace([".docc-table-format.json": #"{"style": "tight"}"#, "sub/a.md": Self.source])
        let output = try workspace.runScript("cd sub && exec \"$0\" format a.md")
        #expect(output.standardOutput == Self.spaced)
    }

    // MARK: Help

    @Test(arguments: ["lint", "format"])
    func theHelpListsTheKeysAndTheirValues(command: String) throws {
        let output = try Workspace([:]).run(command, "-h")
        #expect(output.status == 0)
        // The help is wrapped to the width of the terminal, so join the lines again.
        let help = output.standardOutput.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        #expect(help.contains(#"style ("spaced" or "tight")"#))
        #expect(help.contains("maxLineWidth (a whole number, at least 1)"))
        #expect(help.contains("alignCellContents (true or false)"))
    }

    /// Fails when a key is added to the settings file and not to the help.
    @Test(arguments: ["lint", "format"])
    func theHelpNamesEveryKeyThatIsRead(command: String) throws {
        let workspace = try Workspace([Configuration.fileName: #"{"unknown": 0}"#, "a.md": Self.source])
        // The error for an unknown key lists all the keys.
        let error = try workspace.run(command, "a.md").standardError
        let keys = try #require(error.firstMatch(of: /The keys are ([^.]+)\./)).1.split(separator: ", ")
        let help = try workspace.run(command, "-h").standardOutput.split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
        // Only the sentence about the keys, because `style` is also the name of an option.
        let sentence = try #require(help.firstMatch(of: /each key is optional: ([^.]+)\./)).1
        for key in keys {
            #expect(sentence.contains("\(key) ("), "\(key) is not in the help")
        }
    }

    // MARK: Mistakes in the file

    @Test(arguments: [
        ("{", "was not valid JSON"),
        ("[]", "found an array"),
        (
            #"{"stile": "tight"}"#,
            "Unknown key `stile`. The keys are alignCellContents, style, maxLineWidth."
        ),
        (#"{"requiredHeaders": ["Name"]}"#, "Unknown key `requiredHeaders`."),
        (#"{"style": "loose"}"#, "`style`: "),
        (#"{"maxLineWidth": 0}"#, "`maxLineWidth`: It must be a whole number, at least 1."),
        (#"{"maxLineWidth": 1.5}"#, "`maxLineWidth`: It must be a whole number, at least 1."),
        (#"{"maxLineWidth": 99999999999999999999}"#, "`maxLineWidth`: It must be a whole number, at least 1."),
        (#"{"maxLineWidth": "wide"}"#, "`maxLineWidth`: "),
    ])
    func aBadFileStopsTheCommand(contents: String, message: String) throws {
        let workspace = try Workspace([Configuration.fileName: contents, "a.md": Self.source])
        for command in ["lint", "format"] {
            let output = try workspace.run(command, "a.md")
            #expect(output.status == 64)
            #expect(output.standardOutput == "")
            #expect(output.standardError.contains("Error: \(Configuration.fileName): "))
            #expect(output.standardError.contains(message))
        }
    }

    @Test func aMissingConfigFileStopsTheCommand() throws {
        let output = try Workspace(["a.md": Self.source]).run("lint", "--config", "none.json", "a.md")
        #expect(output.status == 64)
        #expect(output.standardError.contains("Error: none.json: "))
    }

    // MARK: Settling the options

    /// The command line, then the file, then the default, for each of the options.
    @Test(arguments: [
        (nil as Style?, nil as Style?, Style.spaced),
        (nil, .spaced, .spaced), (nil, .tight, .tight),
        (.spaced, .tight, .spaced), (.tight, .spaced, .tight), (.tight, nil, .tight), (.spaced, nil, .spaced),
    ])
    func settlesTheStyle(option: Style?, file: Style?, expected: Style) {
        var configuration = Configuration()
        configuration.style = file
        let settings = DocCTableFormat.FormatOptions(
            configuration: configuration, style: option, alignCellContents: nil, maxLineWidth: nil)
        #expect(settings.style == expected.tableStyle)
    }

    @Test(arguments: [
        (nil as Bool?, nil as Bool?, true), (nil, false, false), (nil, true, true),
        (false, true, false), (true, false, true),
    ])
    func settlesTheAlignment(option: Bool?, file: Bool?, expected: Bool) {
        var configuration = Configuration()
        configuration.alignCellContents = file
        let settings = DocCTableFormat.FormatOptions(
            configuration: configuration, style: nil, alignCellContents: option, maxLineWidth: nil)
        #expect(settings.alignsCellContents == expected)
    }

    @Test(arguments: [(nil as Int?, nil as Int?, nil as Int?), (nil, 30, 30), (20, nil, 20), (20, 30, 20)])
    func settlesTheWidth(option: Int?, file: Int?, expected: Int?) {
        var configuration = Configuration()
        configuration.maxLineWidth = file
        let settings = DocCTableFormat.FormatOptions(
            configuration: configuration, style: nil, alignCellContents: nil, maxLineWidth: option)
        #expect(settings.maxLineWidth == expected)
    }
}
