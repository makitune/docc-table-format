import Foundation

/// Runs `docc-table-format lint` for the build tool plugin: `<tool> <stamp> <settings> <path>...`
///
/// A shell script in the plugin would not do, because Xcode puts the arguments of a command into a script of its own,
/// where the shell expands them.
@main
enum BuildCheck {
    static func main() throws {
        let arguments = Array(CommandLine.arguments.dropFirst())
        let (tool, stamp, settings) = (arguments[0], arguments[1], arguments[2])

        // A build system skips a command whose inputs have not changed, and shows no marks for it.
        // This input is touched, so that the command runs again in the next build.
        try Data().write(to: URL(fileURLWithPath: stamp))

        let paths = arguments.dropFirst(3).filter(hasMarkdown)
        if paths.isEmpty { return }
        var lint = ["lint"]
        // A command starts in another folder, so the tool would not find the settings file by itself.
        if FileManager.default.fileExists(atPath: settings) { lint += ["--config", settings] }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = lint + paths
        let pipe = Pipe()
        process.standardOutput = pipe
        try process.run()
        let output = try pipe.fileHandleForReading.readToEnd() ?? Data()
        process.waitUntilExit()
        try FileHandle.standardOutput.write(contentsOf: output)

        if process.terminationReason == .uncaughtSignal { exit(2) }
        // Status 1 also covers a change that formatting would make, which is a warning.
        // Only an error should fail the build, and a status of 0 with an error in the output would make Xcode complain.
        if process.terminationStatus == 1 && !hasError(String(decoding: output, as: UTF8.self)) { return }
        exit(process.terminationStatus)
    }

    /// Whether a line is `path:line: error: message`. A path may contain `: error: ` by itself.
    private static func hasError(_ output: String) -> Bool {
        output.split(whereSeparator: \.isNewline).contains { $0.contains(#/:[0-9]+: error: /#) }
    }

    /// Whether the path is a file, or a folder with a `.md` file, as the tool fails on a folder without one.
    private static func hasMarkdown(_ path: String) -> Bool {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) else { return false }
        if !isDirectory.boolValue { return true }
        // The enumerator lists nothing for a link to a folder.
        let enumerator = FileManager.default.enumerator(
            at: URL(fileURLWithPath: path).resolvingSymlinksInPath(), includingPropertiesForKeys: nil,
            options: .skipsHiddenFiles)
        while let url = enumerator?.nextObject() as? URL {
            // The tool takes neither a folder named like this nor a link to nothing.
            var isFolder: ObjCBool = false
            if url.pathExtension == "md", FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder),
                !isFolder.boolValue
            {
                return true
            }
        }
        return false
    }
}
