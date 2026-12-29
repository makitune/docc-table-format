import Foundation

/// A path in which `*` and `?` stand for characters of a name and `**` for any number of folders.
///
/// The names are compared as Swift strings and not with `fnmatch`, which takes bytes, so that `?` matches a full width
/// character and composed and decomposed forms of a name are the same.
enum Glob {
    static func isPattern(_ path: some StringProtocol) -> Bool {
        path.contains { $0 == "*" || $0 == "?" }
    }

    /// Whether a name matches one component of a pattern, where `*` stands for any characters and `?` for one.
    static func matches(_ name: Substring, _ pattern: Substring) -> Bool {
        guard let first = pattern.first else { return name.isEmpty }
        if first == "*" {
            let rest = pattern.drop { $0 == "*" }
            return rest.isEmpty || name.indices.contains { matches(name[$0...], rest) }
        }
        guard let character = name.first, first == "?" || first == character else { return false }
        return matches(name.dropFirst(), pattern.dropFirst())
    }
}

/// The search for the files that a glob pattern matches.
struct GlobSearch {
    /// The files, sorted within each folder.
    private(set) var files: [String] = []
    /// Whether the pattern also matched, or would have to look into, something that is left out.
    private(set) var hasExclusions = false
    /// The files and folders that could not be reached or read.
    private(set) var failures: [(path: String, error: any Error)] = []
    private let exclusions: [Exclusion]
    private var folders = ResolvedFolders()

    /// As in a shell, `*`, `?` and `**` do not match names that start with a dot, and `**` does not follow links.
    init(_ pattern: String, excluding exclusions: [Exclusion] = []) {
        self.exclusions = exclusions
        var components = pattern.split(separator: "/")
        // At the end, `**` stands for all files below.
        if components.last == "**" { components.append("*") }
        find(components[...], in: pattern.hasPrefix("/") ? "/" : "")
    }

    /// The files that the pattern `folder/**/*.md` matches, except that `*` and `?` in `folder` stand for themselves.
    init(markdownFilesIn folder: String, excluding exclusions: [Exclusion]) {
        self.exclusions = exclusions
        let root = folder.hasPrefix("/") ? "/" : ""
        find(["**", "*.md"], in: folder.split(separator: "/").reduce(root) { $0 + $1 + "/" })
    }

    /// - Parameter folder: Empty for the current folder, or else a path that ends with `/`.
    private mutating func find(_ components: ArraySlice<Substring>, in folder: String) {
        guard let component = components.first else { return }
        let rest = components.dropFirst()
        if component == "**" {
            find(rest, in: folder)
            for path in paths(in: folder, matching: "*") {
                if !isLink(path) && isFolder(path) == true && !isExcluded(path) { find(components, in: path + "/") }
            }
            return
        }
        for path in Glob.isPattern(component) ? paths(in: folder, matching: component) : [folder + component] {
            // A file does for the last component, and a folder for the others.
            guard isFolder(path) == !rest.isEmpty, !isExcluded(path) else { continue }
            if rest.isEmpty {
                files.append(path)
            } else {
                find(rest, in: path + "/")
            }
        }
    }

    private mutating func paths(in folder: String, matching component: Substring) -> [String] {
        do {
            return try FileManager.default.contentsOfDirectory(atPath: folder.isEmpty ? "." : folder)
                .filter { !$0.hasPrefix(".") && Glob.matches($0[...], component) }
                .sorted().map { folder + $0 }
        } catch {
            fail(folder.isEmpty ? "." : String(folder.dropLast()), error)
            return []
        }
    }

    /// Whether `path` is a folder and not a file, or `nil` if there is neither or it cannot be told.
    private mutating func isFolder(_ path: String) -> Bool? {
        var status = stat()
        if stat(path, &status) == 0 { return status.st_mode & S_IFMT == S_IFDIR }
        let code = errno
        if code != ENOENT && code != ENOTDIR && !isExcluded(path) { fail(path, InputError(code: code)) }
        return nil
    }

    private mutating func fail(_ path: String, _ error: any Error) {
        // `**` looks at a path once for itself and once for what follows it.
        if !failures.contains(where: { $0.path == path }) { failures.append((path, error)) }
    }

    private mutating func isExcluded(_ path: String) -> Bool {
        guard exclusions.contains(path, folders: &folders) else { return false }
        hasExclusions = true
        return true
    }

}

/// A file or folder to leave out, or a glob pattern for them.
///
/// Names that start with a dot match like any other.
struct Exclusion {
    /// The names from the root.
    private var pattern: [Substring]

