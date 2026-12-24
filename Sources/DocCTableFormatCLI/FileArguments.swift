import ArgumentParser
import Foundation

struct FileArguments: ParsableArguments {
    @Argument(
        help: ArgumentHelp(
            "The files to read, or the standard input if there are none.",
            discussion: """
                A path may be a quoted glob pattern: `*` and `?` match within a name, and `**` matches any number of \
                folders. They do not match names that start with a dot.
                """),
        completion: .file())
    var paths: [String] = []

    @Option(
        help: ArgumentHelp(
            "A file, folder or quoted glob pattern to leave out. Can be repeated.", valueName: "pattern"))
    var exclude: [String] = []

    func validate() throws {
        // An unset shell variable would otherwise leave out the whole current folder.
        if exclude.contains("") { throw ValidationError("--exclude needs a pattern.") }
    }

    /// Calls `body` with each input once, and exits with 1 at the end if it returned `false` or threw for any of them.
    ///
    /// An input that fails does not keep the others from being processed.
    func forEachInput(_ body: (Input) throws -> Bool) throws {
        var succeeded = true
        func fail(_ name: String, _ error: any Error) {
            printError("\(name): error: \(error.localizedDescription)")
            succeeded = false
        }
        func process(_ input: Input) {
            do {
                if try !body(input) { succeeded = false }
            } catch {
                fail(input.name, error)
            }
        }

        if paths.isEmpty { process(.standardInput) }
        let exclusions = exclude.map { Exclusion($0) }
        var folders = ResolvedFolders()
        var seen: Set<String> = []
        for path in paths {
            var files = [path]
            // The shell already expands a pattern without quotes, so a file's name may look like one.
            if !FileManager.default.fileExists(atPath: path) && Glob.isPattern(path) {
                let search = GlobSearch(path, excluding: exclusions)
                files = search.files
                for failure in search.failures { fail(failure.path, failure.error) }
                if files.isEmpty && search.failures.isEmpty && !search.hasExclusions {
                    fail(path, InputError(errorDescription: "No file matches this pattern."))
                }
            } else if exclusions.contains(path, folders: &folders) {
                continue
            } else if isFolder(path) {
                fail(path, InputError(errorDescription: "This is a folder. Use a pattern such as '\(path)/**/*.md'."))
                continue
            }
            // Patterns can overlap, and a link can lead to another file of the list.
            for file in files where seen.insert((try? realPath(file)) ?? file).inserted {
                process(.file(file))
            }
        }
        if !succeeded { throw ExitCode.failure }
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
