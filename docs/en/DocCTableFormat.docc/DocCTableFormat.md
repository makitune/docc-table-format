# DocCTableFormat

A formatter and checker for Markdown tables that keeps DocC cell spans intact.

@Metadata {
    @TechnologyRoot
}

## Overview

General Markdown formatters such as Prettier and markdownlint break or reject DocC's cell spans.
`docc-table-format` parses tables with [swift-markdown](https://github.com/swiftlang/swift-markdown), the same parser DocC uses, and rewrites only the tables.

In the next table, "Free" extends over two rows, and "No charge" over two columns.
`docc-table-format` lines up the columns and keeps these spans.

```markdown
| Plan     | Storage | Monthly | Yearly |
| -------- | ------- | ------- | ------ |
| Free     | 1GB     | No charge       ||
| ^        | 2GB     | Shows ads       ||
| Standard | 50GB    | $12     | $120   |
```

| Plan     | Storage | Monthly | Yearly |
| -------- | ------- | ------- | ------ |
| Free     | 1GB     | No charge       ||
| ^        | 2GB     | Shows ads       ||
| Standard | 50GB    | $12     | $120   |

If you are new to the tool, start with <doc:Getting-Started>.

[THIRD-PARTY-NOTICES.txt](https://makitune.github.io/docc-table-format/THIRD-PARTY-NOTICES.txt) has the notices for third-party code used by this site.

## Topics

### Articles

- <doc:Usage>
