import DocCTableFormat
import Foundation

/// What `lint` finds in one document.
struct CheckReport {
    var source: String
    var diagnostics: [DocCTableFormat.Diagnostic]
    var formatted: Result<String, DocCTableFormat.FormatError>

    /// A run of changed lines that formatting would make.
    struct Hunk: Equatable {
        /// The 1-based number of the first line.
        var line: Int
        var old: [String]
        var new: [String]
    }

    /// Whether the document has an error or formatting would change it. Warnings alone are no failure.
    var isFailure: Bool {
        diagnostics.contains { $0.severity == .error } || formatted != .success(source)
    }

    /// The diagnostics and a warning for each run of lines that formatting would change, one on each line.
    func description(path: String, colored: Bool = false) -> String {
        var lines = diagnostics.map {
            diagnosticLine("\(path):\($0.line)", $0.severity, $0.message, colored: colored)
        }
        switch formatted {
        case .success:
            lines += hunks.map { hunk in
                let range =
                    hunk.old.count == 1 ? "this line" : "lines \(hunk.line) to \(hunk.line + hunk.old.count - 1)"
                return diagnosticLine(
                    "\(path):\(hunk.line)", .warning, "Formatting would change \(range). \(Self.formatAdvice)",
                    colored: colored)
            }
        case .failure(let error):
            lines.append(diagnosticLine("\(path):\(error.line)", .error, error.message, colored: colored))
        }
        return lines.map { $0 + "\n" }.joined()
    }

    /// The same as ``description(path:colored:)``, as GitHub Actions workflow commands that annotate the lines.
    func annotations(path: String) -> String {
        var lines = diagnostics.map {
            Self.annotation($0.severity.name, path: path, line: $0.line, message: $0.message)
        }
        switch formatted {
        case .success:
            lines += hunks.map {
                Self.annotation(
                    "error", path: path, line: $0.line, endLine: $0.line + $0.old.count - 1,
                    message: "Formatting would change these lines. \(Self.formatAdvice)")
            }
        case .failure(let error):
            lines.append(Self.annotation("error", path: path, line: error.line, message: error.message))
        }
        return lines.map { $0 + "\n" }.joined()
    }

    /// The changed lines as a unified diff without context, or nothing if no line changes.
    func unifiedDiff(path: String) -> String {
        let hunks = hunks
        guard !hunks.isEmpty else { return "" }
        var lines = ["--- \(path)", "+++ \(path) (formatted)"]
        for hunk in hunks {
            let count = hunk.old.count
            lines.append("@@ -\(hunk.line),\(count) +\(hunk.line),\(count) @@")
            lines += hunk.old.map { "-" + $0 }
            lines += hunk.new.map { "+" + $0 }
        }
        return lines.map { $0 + "\n" }.joined()
    }

    private static let formatAdvice = "Run `docc-table-format format --write`."

    private static func annotation(
        _ level: String, path: String, line: Int, endLine: Int? = nil, message: String
    ) -> String {
        var properties = "file=\(escape(path, inProperty: true)),line=\(line)"
        if let endLine, endLine != line { properties += ",endLine=\(endLine)" }
        return "::\(level) \(properties)::\(escape(message, inProperty: false))"
    }

    /// Escapes what would end or change a workflow command.
    private static func escape(_ text: String, inProperty: Bool) -> String {
        // By scalars, because `"\r\n"` is a single `Character` that equals neither `"\r"` nor `"\n"`.
        var result = ""
        for scalar in text.unicodeScalars {
            switch scalar {
            case "%": result += "%25"
            case "\r": result += "%0D"
            case "\n": result += "%0A"
            case ":" where inProperty: result += "%3A"
            case "," where inProperty: result += "%2C"
            default: result.unicodeScalars.append(scalar)
            }
        }
        return result
    }

    /// The report as a value to encode, or `nil` if the document has nothing to report.
    func jsonValue(path: String) -> JSONFile? {
        var file = JSONFile(
            path: path, diagnostics: diagnostics.map(JSONFile.Finding.init), formatError: nil, changes: [])
        switch formatted {
        case .success:
            file.changes = hunks.map {
                .init(line: $0.line, count: $0.old.count, old: $0.old, new: $0.new)
            }
        case .failure(let error): file.formatError = .init(line: error.line, message: error.message)
        }
        return file.diagnostics.isEmpty && file.formatError == nil && file.changes.isEmpty ? nil : file
    }

