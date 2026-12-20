# docc-table-format

A formatter and checker for Markdown tables that keeps DocC cell spans intact.

> [!NOTE]
> This package is under development.
> The library lines up the columns of tables, but the `docc-table-format` command does not do anything yet.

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

The requirements and the survey behind them are in [docs/requirements.md](docs/requirements.md) (in Japanese).

## Requirements

- Swift 6.2 or later
- macOS 13 or later

## Development

Build, test and lint:

```bash
swift build
swift test
swift format lint -r -s Package.swift Sources Tests
```

Code style follows [.swift-format](.swift-format).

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
