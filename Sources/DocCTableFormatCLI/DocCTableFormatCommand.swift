import ArgumentParser
import DocCTableFormat
import Foundation

@main
struct DocCTableFormatCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "docc-table-format",
        abstract: "Format and check Markdown tables, including DocC cell spans.",
        subcommands: [Check.self, Format.self]
    )

    struct Check: ParsableCommand {
        static let configuration = CommandConfiguration(
            abstract: "Report the mistakes in tables and the changes that formatting would make.",
            discussion: "Exits with 1 if there is an error or a change, or if a file cannot be read."
        )

        @Option(help: "How to show the results: text, json (one array for all files) or github (annotations).")
        var outputFormat: OutputFormat = .text

        @OptionGroup var files: FileArguments
        @OptionGroup var style: StyleArguments

        func run() throws {
            let options = try style.formatOptions()
            var jsonFiles: [JSONFile] = []
            do {
                try files.forEachInput { input in
                    let report = CheckReport(of: try input.read(), options: options)
                    switch outputFormat {
                    case .text: try printOutput(report.description(path: input.name))
                    case .github: try printOutput(report.annotations(path: input.name))
                    case .json: jsonFiles += report.jsonValue(path: input.name).map { [$0] } ?? []
                    }
                    return !report.isFailure
                }
            } catch {
                if outputFormat == .json { try printOutput(JSONFile.encode(jsonFiles)) }
                throw error
            }
            if outputFormat == .json { try printOutput(JSONFile.encode(jsonFiles)) }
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
            try files.forEachInput { input in
                let source = try input.read()
                let formatted: String
                do throws(DocCTableFormat.FormatError) {
                    formatted = try DocCTableFormat.format(source, options: options)
                } catch {
                    printError("\(input.name):\(error.line): error: \(error.message)")
                    return false
                }
                if !write {
                    try printOutput(formatted)
                } else if formatted != source {
                    try input.write(formatted)
                }
                return true
            }
        }
    }
}

enum OutputFormat: String, ExpressibleByArgument, CaseIterable {
    case text, json, github
}

struct StyleArguments: ParsableArguments {
    @Option(
        help: ArgumentHelp(
            "The settings file. Without it, \(Configuration.fileName) in the current folder is used if there is one.",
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

func printError(_ message: String) {
    // `write(_:)` would stop the program if the standard error is closed.
    try? FileHandle.standardError.write(contentsOf: Data((message + "\n").utf8))
}
