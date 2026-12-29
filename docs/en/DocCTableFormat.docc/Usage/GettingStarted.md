# Getting Started

Install the tool, then check and format your first table.

## Overview

`docc-table-format` has two commands.
`check` shows the mistakes in tables and the lines that formatting would change, without changing a file.
`format` lines up the columns of the tables.

### Install the tool

You need Swift 6.2 or later and macOS 15 or later.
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

This table has no mistakes, but its columns do not line up, so `check` warns about the lines that formatting would change.
The number after the path is the first line of those lines.

```text
guide.md:3: warning: Formatting would change lines 3 to 6. Run `docc-table-format format --write`.
```

If a table has mistakes, their line numbers and descriptions appear before this warning.
<doc:Problems> explains the cause of each and how to fix it.

### Format a table

With `--write`, `format` rewrites the file.

```bash
docc-table-format format --write guide.md
```

It rewrites only the tables and leaves the other lines as they are.
Without `--write`, it leaves the file as it is and writes the result to the standard output.

You can leave out `format`.
`docc-table-format --write guide.md` does the same as the command above.
`docc-table-format` on its own reads the standard input instead of showing the help.
To show the help, run `docc-table-format --help`.
To pass a file or folder named `check`, `lint`, `format` or `help` first, write it as in `./check`.

`format` does not report the mistakes in tables, and leaves those it cannot fix as they are.
To see the mistakes, use `check`.
`lint` is an alias of `check` and does the same.

> Important: `format` turns an empty cell in the body into a span with the cell on its left.
> To keep a cell blank, see "Empty cells" in <doc:CellSpans>.

### Pass several files

List the files one after another, or name a folder or use a pattern.

```bash
docc-table-format check README.md docs
```

<doc:ChoosingTables> explains how to choose files with folders and patterns, and how to leave out files and tables.

Without a file, both `check` and `format` read the standard input.
With `--write`, however, you must pass a file.
Files must be UTF-8.
