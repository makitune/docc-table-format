import Foundation

extension DocCTableFormat {
    /// Formatting a table would change how the document is parsed, so ``DocCTableFormat/format(_:options:)`` gives no
    /// result.
    public struct FormatError: LocalizedError, Equatable {
        /// The 1-based number of the table's header line in the document.
        ///
        /// Only `\n`, `\r\n` and `\r` end a line, so the number can be lower than the one in swift-markdown.
        ///
        /// When formatting several tables would change the structure, this is usually the first of them.
        public var line: Int

        public init(line: Int) {
            self.line = line
        }

        public var message: String {
            "Formatting the table that starts here would change how the document is parsed, so nothing was formatted. "
                + "The usual causes are tabs that indent the table deeper than the text of its block directive, a `}` at the "
                + "end of the header row, and a link definition right above the table. Change that, or put "
                + "`<!-- docc-table-ignore -->` right above the table to leave it as it is."
        }

        public var errorDescription: String? { message }
    }
}
