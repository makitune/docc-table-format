import Foundation
import PackagePlugin

/// Checks the Markdown files of a target in each build, so that Xcode marks the lines.
///
/// Each target checks only its own files, because a build plugin gets no arguments from the user,
/// and checking the whole package from every target would report each finding several times.
@main
struct DocCTableCheckBuildPlugin: BuildToolPlugin {
    func createBuildCommands(context: PluginContext, target: Target) throws -> [Command] {
        try checkCommands(
            target: target.name, paths: [target.directoryURL], root: context.package.directoryURL,
            workDirectory: context.pluginWorkDirectoryURL,
            tool: context.tool(named: "docc-table-format").url,
            runner: context.tool(named: "docc-table-build-check").url)
    }
}

#if canImport(XcodeProjectPlugin)
    import XcodeProjectPlugin

    extension DocCTableCheckBuildPlugin: XcodeBuildToolPlugin {
        func createBuildCommands(context: XcodePluginContext, target: XcodeTarget) throws -> [Command] {
            // A documentation catalog is listed as one folder.
            let paths = target.inputFiles.map(\.url).filter {
                ["md", "docc"].contains($0.pathExtension) && !$0.lastPathComponent.hasPrefix(".")
            }
            return try checkCommands(
                target: target.displayName, paths: paths, root: context.xcodeProject.directoryURL,
                workDirectory: context.pluginWorkDirectoryURL,
                tool: context.tool(named: "docc-table-format").url,
                runner: context.tool(named: "docc-table-build-check").url)
        }
    }
#endif

/// The command that lints the `.md` files and the folders that have any.
///
/// The command looks for the files in the folders, because a build system keeps the commands of a plugin while files
/// come and go.
private func checkCommands(
    target: String, paths: [URL], root: URL, workDirectory: URL, tool: URL, runner: URL
) throws -> [Command] {
    // Xcode puts the arguments into a shell script without escaping what the shell expands.
    func isSafe(_ url: URL) -> Bool {
        let isSafe = !url.path.contains { "$`\\".contains($0) }
        if !isSafe {
            Diagnostics.warning("Not checked, because the path has `$`, a backtick or a backslash: \(url.path)")
        }
        return isSafe
    }
    // The settings file and the stamp are arguments of every command.
    // The paths of the tools are not checked, because Xcode gives them with `${BUILD_DIR}`, to be replaced.
    if ![root, workDirectory].allSatisfy(isSafe) { return [] }
    let paths = paths.filter(isSafe)
    if paths.isEmpty { return [] }
    // The command touches this file, which has to be there before the first build.
    let stamp = workDirectory.appending(path: "stamp")
    if !FileManager.default.fileExists(atPath: stamp.path) {
        try FileManager.default.createDirectory(at: workDirectory, withIntermediateDirectories: true)
        try Data().write(to: stamp)
    }
    let settings = root.appending(path: ".docc-table-format.json")
    return [
        .buildCommand(
            displayName: "Check the tables of \(target)", executable: runner,
            arguments: [tool.path, stamp.path, settings.path] + paths.map(\.path),
            inputFiles: [stamp], outputFiles: [])
    ]
}
