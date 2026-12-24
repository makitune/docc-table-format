# docc-table-format

A formatter and checker for Markdown tables that keeps DocC cell spans intact.
Requirements and the reasoning behind them: [docs/requirements.md](docs/requirements.md).

## Worktrees

Sessions run in parallel, so make every file change in a git worktree.
Before the first change, enter one with `EnterWorktree`, unless the session is already in a worktree.

## Before handing work back

Run these in order and fix what fails before moving on:

1. `swift build`
2. `swift test`
   To run one suite or test while iterating: `swift test --filter <name>`.
3. `swift format lint -r -s Package.swift Plugins Sources Tests`
4. If you changed `Plugins/`, run `Scripts/test-plugins.sh`; `swift test` does not cover the plugins.
5. `swift run docc-table-format format Tests/DocCTableFormatTests/Fixtures/format/wide-spans/input.md`, and read the output

## DocC span rules

Follow the rules in the "DocCの結合ルール" section of [docs/requirements.md](docs/requirements.md), which come from swift-cmark's `extensions/table.c`.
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
