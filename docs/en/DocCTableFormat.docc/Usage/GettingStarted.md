# Getting Started

Install the tool, then check and format your first table.

## Overview

`docc-table-format` has two commands.
`check` shows the mistakes in tables and the lines that formatting would change, without changing a file.
`format` lines up the columns of the tables.

### Install the tool

You need Swift 6.2 or later and macOS 13 or later.
Choose one of these ways, depending on where you use the tool.

- In a SwiftPM project, add the package as a dependency and run the tool as a plugin.
  <doc:ContinuousIntegration> has the steps.
- Anywhere else, get a copy of this repository and build the executable.

To build the executable, run this command in the folder of the repository.

```bash
swift build -c release
```

Copy the resulting `.build/release/docc-table-format` to a folder in your `PATH`.
The commands in these articles assume that `docc-table-format` runs by its name alone.
To try the tool without copying it, run it in the folder of the repository, as in `swift run docc-table-format check README.md`.

For a Mac without Swift, `Scripts/build-universal.sh` builds an executable that runs on both Apple silicon and Intel.
The Mac that builds it needs Xcode.
The resulting `.build/universal/docc-table-format` is not signed or notarized, so macOS may warn about a copy that was downloaded.

### Check a table

As an example, make a file named `guide.md` with this content.

```markdown
# Pricing

| Plan | Price | Notes |
| :-- | --: | --- |
| Free | $0 | For individuals |
| Standard | $12 | For teams |
```

Pass the file to `check`.

```bash
docc-table-format check guide.md
```

This table has no mistakes, but its columns do not line up, so the lines that formatting would change appear as a diff.
The lines with `-` are the current content, and those with `+` are the content after formatting.

```diff
--- guide.md
+++ guide.md (formatted)
@@ -3,4 +3,4 @@
-| Plan | Price | Notes |
-| :-- | --: | --- |
-| Free | $0 | For individuals |
-| Standard | $12 | For teams |
+| Plan     | Price | Notes           |
+| :------- | ----: | --------------- |
+| Free     |    $0 | For individuals |
+| Standard |   $12 | For teams       |
```

If a table has mistakes, their line numbers and descriptions appear before the diff.
<doc:Problems> explains the cause of each and how to fix it.

### Format a table

With `--write`, `format` rewrites the file.

```bash
docc-table-format format --write guide.md
```

It rewrites only the tables and leaves the other lines as they are.
Without `--write`, it leaves the file as it is and writes the result to the standard output.

`format` does not report the mistakes in tables, and leaves those it cannot fix as they are.
To see the mistakes, use `check`.

> Important: `format` turns an empty cell in the body into a span with the cell on its left.
> To keep a cell blank, see "Empty cells" in <doc:CellSpans>.

### Pass several files

List the files one after another, or use a pattern.

```bash
docc-table-format check README.md 'docs/**/*.md'
```

<doc:ChoosingTables> explains how to write patterns and how to leave out files and tables.

Without a file, both `check` and `format` read the standard input.
With `--write`, however, you must pass a file.
Files must be UTF-8.