    /// The changed lines.
    var hunks: [Hunk] {
        guard case .success(let formatted) = formatted else { return [] }
        // Formatting keeps the number of lines, so the lines can be compared one by one.
        let old = Self.lines(of: source)
        let new = Self.lines(of: formatted)
        var result: [Hunk] = []
        var rest = old.indices.filter { old[$0] != new[$0] }[...]
        while let first = rest.first {
            // The line numbers of one hunk have no gap.
            let count = zip(rest, first...).prefix { $0 == $1 }.count
            let range = first..<(first + count)
            result.append(.init(line: first + 1, old: old[range].map(String.init), new: new[range].map(String.init)))
            rest = rest.dropFirst(count)
        }
        return result
    }

    /// The lines of `text`, without the line endings of CommonMark.
    ///
    /// By bytes, because splitting by characters is slow for long lines.
    private static func lines(of text: String) -> [Substring] {
        let bytes = text.utf8
        var result: [Substring] = []
        var start = bytes.startIndex
        while let end = bytes[start...].firstIndex(where: { $0 == UInt8(ascii: "\n") || $0 == UInt8(ascii: "\r") }) {
            result.append(text[start..<end])
            start = bytes.index(after: end)
            if bytes[end] == UInt8(ascii: "\r"), start < bytes.endIndex, bytes[start] == UInt8(ascii: "\n") {
                start = bytes.index(after: start)
            }
        }
        result.append(text[start...])
        return result
    }
}

/// One file in the JSON output of `lint`.
struct JSONFile: Encodable, Equatable {
    struct Finding: Encodable, Equatable {
        var line: Int
        var severity: String
        /// The name of the case of `Diagnostic.Problem`.
        var problem: String
        /// The 1-based column of the cell, if the problem is about one.
        var column: Int?
        var message: String

        init(_ diagnostic: DocCTableFormat.Diagnostic) {
            line = diagnostic.line
            severity = diagnostic.severity.name
            message = diagnostic.message
            switch diagnostic.problem {
            case .headerDelimiterCellCount: problem = "headerDelimiterCellCount"
            case .pipeOnlyLine: problem = "pipeOnlyLine"
            case .emptyHeaderCell(let column): (problem, self.column) = ("emptyHeaderCell", column)
            case .rowSpanInHeader(let column): (problem, self.column) = ("rowSpanInHeader", column)
            case .bodyCellCount: problem = "bodyCellCount"
            case .columnSpanInFirstColumn: (problem, column) = ("columnSpanInFirstColumn", 1)
            case .rowSpanInFirstBodyRow(let column): (problem, self.column) = ("rowSpanInFirstBodyRow", column)
            case .rowSpanInsideColumnSpan(let column, _, _, _, _, _, _):
                (problem, self.column) = ("rowSpanInsideColumnSpan", column)
            case .rowSpanWidth(let column, _, _, _, _): (problem, self.column) = ("rowSpanWidth", column)
            case .emptyBodyCell(let column): (problem, self.column) = ("emptyBodyCell", column)
            case .tabInValue(let column): (problem, self.column) = ("tabInValue", column)
            }
        }
    }

    struct FormatFailure: Encodable, Equatable {
        var line: Int
        var message: String
    }

    struct Change: Encodable, Equatable {
        var line: Int
        var count: Int
        var old: [String]
        var new: [String]
    }

    var path: String
    var diagnostics: [Finding]
    /// Set if formatting would change how the document is parsed, in which case there are no `changes`.
    var formatError: FormatFailure?
    var changes: [Change]

    /// A JSON document with a file in each element of an array.
    static func encode(_ files: [JSONFile]) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return String(decoding: try encoder.encode(files), as: UTF8.self) + "\n"
    }
}

extension DocCTableFormat.Diagnostic.Severity {
    var name: String {
        switch self {
        case .error: "error"
        case .warning: "warning"
        }
    }
}

extension CheckReport {
    init(of source: String, options: DocCTableFormat.FormatOptions) {
        let (diagnostics, formatted) = DocCTableFormat.checkAndFormat(source, options: options)
        self.init(source: source, diagnostics: diagnostics, formatted: formatted)
    }
}
