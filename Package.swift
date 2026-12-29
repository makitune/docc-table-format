// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "docc-table-format",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "DocCTableFormat", targets: ["DocCTableFormat"]),
        .executable(name: "docc-table-format", targets: ["docc-table-format"]),
        .plugin(name: "DocCTableCheckPlugin", targets: ["DocCTableCheckPlugin"]),
        .plugin(name: "DocCTableCheckBuildPlugin", targets: ["DocCTableCheckBuildPlugin"]),
        .plugin(name: "DocCTableFormatPlugin", targets: ["DocCTableFormatPlugin"]),
    ],
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-markdown.git", from: "0.9.0"),
        .package(url: "https://github.com/apple/swift-argument-parser.git", from: "1.8.2"),
    ],
    targets: [
        .target(
            name: "DocCTableFormat",
            dependencies: [.product(name: "Markdown", package: "swift-markdown")]
        ),
        .executableTarget(
            // The plugins find a product by the name of a target, so this is the name of the product.
            name: "docc-table-format",
            dependencies: [
                "DocCTableFormat",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ],
            path: "Sources/DocCTableFormatCLI"
        ),
        .executableTarget(
            // Only for the build tool plugin.
            name: "docc-table-build-check",
            path: "Sources/DocCTableBuildCheck"
        ),
        .plugin(
            name: "DocCTableCheckPlugin",
            capability: .command(
                intent: .custom(verb: "docc-table-check", description: "Check the tables of Markdown files")),
            dependencies: ["docc-table-format"]
        ),
        .plugin(
            name: "DocCTableFormatPlugin",
            capability: .command(
                intent: .custom(verb: "docc-table-format", description: "Line up the tables of Markdown files"),
                permissions: [.writeToPackageDirectory(reason: "Rewrite the Markdown files.")]),
            dependencies: ["docc-table-format"]
        ),
        .plugin(
            name: "DocCTableCheckBuildPlugin",
            capability: .buildTool(),
            dependencies: ["docc-table-format", "docc-table-build-check"]
        ),
        .testTarget(
            name: "DocCTableFormatTests",
            dependencies: ["DocCTableFormat"],
            exclude: ["Fixtures"]
        ),
        .testTarget(
            name: "DocCTableFormatCLITests",
            dependencies: ["DocCTableFormat", "docc-table-format"]
        ),
    ]
)
