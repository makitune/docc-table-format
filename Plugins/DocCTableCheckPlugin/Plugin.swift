import PackagePlugin

/// `swift package docc-table-check [arguments]`
@main
struct DocCTableCheckPlugin: CommandPlugin {
    func performCommand(context: PluginContext, arguments: [String]) async throws {
        try runDocCTableFormat("lint", context: context, arguments: arguments)
    }
}
