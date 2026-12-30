# docc-table-format

A formatter and checker for Markdown tables that keeps DocC cell spans intact.
Detailed rules and the reasoning behind them: [Specification.md](docs/ja/DocCTableFormat.docc/Development/Specification.md) and the four articles it lists under Topics, in the same folder.
Behavior that users see is defined in the articles of `docs/ja/DocCTableFormat.docc/Usage`.

## Worktrees

Sessions run in parallel, so make every file change in a git worktree.
Before the first change, enter one with `EnterWorktree`, unless the session is already in a worktree.

## Before handing work back

Run `Scripts/check.sh`, fix what fails, and read the formatted table it prints last.
It runs `swift build`, `swift test` and the lint, and also `Scripts/test-plugins.sh` when `Package.swift`, `Plugins/` or that script differ from `main`.
To run one suite or test while iterating: `swift test --filter <name>`.

## DocC span rules

Follow the rules in [CellSpans.md](docs/ja/DocCTableFormat.docc/Usage/CellSpans.md), which come from swift-cmark's `extensions/table.c`.
In short: only `||` with nothing between the pipes is a column span, `| |` is an empty cell, and a cell that is exactly `^` is a row span.
When in doubt, check how swift-markdown parses the input rather than guessing.

## Swift pitfalls

- Use `fatalError`, not `precondition`, for a halt you add.
  Release builds drop the `precondition` message, and the exit tests check that message.
- In a test file that does `import Markdown`, write `Testing.SourceLocation`.
  swift-markdown also defines a `SourceLocation`, so the bare name is ambiguous.

## Golden fixtures

- After regenerating expected output with `UPDATE_GOLDEN=1 swift test --filter <Suite>`, read the diff before keeping it.
- Fixture tables are broken on purpose.
  Never run a Markdown formatter or linter fix on them.
