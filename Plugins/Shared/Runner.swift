import Foundation
import PackagePlugin

/// Runs `docc-table-format <subcommand>` on the package.
///
/// This file is shared by the plugins through symbolic links, because a plugin cannot use another's code.
/// Without files, the tool covers every `.md` file of the package, or of the targets that `--target` names.
/// Xcode passes `--target` for the targets chosen in the menu of the plugin.
func runDocCTableFormat(_ subcommand: String, context: PluginContext, arguments: [String]) throws {
    let root = context.package.directoryURL
    var tool = [subcommand]
    // After `--`, `--write` is the name of a file.
    if subcommand == "format" && !arguments.prefix(while: { $0 != "--" }).contains("--write") { tool.append("--write") }
    let (names, rest) = extractTargets(arguments)
    // Before the arguments, so that an option that lacks its value at the end does not take a folder as one.
    tool += folders(of: names, in: context.package)
    tool += rest
    if names.isEmpty && !hasPaths(rest) { tool.append("**/*.md") }

    let process = Process()
    process.executableURL = try context.tool(named: "docc-table-format").url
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

/// The names given by `--target`, which the tool does not have, and the other arguments.
private func extractTargets(_ arguments: [String]) -> (names: [String], rest: [String]) {
    var names: [String] = []
    var rest: [String] = []
    var remaining = arguments[...]
    while let argument = remaining.popFirst() {
        if argument == "--" {
            rest.append(argument)
            rest += remaining
            break
        } else if argument == "--target" {
            guard let name = remaining.popFirst() else {
                Diagnostics.error("Missing value for '--target'.")
                exit(1)
            }
            names.append(name)
        } else if argument.hasPrefix("--target=") {
            names.append(String(argument.dropFirst("--target=".count)))
        } else {
            rest.append(argument)
        }
    }
    return (names, rest)
}

/// The folders of the targets, relative to the package where they are in it.
///
/// Xcode can name targets without Markdown files along with others, so those are left out.
/// If none has any, all stay, so that the tool reports them.
private func folders(of names: [String], in package: Package) -> [String] {
    let targets = names.map { name -> any Target in
        // Not `targets(named:)`, which also finds the targets of dependencies.
        guard let target = package.targets.first(where: { $0.name == name }) else {
            Diagnostics.error("This package has no target named '\(name)'.")
            exit(1)
        }
        return target
    }
    let withMarkdown = targets.filter { hasMarkdown($0.directoryURL.path) }
    let root = package.directoryURL.path
    return (withMarkdown.isEmpty ? targets : withMarkdown).map { target in
        let path = target.directoryURL.path
        if path == root { return "." }
        guard path.hasPrefix(root + "/") else { return path }
        let relative = String(path.dropFirst(root.count + 1))
        return relative.hasPrefix("-") ? "./" + relative : relative
    }
}

/// Whether the folder has a `.md` file that the tool would take from it.
///
/// A folder that cannot be read counts, so that the tool reports it.
private func hasMarkdown(_ folder: String) -> Bool {
    guard let names = try? FileManager.default.contentsOfDirectory(atPath: folder + "/") else { return true }
    return names.contains { name in
        let path = folder + "/" + name
        var isFolder: ObjCBool = false
        // A link to nothing does not exist.
        if name.hasPrefix(".") || !FileManager.default.fileExists(atPath: path, isDirectory: &isFolder) { return false }
        if !isFolder.boolValue { return name.hasSuffix(".md") }
        // As the tool does, do not follow a link to a folder.
        return (try? FileManager.default.destinationOfSymbolicLink(atPath: path)) == nil && hasMarkdown(path)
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
