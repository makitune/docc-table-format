import PackagePlugin

/// `swift package docc-table-format [arguments]`
@main
struct DocCTableFormatPlugin: CommandPlugin {
    func performCommand(context: PluginContext, arguments: [String]) async throws {
        try runDocCTableFormat("format", context: context, arguments: arguments)
    }
}
