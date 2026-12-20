import DocCTableFormat

/// What `check` finds in one document.
struct CheckReport {
    var source: String
    var diagnostics: [DocCTableFormat.Diagnostic]
    var formatted: Result<String, DocCTableFormat.FormatError>

    /// Whether the document has an error or formatting would change it. Warnings alone are no failure.
    var isFailure: Bool {
        diagnostics.contains { $0.severity == .error } || formatted != .success(source)
    }

    /// The diagnostics, one on each line, and the changes that formatting would make.
    func description(path: String) -> String {
        var lines = diagnostics.map { diagnostic in
            let severity =
                switch diagnostic.severity {
                case .error: "error"
                case .warning: "warning"
                }
            return "\(path):\(diagnostic.line): \(severity): \(diagnostic.message)"
        }
        switch formatted {
        case .success(let formatted): lines += diff(to: formatted, path: path)
        case .failure(let error): lines.append("\(path):\(error.line): error: \(error.message)")
        }
        return lines.map { $0 + "\n" }.joined()
    }

    /// The changed lines in the form of a unified diff without context.
    private func diff(to formatted: String, path: String) -> [String] {
        // Formatting keeps the number of lines, so the lines can be compared one by one.
        let old = source.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        let new = formatted.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        let changed = old.indices.filter { old[$0] != new[$0] }
        guard !changed.isEmpty else { return [] }

        var result = ["--- \(path)", "+++ \(path) (formatted)"]
        var rest = changed[...]
        while let first = rest.first {
            // The line numbers of one hunk have no gap.
            let count = zip(rest, first...).prefix { $0 == $1 }.count
            let hunk = first..<(first + count)
            result.append("@@ -\(first + 1),\(count) +\(first + 1),\(count) @@")
            result += old[hunk].map { "-" + $0 }
            result += new[hunk].map { "+" + $0 }
            rest = rest.dropFirst(count)
        }
        return result
    }
}

extension CheckReport {
    init(of source: String, options: DocCTableFormat.FormatOptions) {
        self.init(
            source: source, diagnostics: DocCTableFormat.check(source),
            formatted: Result { () throws(DocCTableFormat.FormatError) in
                try DocCTableFormat.format(source, options: options)
            })
    }
}
