import Foundation
import Testing

/// Golden tests: each case is a folder `Fixtures/<group>/<case>/` holding
/// `input.md` and `expected.md`. Set `UPDATE_GOLDEN=1` to rewrite every
/// `expected.md` from the current output instead of comparing.
enum Golden {
    static let fixturesURL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Fixtures")

    static var isUpdating: Bool {
        ProcessInfo.processInfo.environment["UPDATE_GOLDEN"] == "1"
    }

    /// Case names under `Fixtures/<group>/`, sorted. Stops if there are none, as a test without cases is only skipped.
    static func cases(_ group: String) -> [String] {
        let url = fixturesURL.appendingPathComponent(group)
        let names = (try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []
        let cases = names.filter { !$0.hasPrefix(".") }.sorted()
        if cases.isEmpty { fatalError("no golden cases in \(url.path)") }
        return cases
    }

    /// Runs `transform` on the case's `input.md` and compares the result with `expected.md`.
    static func check(
        _ group: String,
        _ name: String,
        sourceLocation: SourceLocation = #_sourceLocation,
        transform: (String) throws -> String
    ) throws {
        let dir = fixturesURL.appendingPathComponent(group).appendingPathComponent(name)
        let input = try String(contentsOf: dir.appendingPathComponent("input.md"), encoding: .utf8)
        let expectedURL = dir.appendingPathComponent("expected.md")
        let actual = try transform(input)

        if isUpdating {
            try actual.write(to: expectedURL, atomically: true, encoding: .utf8)
            return
        }
        let expected = try String(contentsOf: expectedURL, encoding: .utf8)
        // By bytes, since `==` takes composed and decomposed text for the same.
        if !actual.utf8.elementsEqual(expected.utf8) {
            Issue.record(
                "\(group)/\(name): output differs from expected.md\n\(diff(expected: expected, actual: actual))",
                sourceLocation: sourceLocation
            )
        }
    }

    /// Line diff showing only the changed lines: `-N` is line N of expected.md,
    /// `+N` is line N of the actual output.
    static func diff(expected: String, actual: String) -> String {
        let old = expected.split(separator: "\n", omittingEmptySubsequences: false)
        let new = actual.split(separator: "\n", omittingEmptySubsequences: false)
        var lines: [String] = []
        // By bytes, as `check` compares.
        for change in new.difference(from: old, by: { $0.utf8.elementsEqual($1.utf8) }) {
            switch change {
            case .remove(let offset, let line, _): lines.append("-\(offset + 1): \(line)")
            case .insert(let offset, let line, _): lines.append("+\(offset + 1): \(line)")
            }
        }
        return lines.joined(separator: "\n")
    }
}
