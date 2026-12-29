import ArgumentParser
import DocCTableFormat
import Foundation

struct FileArguments: ParsableArguments {
    @Argument(
        help: ArgumentHelp(
            "The files and folders to read, or the standard input if there are none.",
            discussion: """
                A folder stands for every `.md` file in it and in the folders below it. A path may also be a quoted glob \
                pattern: `*` and `?` match within a name, and `**` matches any number of folders. Neither a folder nor a \
                pattern takes in names that start with a dot.
                """),
        completion: .file())
    var paths: [String] = []

    @Option(
        help: ArgumentHelp(
            "A file, folder or quoted glob pattern to leave out. Can be repeated.", valueName: "pattern"))
    var exclude: [String] = []

    @Flag(
        inversion: .prefixedNo,
        help: ArgumentHelp(
            "Color errors and warnings. Without either flag, they are colored if they are printed to a terminal. "
                + "The json, github and diff results of lint are never colored."))
    var colorDiagnostics: Bool?

    /// Whether to color what is printed to the file of `descriptor`.
    func colors(_ descriptor: Int32) -> Bool {
        colorDiagnostics ?? (isatty(descriptor) != 0)
    }

    func validate() throws {
        // An unset shell variable would otherwise leave out the whole current folder.
        if exclude.contains("") { throw ValidationError("--exclude needs a pattern.") }
    }

    /// Calls `body` with what `compute` gives for each input, and at the end exits with 2 if either of them threw for
    /// any input, or else with 1 if `body` returned `false` for any.
    ///
    /// `compute` runs for several inputs at the same time.
    /// `body` runs for one input after the other, in the order of the arguments, so output belongs there.
    /// An input that fails does not keep the others from being processed.
    func forEachInput<Value>(
        compute: @escaping @Sendable (Input) throws -> Value, body: (Input, Value) throws -> Bool
    ) throws {
        // The threads that parse one document keep about two cores busy.
        // More documents at a time were not faster, and need more memory.
        let limit = max(1, ProcessInfo.processInfo.activeProcessorCount / 2)
        var waiting = inputs()[...]
        var started: [(input: Input, value: Background<Result<Value, any Error>>)] = []
        var rejected = false
        var failed = false
        while true {
            while started.count < limit, let (input, failure) = waiting.popFirst() {
                started.append(
                    (input, Background { Result { if let failure { throw failure } else { try compute(input) } } }))
            }
            if started.isEmpty { break }
            let (input, value) = started.removeFirst()
            do {
                if try !body(input, value.wait().get()) { rejected = true }
            } catch {
                printError(
                    diagnosticLine(input.name, .error, error.localizedDescription, colored: colors(STDERR_FILENO)))
                failed = true
            }
        }
        if failed { throw ExitCode.processingFailure }
        if rejected { throw ExitCode.failure }
    }

    /// The inputs in the order of the arguments, each once, and the folders and patterns that give none, with the reason.
    private func inputs() -> [(input: Input, failure: (any Error)?)] {
        if paths.isEmpty { return [(.standardInput, nil)] }
        var inputs: [(input: Input, failure: (any Error)?)] = []
        let exclusions = exclude.map { Exclusion($0) }
        var folders = ResolvedFolders()
        var seen: Set<String> = []
        for path in paths {
            var files = [path]
            // The shell already expands a pattern without quotes, so a file's name may look like one.
            let isPattern = !FileManager.default.fileExists(atPath: path) && Glob.isPattern(path)
            if !isPattern && exclusions.contains(path, folders: &folders) { continue }
            if isPattern || isFolder(path) {
                let search =
                    isPattern
                    ? GlobSearch(path, excluding: exclusions)
                    : GlobSearch(markdownFilesIn: path, excluding: exclusions)
                files = search.files
                inputs += search.failures.map { (.file($0.path), $0.error) }
                if files.isEmpty && search.failures.isEmpty && !search.hasExclusions {
                    let message = isPattern ? "No file matches this pattern." : "This folder has no .md file."
                    inputs.append((.file(path), InputError(errorDescription: message)))
                }
            }
            // Folders and patterns can overlap, and a link can lead to another file of the list.
            for file in files where seen.insert((try? realPath(file)) ?? file).inserted {
                inputs.append((.file(file), nil))
            }
        }
        return inputs
    }
}

/// A document to read.
enum Input {
    case standardInput
    case file(String)

    var name: String {
        switch self {
        case .standardInput: "<stdin>"
        case .file(let path): path
        }
    }

    func read() throws -> String {
        let data =
            switch self {
            case .standardInput: try FileHandle.standardInput.readToEnd() ?? Data()
            case .file(let path): try Data(contentsOf: Self.url(of: path))
            }
        // Foundation's `String` initializers drop a byte order mark.
        // This one keeps it, but replaces invalid bytes.
        let text = String(decoding: data, as: UTF8.self)
        guard text.utf8.elementsEqual(data) else { throw InputError(errorDescription: "This is not valid UTF-8.") }
        return text
    }

    /// Overwrites the file.
    func write(_ text: String) throws {
        guard case .file(let path) = self else { fatalError("the standard input cannot be written") }
        // An atomic write keeps the file if it fails, but it would replace a link by a file and a read-only file too.
        let url = try Self.url(of: path)
        guard FileManager.default.isWritableFile(atPath: url.path) else {
            throw InputError(errorDescription: "This file is read-only.")
        }
        try Data(text.utf8).write(to: url, options: .atomic)
    }

    /// The URL of an existing file, without links.
    ///
    /// A URL of `path` itself would lead to another file if `..` comes after a link, because `URL` removes both names.
    private static func url(of path: String) throws -> URL {
        URL(fileURLWithPath: try realPath(path))
    }
}

extension ExitCode {
    /// An input could not be processed, or the output could not be written.
    /// `failure` is for what was found in the documents.
    static let processingFailure = ExitCode(2)
}

struct InputError: LocalizedError {
    var errorDescription: String?
}

extension InputError {
    /// - Parameter code: A value of `errno`.
    init(code: Int32) {
        self.init(errorDescription: String(cString: strerror(code)) + ".")
    }
}

/// Writes to the standard output, and unlike `print` throws if that fails.
func printOutput(_ text: String) throws {
    try FileHandle.standardOutput.write(contentsOf: Data(text.utf8))
}

func isFolder(_ path: String) -> Bool {
    var isDirectory: ObjCBool = false
    return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) && isDirectory.boolValue
}