    init(_ pattern: String) {
        let path = AbsolutePath(pattern)
        // Resolving the path also gives its names the case that they have on the disk.
        // Resolve the links that lead to the file or folder, but not the one that it may be itself: to leave out a link
        // is not to leave out its target.
        var literal = path.names.prefix { !Glob.isPattern($0) }.count
        var folders = ResolvedFolders()
        // A `/` at the end of `pattern` itself would make it lead to the target.
        if literal == path.names.count && isLink("/" + path.names.joined(separator: "/")) { literal -= 1 }
        self.pattern = path.resolved(upTo: literal, folders: &folders).last ?? path.normalized
    }

    /// Whether the pattern matches the path or a folder that it is in.
    ///
    /// - Parameter path: The names from the root.
    fileprivate func matches(_ path: [Substring]) -> Bool {
        Self.matches(path[...], pattern[...])
    }

    private static func matches(_ path: ArraySlice<Substring>, _ pattern: ArraySlice<Substring>) -> Bool {
        // What is left of the path is below the folder that matched.
        guard let component = pattern.first else { return true }
        if component == "**" {
            // At the end, `**` stands for what is below the folder, and not for the folder itself.
            if pattern.count == 1 { return !path.isEmpty }
            return (path.startIndex...path.endIndex).contains { matches(path[$0...], pattern.dropFirst()) }
        }
        guard let name = path.first, Glob.matches(name, component) else { return false }
        return matches(path.dropFirst(), pattern.dropFirst())
    }
}

/// What ``realPath(_:)`` gave for folders, so that the files in one do not resolve it again.
///
/// `nil` is for a folder that does not exist.
typealias ResolvedFolders = [String: String?]

extension [Exclusion] {
    /// Whether the file or folder at `path` is left out, by any of the names that links give it.
    func contains(_ path: String, folders: inout ResolvedFolders) -> Bool {
        if isEmpty { return false }
        let path = AbsolutePath(path)
        // Any of the folders may be the one to leave out, whether the links after it are resolved or not.
        var paths = path.resolved(upTo: path.names.count, folders: &folders)
        if paths.isEmpty { paths = [path.normalized] }
        // Without a link among the folders, all of them give the same names.
        paths = paths.reduce(into: []) { unique, names in
            if !unique.contains(names) { unique.append(names) }
        }
        return contains { exclusion in paths.contains { exclusion.matches($0) } }
    }
}

/// The names that lead from the root to a file or folder.
private struct AbsolutePath {
    /// The names, `..` included.
    var names: [Substring]

    init(_ path: String) {
        let absolute = path.hasPrefix("/") ? path : FileManager.default.currentDirectoryPath + "/" + path
        names = absolute.split(separator: "/").filter { $0 != "." }
    }

    /// The path with the links resolved in the first name, the first two and so on up to `count`.
    ///
    /// Each has no `..`, which after a link goes up from its target, so the names up to the last one are always
    /// resolved.
    /// Folders that do not exist give no path.
    func resolved(upTo count: Int, folders: inout ResolvedFolders) -> [[Substring]] {
        let start = names.lastIndex(of: "..").map { $0 + 1 } ?? 0
        guard start <= count else { return [] }
        return (start...count).compactMap { count in
            let prefix = "/" + names.prefix(count).joined(separator: "/")
            let resolved: String?
            if let known = folders[prefix] {
                resolved = known
            } else {
                resolved = try? realPath(prefix)
                // The whole path may be a file, which no other path goes through.
                if count < names.count { folders.updateValue(resolved, forKey: prefix) }
            }
            return resolved.map { $0.split(separator: "/") + names.dropFirst(count) }
        }
    }

    /// The names with each `..` taken together with the name before it, for a path that does not exist.
    var normalized: [Substring] {
        names.reduce(into: []) { names, name in
            if name == ".." {
                _ = names.popLast()
            } else {
                names.append(name)
            }
        }
    }
}

/// The path of an existing file or folder without links.
///
/// Foundation's `resolvingSymlinksInPath()` drops a leading `/private`, which the current folder's path keeps.
func realPath(_ path: String) throws -> String {
    guard let resolved = realpath(path, nil) else { throw InputError(code: errno) }
    defer { free(resolved) }
    return String(cString: resolved)
}

private func isLink(_ path: String) -> Bool {
    (try? FileManager.default.destinationOfSymbolicLink(atPath: path)) != nil
}
