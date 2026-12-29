# Style and Settings File

How to change the result of formatting with options or a settings file.

## Overview

By default, the text of a cell has at least one space on each side and is placed by the alignment of its column.
Use the same options for `check` and `format`.
If they differ, `check` may report lines to change even in a table that was just formatted.

### Options

| Option                     | Effect                                                           |
| -------------------------- | ---------------------------------------------------------------- |
| `--style <style>`          | Choose `spaced` (default, `\| a \|`) or `tight` (`\|a\|`)        |
| `--max-line-width <n>`     | Use `tight` only for tables with a line wider than `n` columns   |
| `--no-align-cell-contents` | Start the text at the left, whatever the alignment of the column |
| `--config <path>`          | Read `path` instead of the settings file in the current folder   |

`tight` still lines up the columns, and removes only the spaces inside the pipes.
This table was formatted with `--style tight`.

```markdown
|Plan    |Price|Notes          |
|:-------|----:|---------------|
|Free    |   $0|For individuals|
|Standard|  $12|For teams      |
```

The width of a line counts a full-width character as two columns and includes the indentation.
A table that is still over the limit after `--max-line-width` makes it `tight` stays `tight`.

With `--no-align-cell-contents`, the text starts at the left even in the right-aligned "Price" column.
Only the look of the Markdown changes, not the alignment on the page.

```markdown
| Plan     | Price | Notes           |
| :------- | ----: | --------------- |
| Free     | $0    | For individuals |
| Standard | $12   | For teams       |
```

### Settings file

If you always use the same options, put a `.docc-table-format.json` in the current folder.
Both `check` and `format` read this file if it exists.
They do not read a settings file in a parent folder.

```json
{
  "style": "tight",
  "maxLineWidth": 100,
  "alignCellContents": false
}
```

All keys are optional.

| Key                 | Value                                           | Matching option                                   |
| ------------------- | ----------------------------------------------- | ------------------------------------------------- |
| `style`             | `"spaced"` (default) or `"tight"`               | `--style`                                         |
| `maxLineWidth`      | A whole number, 1 or more (no limit by default) | `--max-line-width`                                |
| `alignCellContents` | `true` (default) or `false`                     | `false` is the same as `--no-align-cell-contents` |

In these cases, the command does nothing and ends with the exit code 64.

- The settings file cannot be read, including when the file passed to `--config` does not exist
- It is not valid JSON
- A value is wrong
- It has a key that is not in the table (an error, so that a typo does not go unnoticed)

### Precedence

If the same setting is given more than once, an option wins over the settings file, and the settings file wins over the default.
To undo a value of the settings file for one run, pass `--style spaced` or `--align-cell-contents`.
An option can replace `maxLineWidth` with another width, but cannot remove the limit.
