import Foundation
import PackagePlugin

/// Runs `docc-table-format <subcommand>` on the package.
///
/// This file is shared by the plugins through symbolic links, because a plugin cannot use another's code.
/// Without files, the tool covers every `.md` file of the package.
func runDocCTableFormat(_ subcommand: String, context: PluginContext, arguments: [String]) throws {
    let root = context.package.directoryURL
    var tool = [subcommand]
    if subcommand == "format" && !arguments.contains("--write") { tool.append("--write") }
    // The tool reads its settings file from the current folder only, and a plugin does not run in the package.
    let settings = root.appending(path: ".docc-table-format.json")
    if !arguments.contains(where: { $0 == "--config" || $0.hasPrefix("--config=") }),
        FileManager.default.fileExists(atPath: settings.path)
    {
        tool += ["--config", settings.path]
    }
    tool += arguments
    if !hasPaths(arguments) { tool.append("**/*.md") }

    let process = Process()
    process.executableURL = try context.tool(named: "DocCTableFormatCLI").url
    process.arguments = tool
    // The patterns and `--exclude` are relative to the package.
    process.currentDirectoryURL = root
    try process.run()
    process.waitUntilExit()
    if process.terminationReason == .uncaughtSignal {
        Diagnostics.error("docc-table-format \(subcommand) was stopped by signal \(process.terminationStatus).")
        exit(1)
    }
    // Exit code 1 is a finding of the tool, which it has already reported.
    if process.terminationStatus != 0 {
        if process.terminationStatus != 1 {
            Diagnostics.error("docc-table-format \(subcommand) exited with \(process.terminationStatus).")
        }
        exit(process.terminationStatus)
    }
}

/// Whether the arguments name a file or pattern, as opposed to only options and their values.
///
/// A value that is missing at the end counts as a path, so that the tool reports it and not a pattern we add.
/// Keep `optionsWithValue` the same as the options of the tool that take a value.
private func hasPaths(_ arguments: [String]) -> Bool {
    let optionsWithValue: Set<String> = ["--exclude", "--config", "--style", "--max-line-width", "--output-format"]
    var index = 0
    while index < arguments.count {
        let argument = arguments[index]
        if argument == "--" {
            return index + 1 < arguments.count
        } else if optionsWithValue.contains(argument) {
            if index + 1 >= arguments.count { return true }
            index += 2
        } else {
            if !argument.hasPrefix("-") { return true }
            index += 1
        }
    }
    return false
}
