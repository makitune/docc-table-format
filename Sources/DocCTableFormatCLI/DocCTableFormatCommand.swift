import ArgumentParser
import DocCTableFormat

@main
struct DocCTableFormatCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "docc-table-format",
        abstract: "Format and check Markdown tables, including DocC cell spans."
    )

    func run() throws {}
}
