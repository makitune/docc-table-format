# DocCTableFormat

A formatter and checker for Markdown tables that keeps DocC cell spans intact.

@Metadata {
    @TechnologyRoot
}

## Overview

General Markdown formatters such as Prettier and markdownlint break or reject DocC's cell spans.
`docc-table-format` parses tables with [swift-markdown](https://github.com/swiftlang/swift-markdown), the same parser DocC uses, and rewrites only the tables.

## Topics

### Writing tables

- <doc:CellSpans>
