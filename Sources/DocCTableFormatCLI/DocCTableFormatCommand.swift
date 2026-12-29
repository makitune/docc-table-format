import ArgumentParser
import DocCTableFormat
import Foundation

@main
struct DocCTableFormatCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "docc-table-format",
        abstract: "Format and check Markdown tables, including DocC cell spans.",
        // The generated line shows the subcommand as required.
        usage: "docc-table-format [<subcommand>] [<arguments>]",
        subcommands: [Check.self, Format.self],
        defaultSubcommand: Format.self
    )

    struct Check: ParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "lint",
            abstract: "Report the mistakes in tables and the changes that formatting would make.",
            discussion: """
                Exits with 1 if there is an error or a change, and with 2 if an input cannot be processed \
                or the output cannot be written. 2 wins over 1.
                """,
            aliases: ["check"]
        )

        @Option(
            help: ArgumentHelp(
                "How to show the results: text, json (one array for all files), github (annotations) or diff (a unified "
                    + "diff of what formatting would change). With diff, mistakes in tables are not shown, but an error "
                    + "still makes the exit status 1."))
        var outputFormat: OutputFormat = .text

        @OptionGroup var files: FileArguments
        @OptionGroup var style: StyleArguments

        func run() throws {
            let options = try style.formatOptions()
            var jsonFiles: [JSONFile] = []
            let colorsOutput = files.colors(STDOUT_FILENO)
            let colorsErrors = files.colors(STDERR_FILENO)
            do {
                try files.forEachInput { [outputFormat] input in
                    let report = CheckReport(of: try input.read(), options: options)
                    // Finding the changed lines takes long in a large document, so do it here and not in `body`.
                    let text: String? =
                        switch outputFormat {
                        case .text: report.description(path: input.name, colored: colorsOutput)
                        case .github: report.annotations(path: input.name)
                        case .diff: report.unifiedDiff(path: input.name)
                        case .json: nil
                        }
                    let jsonFile = outputFormat == .json ? report.jsonValue(path: input.name) : nil
                    // Without a formatted text there is no diff, so say why, as `format` does.
                    var formatError: String?
                    if outputFormat == .diff, case .failure(let error) = report.formatted {
                        formatError = diagnosticLine(
                            "\(input.name):\(error.line)", .error, error.message, colored: colorsErrors)
                    }
                    return (text: text, formatError: formatError, jsonFile: jsonFile, isFailure: report.isFailure)
                } body: { _, result in
                    if let formatError = result.formatError { printError(formatError) }
                    if let text = result.text { try printOutput(text) }
                    if let jsonFile = result.jsonFile { jsonFiles.append(jsonFile) }
                    return !result.isFailure
                }
            } catch {
                if outputFormat == .json { try printJSON(jsonFiles) }
                throw error
            }
            if outputFormat == .json { try printJSON(jsonFiles) }
        }

        private func printJSON(_ files: [JSONFile]) throws {
            do {
                try printOutput(JSONFile.encode(files))
            } catch {
                let colored = self.files.colors(STDERR_FILENO)
                printError(diagnosticLine(nil, .error, error.localizedDescription, colored: colored))
                throw ExitCode.processingFailure
            }
        }
    }

    struct Format: ParsableCommand {
        static let configuration = CommandConfiguration(
            abstract: "Line up the columns of tables.",
            discussion: """
                Writes the result to the standard output, or to the files with --write. An empty cell becomes the column \
                span `||`; to keep one, write `-` or `&nbsp;` in it.
                """
        )

        @Flag(help: "Rewrite the files instead of writing the result to the standard output.")
        var write = false

        @OptionGroup var files: FileArguments
        @OptionGroup var style: StyleArguments

        func validate() throws {
            if write && files.paths.isEmpty {
                throw ValidationError("--write needs the files to rewrite.")
            }
        }

        func run() throws {
            let options = try style.formatOptions()
            if write { openStandardErrorIfClosed() }
            let colorsErrors = files.colors(STDERR_FILENO)
            try files.forEachInput { [write] input in
                let source = try input.read()
                let formatted = Result { () throws(DocCTableFormat.FormatError) in
                    try DocCTableFormat.format(source, options: options)
                }
                // Write at once: until `body` runs, another program could save the file, and this would undo that.
                if write, case .success(let text) = formatted, text != source { try input.write(text) }
                return formatted
            } body: { input, result in
                let formatted: String
                do throws(DocCTableFormat.FormatError) {
                    formatted = try result.get()
                } catch {
                    printError(
                        diagnosticLine("\(input.name):\(error.line)", .error, error.message, colored: colorsErrors))
                    return false
                }
                if !write { try printOutput(formatted) }
                return true
            }
        }
    }
}

enum OutputFormat: String, ExpressibleByArgument, CaseIterable {
    case text, json, github, diff
}

struct StyleArguments: ParsableArguments {
    @Option(
        help: ArgumentHelp(
            "The settings file. Without it, \(Configuration.fileName) in the current folder is used if there is one. "
                + "It is a JSON object, and each key is optional: style (\"spaced\" or \"tight\"), maxLineWidth "
                + "(a whole number, at least 1) and alignCellContents (true or false).",
            valueName: "path"),
        completion: .file())
    var config: String?

    @Option(
        help: ArgumentHelp(
            "How to set the text of cells between the pipes: spaced, as in `| a |`, or tight, as in `|a|`. "
                + "The settings file's style is used if this is not given, and spaced if it has none.",
            valueName: "style"))
    var style: Style?

    @Option(
        help: ArgumentHelp(
            "Leave out the spaces around the text of cells in tables with a line wider than this.",
            valueName: "columns"))
    var maxLineWidth: Int?

    @Flag(
        inversion: .prefixedNo,
        help: "Place the text of cells by the alignment of their column (the default).")
    var alignCellContents: Bool?

    /// The options from the command line and the settings file.
    func formatOptions() throws -> DocCTableFormat.FormatOptions {
        .init(
            configuration: try Configuration.load(path: config), style: style, alignCellContents: alignCellContents,
            maxLineWidth: maxLineWidth)
    }

    func validate() throws {
        if let maxLineWidth, maxLineWidth < 1 {
            throw ValidationError("--max-line-width must be at least 1.")
        }
    }
}

/// Sends the standard error to `/dev/null` if it is closed.
///
/// A file that another thread opens for writing would otherwise get its number, and an error printed at that moment would
/// go into the file.
func openStandardErrorIfClosed() {
    guard fcntl(STDERR_FILENO, F_GETFD) == -1 else { return }
    let null = open("/dev/null", O_WRONLY)
    // Opening gives the lowest free number, which is another one if the standard input or output is closed too.
    guard null != -1, null != STDERR_FILENO else { return }
    dup2(null, STDERR_FILENO)
    close(null)
}

func printError(_ message: String) {
    // `write(_:)` would stop the program if the standard error is closed.
    try? FileHandle.standardError.write(contentsOf: Data((message + "\n").utf8))
}
