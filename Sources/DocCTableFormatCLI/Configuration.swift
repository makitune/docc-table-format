import ArgumentParser
import DocCTableFormat
import Foundation

/// The settings file, `.docc-table-format.json` in the current folder, or the one that `--config` names.
///
/// Every key is optional, and a key that is not listed here is an error, so that a typo does not go unnoticed.
struct Configuration: Decodable, Equatable {
    static let fileName = ".docc-table-format.json"

    var alignCellContents: Bool?
    var style: Style?
    var maxLineWidth: Int?
    var requiredHeaders: [String]?

    enum Style: String, Decodable, Equatable {
        case spaced, tight
    }

    private enum Key: String, CodingKey, CaseIterable {
        case alignCellContents, style, maxLineWidth, requiredHeaders
    }

    private struct AnyKey: CodingKey {
        var stringValue: String
        var intValue: Int? { nil }
        init(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }

    init() {}

    init(from decoder: any Decoder) throws {
        let any = try decoder.container(keyedBy: AnyKey.self)
        let unknown = any.allKeys.map(\.stringValue).filter { Key(rawValue: $0) == nil }.sorted()
        if !unknown.isEmpty {
            let known = Key.allCases.map(\.rawValue).joined(separator: ", ")
            throw DecodingError.dataCorrupted(
                .init(
                    codingPath: [],
                    debugDescription:
                        "Unknown key \(unknown.map { "`\($0)`" }.joined(separator: ", ")). The keys are \(known)."
                ))
        }
        let container = try decoder.container(keyedBy: Key.self)
        alignCellContents = try container.decodeIfPresent(Bool.self, forKey: .alignCellContents)
        style = try container.decodeIfPresent(Style.self, forKey: .style)
        // As a `Double`, so that `1.5` is told from text and from a number too big for an `Int`.
        let width = try container.decodeIfPresent(Double.self, forKey: .maxLineWidth)
        if let width {
            guard width >= 1, width < Double(Int.max), width == width.rounded() else {
                throw DecodingError.dataCorruptedError(
                    forKey: .maxLineWidth, in: container, debugDescription: "It must be a whole number, at least 1.")
            }
            maxLineWidth = Int(width)
        }
        requiredHeaders = try container.decodeIfPresent([String].self, forKey: .requiredHeaders)
        if let names = requiredHeaders, names.contains(where: { $0.allSatisfy(\.isWhitespace) }) {
            throw DecodingError.dataCorruptedError(
                forKey: .requiredHeaders, in: container, debugDescription: "A name must not be empty.")
        }
    }

    /// Reads the file at `path`, or else the file in the current folder if there is one, or else nothing is set.
    static func load(path: String?) throws -> Configuration {
        let file = path ?? fileName
        guard path != nil || FileManager.default.fileExists(atPath: file) else { return Configuration() }
        do {
            return try JSONDecoder().decode(Configuration.self, from: try Data(contentsOf: URL(fileURLWithPath: file)))
        } catch let error as DecodingError {
            throw ValidationError("\(file): \(error.explanation)")
        } catch {
            throw ValidationError("\(file): \(error.localizedDescription)")
        }
    }
}

extension DecodingError {
    fileprivate var explanation: String {
        let context: Context
        switch self {
        case .dataCorrupted(let value), .typeMismatch(_, let value), .valueNotFound(_, let value),
            .keyNotFound(_, let value):
            context = value
        @unknown default: return localizedDescription
        }
        let path = context.codingPath.map(\.stringValue).joined(separator: ".")
        return (path.isEmpty ? "" : "`\(path)`: ") + context.debugDescription
    }
}

/// The options that the library takes, settled from the command line, the settings file and the defaults.
struct Settings: Equatable {
    var format: DocCTableFormat.FormatOptions
    var check: DocCTableFormat.CheckOptions

    /// An option on the command line wins over the settings file, which wins over the default.
    /// An option that was not given is `nil`.
    init(
        configuration: Configuration, tight: Bool?, alignCellContents: Bool?, maxLineWidth: Int?
    ) {
        let isTight = tight ?? (configuration.style == .tight)
        format = .init(
            alignsCellContents: alignCellContents ?? configuration.alignCellContents ?? true,
            style: isTight ? .tight : .spaced,
            maxLineWidth: maxLineWidth ?? configuration.maxLineWidth)
        check = .init(requiredHeaders: configuration.requiredHeaders ?? [])
    }
}
