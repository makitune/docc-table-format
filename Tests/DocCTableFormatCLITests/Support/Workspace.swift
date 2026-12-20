import Foundation

/// A temporary folder in which a test runs the built command. It is deleted with the object.
final class Workspace {
    struct Output: Equatable {
        var status: Int32
        var standardOutput: String
        var standardError: String
    }

    let url: URL

    init(_ files: [String: String] = [:]) throws {
        url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        for (path, text) in files { try write(Data(text.utf8), to: path) }
    }

    deinit {
        try? FileManager.default.removeItem(at: url)
    }

    func write(_ data: Data, to path: String) throws {
        let file = url.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: file)
    }

    func data(_ path: String) throws -> Data {
        try Data(contentsOf: url.appendingPathComponent(path))
    }

    /// The text of a file, byte order mark included.
    func text(_ path: String) throws -> String {
        String(decoding: try data(path), as: UTF8.self)
    }

    func run(_ arguments: String..., input: Data = Data()) throws -> Output {
        try run(arguments, input: input)
    }

    func run(_ arguments: [String], input: Data = Data()) throws -> Output {
        try run(Self.command, arguments, input: input)
    }

    /// Runs a shell script, in which `$0` is the built command.
    func runScript(_ script: String) throws -> Output {
        try run(URL(fileURLWithPath: "/bin/sh"), ["-c", script, Self.command.path], input: Data())
    }

    private func run(_ executable: URL, _ arguments: [String], input: Data) throws -> Output {
        // The output goes to files, which cannot fill up as a pipe can.
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        func handle(_ name: String, _ data: Data = Data()) throws -> FileHandle {
            let file = folder.appendingPathComponent(name)
            try data.write(to: file)
            return try FileHandle(forUpdating: file)
        }

        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.currentDirectoryURL = url
        process.standardInput = try handle("in", input)
        process.standardOutput = try handle("out")
        process.standardError = try handle("err")
        try process.run()
        process.waitUntilExit()
        func output(_ name: String) throws -> String {
            String(decoding: try Data(contentsOf: folder.appendingPathComponent(name)), as: UTF8.self)
        }
        return Output(
            status: process.terminationStatus, standardOutput: try output("out"), standardError: try output("err"))
    }

    /// The command that was built with these tests, which is next to the test bundle.
    private static let command: URL = {
        var info = Dl_info()
        guard dladdr(#dsohandle, &info) != 0, let path = info.dli_fname else {
            fatalError("the test bundle has no path")
        }
        var folder = URL(fileURLWithPath: String(cString: path))
        while folder.path != "/" {
            folder.deleteLastPathComponent()
            let command = folder.appendingPathComponent("docc-table-format")
            if FileManager.default.isExecutableFile(atPath: command.path) { return command }
        }
        fatalError("the command is not built")
    }()
}
