// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "docc-table-format",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "DocCTableFormat", targets: ["DocCTableFormat"]),
        .executable(name: "docc-table-format", targets: ["DocCTableFormatCLI"]),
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
            name: "DocCTableFormatCLI",
            dependencies: [
                "DocCTableFormat",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ]
        ),
        .testTarget(
            name: "DocCTableFormatTests",
            dependencies: ["DocCTableFormat"],
            exclude: ["Fixtures"]
        ),
        .testTarget(
            name: "DocCTableFormatCLITests",
            dependencies: ["DocCTableFormat", "DocCTableFormatCLI"]
        ),
    ]
)
