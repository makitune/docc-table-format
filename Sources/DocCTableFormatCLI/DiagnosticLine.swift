import DocCTableFormat

/// A mistake as `location: error: message`, with the colors of `swift format lint` if `colored`.
func diagnosticLine(
    _ location: String?, _ severity: DocCTableFormat.Diagnostic.Severity, _ message: String, colored: Bool
) -> String {
    let prefix = location.map { "\($0): " } ?? ""
    guard colored else { return "\(prefix)\(severity.name): \(message)" }
    let color =
        switch severity {
        case .error: "31"
        case .warning: "33"
        }
    return "\(prefix)\u{1B}[1;\(color)m\(severity.name): \u{1B}[0;1m\(message)\u{1B}[0m"
}
