import Foundation
import Testing

/// The colors of errors and warnings.
/// The other suites print to files, so they also check that nothing is colored there.
/// Article: Output-And-Exit-Codes.md「色を付ける」
@Suite struct ColorTests {
    static let escape = "\u{1B}"
    static let error = "\u{1B}[1;31merror: \u{1B}[0;1m"
    static let warning = "\u{1B}[1;33mwarning: \u{1B}[0;1m"

    @Test func colorsEveryLineOfTheTextFormat() throws {
        let workspace = try Workspace(["a.md": CommandTests.withError, "c.md": CommandTests.loose])
        let output = try workspace.run("lint", "--color-diagnostics", "a.md", "c.md")
        #expect(
            output.standardOutput == """
                a.md:3: \(Self.error)Cell 1 of the first body row is `^`, which would span into the header.\u{1B}[0m
                c.md:3: \(Self.warning)Formatting would change lines 3 to 5. Run `docc-table-format format --write`.\u{1B}[0m

                """)
    }

    @Test(arguments: [["lint"], ["format"], ["lint", "--output-format", "diff"]])
    func colorsTheErrorsOnTheStandardError(command: [String]) throws {
        let workspace = try Workspace(["a.md": CommandTests.unformattable])
        let output = try workspace.run(command + ["--color-diagnostics", "a.md", "missing.md"])
        #expect(output.standardError.contains("missing.md: \(Self.error)"))
        if command != ["lint"] { #expect(output.standardError.contains("a.md:4: \(Self.error)")) }
    }

    @Test(arguments: ["json", "github", "diff"])
    func neverColorsTheOtherFormats(format: String) throws {
        let workspace = try Workspace(["a.md": CommandTests.withError, "c.md": CommandTests.loose])
        let output = try workspace.run("lint", "--output-format", format, "--color-diagnostics", "a.md", "c.md")
        #expect(!output.standardOutput.isEmpty)
        #expect(!output.standardOutput.contains(Self.escape))
    }

    @Test func colorsTheWarningsAndFailuresOfTheTextFormat() throws {
        let empty = "| a | b |\n| --- | --- |\n| 1 | |\n"
        let workspace = try Workspace(["e.md": empty, "u.md": CommandTests.unformattable])
        let output = try workspace.run("lint", "--color-diagnostics", "e.md", "u.md")
        #expect(output.standardOutput.contains("e.md:3: \(Self.warning)Cell 2 is empty"))
        #expect(output.standardOutput.contains("u.md:4: \(Self.error)Formatting the table"))
    }

    @Test func colorsOnlyTheStreamOnATerminal() throws {
        let workspace = try Workspace(["a.md": CommandTests.withError])
        let results = try workspace.runOnTerminal(STDOUT_FILENO, "lint", "a.md", "missing.md")
        #expect(results.terminal.contains("a.md:3: \(Self.error)"))
        #expect(results.other.hasPrefix("missing.md: error: "))
        let errors = try workspace.runOnTerminal(STDERR_FILENO, "lint", "a.md", "missing.md")
        #expect(errors.terminal.contains("missing.md: \(Self.error)"))
        #expect(errors.other.hasPrefix("a.md:3: error: "))
        #expect(!errors.other.contains(Self.escape))
        let plain = try workspace.runOnTerminal(STDOUT_FILENO, "lint", "--no-color-diagnostics", "a.md")
        #expect(plain.terminal.hasPrefix("a.md:3: error: "))
        #expect(!plain.terminal.contains(Self.escape))
    }

    @Test(arguments: [["format"], ["lint", "--output-format", "diff"]])
    func colorsTheTableErrorsOnATerminal(command: [String]) throws {
        let workspace = try Workspace(["u.md": CommandTests.unformattable])
        let colored = try workspace.runOnTerminal(STDERR_FILENO, command + ["u.md"])
        #expect(colored.terminal.contains("u.md:4: \(Self.error)"))
        let plain = try workspace.runOnTerminal(STDERR_FILENO, command + ["--no-color-diagnostics", "u.md"])
        #expect(plain.terminal.hasPrefix("u.md:4: error: "))
        #expect(!plain.terminal.contains(Self.escape))
    }
}
