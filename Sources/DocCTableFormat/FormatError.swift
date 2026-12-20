import Foundation

extension DocCTableFormat {
    /// Formatting a table would change how the document is parsed, so ``DocCTableFormat/format(_:options:)`` gives no
    /// result.
    public struct FormatError: LocalizedError, Equatable {
        /// The 1-based number of the table's header line in the document.
        ///
        /// When formatting several tables would change the structure, this is usually the first of them.
        public var line: Int

        public init(line: Int) {
            self.line = line
        }

        public var message: String {
            "Formatting the table that starts here would change how the document is parsed, so nothing was formatted."
        }

        public var errorDescription: String? { message }
    }
}
