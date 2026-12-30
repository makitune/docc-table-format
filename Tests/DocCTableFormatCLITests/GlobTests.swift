import Foundation
import Testing

@testable import docc_table_format

/// Article: Choosing-Tables.md「パターンで選ぶ」「ファイルを除外する」
@Suite struct GlobTests {
    static let paths = [
        "a.md", "b/c.md", "b/c/d.md", "b/c/e.txt", ".hidden/f.md", "b/.g.md", "ガイド/表1.md", "[x]/h.md",
    ]

    @Test(arguments: [
        ("*.md", ["a.md"]),
        ("?.md", ["a.md"]),
        // `*` matches no character too.
        ("a*.md", ["a.md"]),
        ("*/*.md", ["[x]/h.md", "b/c.md", "ガイド/表1.md"]),
        // The files of a folder come before those of the folders in it.
        ("**/*.md", ["a.md", "[x]/h.md", "b/c.md", "b/c/d.md", "ガイド/表1.md"]),
        ("b/**", ["b/c.md", "b/c/d.md", "b/c/e.txt"]),
        ("b/**/c/*", ["b/c/d.md", "b/c/e.txt"]),
        ("./b/../b/c.*", ["./b/../b/c.md"]),
        (".hidden/*", [".hidden/f.md"]),
        // Names are compared by character, composed or not.
        ("カ\u{3099}イト\u{3099}/表?.md", ["カ\u{3099}イト\u{3099}/表1.md"]),
        ("*イ*/*", ["ガイド/表1.md"]),
        ("[x]/*.md", ["[x]/h.md"]),
        ("a.md/*", []),
        ("none/*", []),
    ])
    func findsFiles(pattern: String, expected: [String]) throws {
        let workspace = try Workspace(Dictionary(uniqueKeysWithValues: Self.paths.map { ($0, "") }))
        // An absolute pattern, so that the tests need not change the current folder.
        let root = workspace.url.path + "/"
        let files = GlobSearch(root + pattern).files.map { String($0.dropFirst(root.count)) }
        #expect(files == expected)
    }

    @Test func doesNotFollowLinksBelowTwoStars() throws {
        let workspace = try Workspace(["a/b.md": ""])
        let root = workspace.url.path + "/"
        try FileManager.default.createSymbolicLink(atPath: root + "a/loop", withDestinationPath: "..")
        // A link to itself, which cannot be followed.
        try FileManager.default.createSymbolicLink(atPath: root + "a/self", withDestinationPath: "self")
        let search = GlobSearch(root + "**/*.md")
        #expect(search.files == [root + "a/b.md"])
        #expect(search.failures.isEmpty)
    }

    @Test(arguments: [
        ("docs/a.md", "docs/a.md", true),
        ("docs/a.md", "./docs/../docs/a.md", true),
        ("./docs/a.md", "docs/*.md", true),
        ("docs/a.md", "*.md", false),
        // A folder leaves out everything in it.
        ("docs/b/a.md", "docs", true),
        ("docs/b/a.md", "docs/", true),
        ("docs/b/a.md", "d*", true),
        ("docs/b/a.md", "docs/**", true),
        ("docs/b/a.md", "**/b", true),
        ("docs/b/a.md", "b", false),
        ("docs/b/a.md", "doc", false),
        ("docs/b/a.md", "**/b/*.txt", false),
        ("docs/.a.md", "**/*.md", true),
        ("../a.md", "**/*.md", false),
        ("../a.md", "../*.md", true),
        ("/x/a.md", "/x", true),
    ])
    func matchesAFileOrItsFolder(path: String, pattern: String, expected: Bool) {
        var folders = ResolvedFolders()
        let isExcluded = [Exclusion(pattern)].contains(path, folders: &folders)
        #expect(isExcluded == expected)
        // And again, with the folders already resolved.
        let isStillExcluded = [Exclusion(pattern)].contains(path, folders: &folders)
        #expect(isStillExcluded == expected)
    }
}
