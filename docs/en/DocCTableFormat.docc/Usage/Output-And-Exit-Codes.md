# Output Formats and Exit Codes

The exit codes of `lint` and `format`, and the output formats of `lint`.

## Overview

For how the SwiftPM plugins differ, see <doc:Continuous-Integration>.

### Exit codes

| Exit code | `lint`                                   | `format`                              |
| --------- | ---------------------------------------- | ------------------------------------- |
| 0         | There is no error and no formatting diff | Everything was processed              |
| 1         | There is an error or a formatting diff   | Formatting would change the structure |
| 2         | Reading or writing failed, or a folder or pattern without files was given       ||
| 64        | An option or the settings file is wrong                                         ||

If both 1 and 2 apply, the exit code is 2.

A warning about a mistake in a table is not itself a failure.
However, in a table without errors, `format` turns an empty cell into `||`, which makes a diff, so the exit code is 1.

If a file fails, the remaining files are still processed.
A file that `format --write` fails on stays as it was.

### Choose the output form

`--output-format` chooses the form of the results of `lint`.

| Value            | Output                                                                    |
| ---------------- | ------------------------------------------------------------------------- |
| `text` (default) | One line for each mistake and for each place that formatting would change |
| `github`         | GitHub Actions annotations that mark the lines                            |
| `json`           | A single array, for other tools to process                                |
| `diff`           | Only what formatting would change, as a unified diff                      |

The exit code is the same in every form.
Errors about files that cannot be read and folders and patterns without files go to the standard error in every form.

As an example, check this `broken.md`.

```markdown
| Item | Value |
| --- | --- |
| ^ | 1 |
| Color | Red |
```

### Read the text output

Run this at the root of the repository.

```bash
docc-table-format lint broken.md
```

```text
broken.md:3: error: Cell 1 of the first body row is `^`, which would span into the header.
broken.md:1: warning: Formatting would change lines 1 to 4. Run `docc-table-format format --write`.
```

Each line is one finding: `path:line: error` or `warning`, then the message.
Each run of lines that formatting would change gets one warning.
With such a warning, the exit code is 1.

### Make GitHub Actions annotations

Run this in the root of the repository.

```bash
docc-table-format lint --output-format github broken.md
```

```text
::error file=broken.md,line=3::Cell 1 of the first body row is `^`, which would span into the header.
::error file=broken.md,line=1,endLine=4::Formatting would change these lines. Run `docc-table-format format --write`.
```

GitHub Actions reads this output and annotates the lines.
Errors and formatting diffs become `::error`, and warnings become `::warning`.
`file` is the path exactly as you passed it.
Run the command in the root of the repository, so that the annotations find the files.

### Get the results as JSON

The result of `--output-format json` is an array with an item for each file.
For the same `broken.md`, it looks like this.

```json
[
  {
    "changes" : [
      {
        "count" : 4,
        "line" : 1,
        "new" : [
          "| Item  | Value |",
          "| ----- | ----- |",
          "| ^     | 1     |",
          "| Color | Red   |"
        ],
        "old" : [
          "| Item | Value |",
          "| --- | --- |",
          "| ^ | 1 |",
          "| Color | Red |"
        ]
      }
    ],
    "diagnostics" : [
      {
        "column" : 1,
        "line" : 3,
        "message" : "Cell 1 of the first body row is `^`, which would span into the header.",
        "problem" : "rowSpanInFirstBodyRow",
        "severity" : "error"
      }
    ],
    "path" : "broken.md"
  }
]
```

A file with nothing to report is not in the array.
If no file has anything to report, the array is empty.

| Place         | Key           | Content                                                                             |
| ------------- | ------------- | ----------------------------------------------------------------------------------- |
| File          | `path`        | The path as you passed it                                                           |
| ^             | `diagnostics` | An array of errors and warnings                                                     |
| ^             | `changes`     | An array of the lines that formatting would change (one item for each run of lines) |
| ^             | `formatError` | `line` and `message`, only for a document that cannot be formatted                  |
| `diagnostics` | `line`        | The line number                                                                     |
| ^             | `column`      | The number of the cell from the left (only for a mistake in a cell)                 |
| ^             | `severity`    | `error` or `warning`                                                                |
| ^             | `problem`     | The name of the kind of mistake                                                     |
| ^             | `message`     | The message in English                                                              |
| `changes`     | `line`        | The number of the first line that changes                                           |
| ^             | `count`       | The number of lines that change                                                     |
| ^             | `old`         | An array of the current lines                                                       |
| ^             | `new`         | An array of the lines after formatting                                              |

Lines and cells are numbered from 1.
<doc:Problems> lists the names that appear in `problem`.
If there is a `formatError`, `changes` is an empty array.

### Show only what formatting would change

`--output-format diff` shows only what formatting would change, as a unified diff, instead of the problems.
It does not rewrite the files.

```bash
docc-table-format lint --output-format diff broken.md
```

```text
--- broken.md
+++ broken.md (formatted)
@@ -1,4 +1,4 @@
-| Item | Value |
-| --- | --- |
-| ^ | 1 |
-| Color | Red |
+| Item  | Value |
+| ----- | ----- |
+| ^     | 1     |
+| Color | Red   |
```

The diff has no unchanged lines around the changes.
The diff is meant to be read and does not show line endings such as `\r\n`, so tools like `patch` may fail to apply it.
To change the files, use `format --write`.
Problems in tables are not shown, but the exit code is the same as in the other forms.
So a file with an error and no line to change ends with 1 and prints nothing.
A document with a table whose structure formatting would change has no diff, so its error goes to the standard error.

### Color the output

The results in the `text` form and the errors on the standard error are colored when they are printed to a terminal.
The same applies to the errors of `format`.
The standard output and the standard error are checked separately, so output to a file or pipe has no color control characters.

`--color-diagnostics` colors them wherever they go, and `--no-color-diagnostics` turns the colors off.
The output of the SwiftPM plugins does not reach the terminal directly, so pass `--color-diagnostics` to color it.
Results in the `json`, `github` and `diff` forms are never colored.
Messages about mistakes in options or the settings file are not colored either.
