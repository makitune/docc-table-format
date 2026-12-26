# docc-table-format

A formatter and checker for Markdown tables that keeps DocC cell spans intact.

> [!NOTE]
> This package is under development.

## Why

General Markdown formatters such as Prettier and markdownlint break or reject DocC's cell spans.
This tool parses tables with [swift-markdown](https://github.com/swiftlang/swift-markdown), the same parser DocC uses, and rewrites only the tables.

DocC table spans:

- A column span is `||` with nothing between the pipes.
  `| |` with a space is an ordinary empty cell.
- A row span is a cell that holds exactly `^`.

```markdown
| Item | Description | Notes |
| --- | --- | --- |
| big || small |
| ^ || more |
```

The [specification](docs/ja/DocCTableFormat.docc/Development/Specification.md) and the [survey behind the design](docs/ja/DocCTableFormat.docc/Development/DesignBackground.md) are in Japanese.

## Requirements

- Swift 6.2 or later
- macOS 13 or later

## Usage

Show the mistakes in tables and the changes that formatting would make, without changing a file:

```bash
swift run docc-table-format check README.md 'docs/**/*.md'
```

Line up the columns of the tables, in the files or on the standard output:

```bash
swift run docc-table-format format --write 'docs/**/*.md'
swift run docc-table-format format README.md
```

Without a path, both commands read the standard input.
Files must be UTF-8.

`check` exits with 1 if there is an error, if formatting would change a file, or if a file cannot be read.
A warning alone does not make it fail, but the empty cell that it warns about does if formatting would change it.
`format` exits with 1 if it cannot read, format or write a file, and leaves that file as it was.
Both exit with 1 if no file matches a pattern.
`format` says nothing about the mistakes in tables, some of which it leaves as they are, so run `check` to see them.

`check` shows its results as text by default.
`--output-format` chooses another form for other tools:

```bash
swift run docc-table-format check --output-format json 'docs/**/*.md'
swift run docc-table-format check --output-format github 'docs/**/*.md'
```

- `text` is the default: one line for each mistake, and the changes as a diff.
- `json` writes one array for all the files, with an object for each file that has something to report.
  Files with nothing to report are left out, so the array is empty if there is none.
- `github` writes GitHub Actions annotations that mark the lines.
  Its `file` is the path as you passed it, so run it at the root of the repository for the annotations to find the files.
- The exit code is the same in every form.
  A file that cannot be read is reported on the standard error, whatever the form.

### SwiftPM plugins

Two command plugins run the tool from a SwiftPM project.
Add the package as a dependency:

```swift
.package(url: "https://github.com/<owner>/docc-table-format.git", from: "<version>")
```

Then run them in the project:

```bash
swift package docc-table-check
swift package --allow-writing-to-package-directory docc-table-format
```

- `docc-table-check` runs `check` and needs no permission, so it suits CI.
- `docc-table-format` runs `format --write`, which rewrites files, so SwiftPM asks for the permission to write to the package directory.
- Without files, both cover every `.md` file of the package, except those below folders whose names start with a dot, such as `.build`.
  Other folders, such as `node_modules`, are still covered, so leave them out with `--exclude`.
  A package without a `.md` file fails with "No file matches this pattern."
- Other arguments go to the command as they are, so `swift package docc-table-check --exclude docs/archive` and `swift package docc-table-check README.md` work.
- The plugins run the tool in the package's root folder, wherever in the package you run them.
  Patterns, files and `--exclude` are relative to the root.
  The command reads the root's `.docc-table-format.json`, unless you pass `--config`.
- If the command fails, for example because `check` finds a change, the plugin fails with a nonzero exit code, and SwiftPM may not keep the command's own code.
- Messages from `check` name the command, as in `docc-table-format format --write`; with the plugin, run `swift package --allow-writing-to-package-directory docc-table-format` instead.

### Empty cells

`format` turns an empty cell `| |` in the body into the column span `||`, which joins it to the cell on its left.
To keep a cell blank, write `-` or `&nbsp;` in it.

The first cell of a row cannot be a span, so `check` reports an error if it is empty.
`format` turns no empty cell of a table with an error into a span.

### Choosing files

Quote a glob pattern to let the command expand it instead of the shell.
`*` and `?` match within a name, and `**` matches any number of folders.
They skip names that start with a dot, such as `.build`.

Leave out files with `--exclude`, which takes a file, a folder or a pattern, relative to the current folder, and can be repeated:

```bash
swift run docc-table-format check '**/*.md' --exclude docs/archive --exclude '**/node_modules'
```

### Leaving out a table

A table right below this comment is neither checked nor formatted:

```markdown
<!-- docc-table-ignore -->
| a | b |
| - | - |
| 1 | |
```

In a block quote or a list, put the comment in the same quote or list item, right above the table.
On the line of a checkbox, as in `- [ ] <!-- docc-table-ignore -->`, the comment is part of the item's text and does not work, so put it on the line below.

### Block quotes and lists

Tables in block quotes and lists are checked and formatted too.
The markers at the start of their lines, such as `>` and `- `, stay as they are, except that tabs among them become spaces.

The pipes line up only between lines whose markers and indentation are as wide.
A table that starts on the line of a list item's bullet lines up, since the other lines of the item are indented as far.
One that starts after a checkbox, as in `- [ ] | a |`, does not: with the other lines indented as far, it would no longer be a table.

### Style

| Option                     | Effect                                                                       |
| -------------------------- | ---------------------------------------------------------------------------- |
| `--style <style>`          | `spaced` (default), as in `\| a \|`, or `tight`, as in `\|a\|`               |
| `--max-line-width <n>`     | Use `tight` only in tables with a line wider than `n` columns                |
| `--no-align-cell-contents` | Start the text of every cell at the left, whatever its column's alignment is |
| `--config <path>`          | Read the [settings file](#settings-file) at `path`                           |

Use the same options for `check` and `format`.
`--style spaced` and `--align-cell-contents` undo what the settings file sets.

### Settings file

The settings go in a JSON file named `.docc-table-format.json` in the current folder, which both commands read if it exists.
`--config <path>` reads another file instead.
A settings file that cannot be read, is not valid JSON or has a wrong value stops the command with the exit code 64.
That includes a `--config` file that does not exist.
All keys are optional, and an unknown key is an error, so a typo does not go unnoticed.

```json
{
  "style": "tight",
  "maxLineWidth": 100,
  "alignCellContents": false
}
```

| Key                 | Value                           | Effect                                                                |
| ------------------- | ------------------------------- | --------------------------------------------------------------------- |
| `style`             | `"spaced"` (default), `"tight"` | The same as `--style`                                                 |
| `maxLineWidth`      | a whole number, 1 or more       | The same as `--max-line-width`; there is no limit if you leave it out |
| `alignCellContents` | `true` (default), `false`       | The opposite of `--no-align-cell-contents`                            |

An option on the command line wins over the file, and the file wins over the default.
A `maxLineWidth` in the file can be replaced with another width, but not removed from the command line.

## Development

Build, test and lint:

```bash
swift build
swift test
swift format lint -r -s Package.swift Plugins Sources Tests
```

Code style follows [.swift-format](.swift-format).

To test the [SwiftPM plugins](#swiftpm-plugins), which `swift test` does not cover, run:

```bash
Scripts/test-plugins.sh
```

It runs them on a scratch package that depends on this one, and takes about half a minute.

### Universal binary (macOS)

To build a release binary that runs on both Apple silicon and Intel Macs without a Swift toolchain on the target machine, run:

```bash
Scripts/build-universal.sh
```

It writes `.build/universal/docc-table-format`; pass a file path (not a directory) to write it elsewhere.
Building needs a Swift toolchain with Xcode, and takes about half a minute.
The binary is not signed or notarized, so Gatekeeper may warn about a copy that was downloaded.
Linux is not covered.

### Documentation site

The articles are DocC catalogs in Japanese (`docs/ja`) and English (`docs/en`), with the same file names in both, so that the link at the top of a page can switch the language.
To check their tables and build the site, which needs Xcode, run:

```bash
Scripts/build-docs.sh
```

It writes `.build/docs/docc-table-format`.
To view the site, serve `.build/docs` and open <http://localhost:8000/docc-table-format/>:

```bash
python3 -m http.server -d .build/docs
```

### Golden tests

Table cases live in `Tests/DocCTableFormatTests/Fixtures/<group>/<case>/`, each with an `input.md` and an `expected.md`.
A test reads every case in its group with `Golden.cases("<group>")` and compares it with `Golden.check`.
On a mismatch it prints only the lines that differ.

To regenerate the expected output from the current code, run:

```bash
UPDATE_GOLDEN=1 swift test
```

Review the diff before committing it.

The tables in the fixtures are broken on purpose.
Do not run a Markdown formatter or linter fix on them, including format-on-save in your editor.

### Claude Code

The repository ships a project configuration in `.claude/`:

- `settings.json` allows the build, test and lint commands above to run without a prompt.
- A PostToolUse hook runs `swift format` on each `.swift` file that Claude edits.
- A Stop hook runs `swift build` and `swift test` before Claude finishes, if a `.swift` file is uncommitted or was committed since the session started.
  While either fails, Claude has to keep working; after three blocks in a row the hook lets the turn end and says so.
- Both hooks need [`jaq`](https://github.com/01mf02/jaq); without it, they report an error and do nothing.
- `settings.json` also enables the `swift-lsp` plugin from the `claude-plugins-official` marketplace, which gives Claude go-to-definition, references and type information through `sourcekit-lsp`.
  `sourcekit-lsp` ships with Xcode and the Swift toolchain.

Agent-specific instructions are in [CLAUDE.md](CLAUDE.md).
