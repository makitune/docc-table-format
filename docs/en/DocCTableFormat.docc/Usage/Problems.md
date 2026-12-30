# Mistakes in Tables

The causes of the mistakes that `lint` reports, and how to fix them.

## Overview

There are 11 kinds of mistakes.
Only an empty cell (`emptyBodyCell`) is a warning, and the rest are errors.

| Group         | Kind                       | Cause                                                          | Fix                                       |
| ------------- | -------------------------- | -------------------------------------------------------------- | ----------------------------------------- |
| Header        | `headerDelimiterCellCount` | The header and the delimiter row differ in cell count          | Match the delimiter row to the header     |
| ^             | `emptyHeaderCell`          | A header cell is empty                                         | Write a heading                           |
| ^             | `rowSpanInHeader`          | The header has a `^`                                           | Write a heading                           |
| Body rows     | `bodyCellCount`            | A body row and the header differ in cell count                 | Add or remove cells                       |
| ^             | `pipeOnlyLine`             | A line has only a `\|`                                         | Delete the line                           |
| Empty cells   | `columnSpanInFirstColumn`  | The first cell of a body row is empty                          | Write `-` or the like                     |
| ^             | `emptyBodyCell`            | A body cell in the second or a later column is empty (warning) | Use `\|\|`, or write `-` or the like      |
| Row spans     | `rowSpanInFirstBodyRow`    | The first body row has a `^`                                   | Write a value                             |
| ^             | `rowSpanInsideColumnSpan`  | A `^` points to the middle of a column span                    | Write `^` in the first column of the span |
| ^             | `rowSpanWidth`             | A `^` and the cell above differ in column count                | Join as many columns as the cell above    |
| Cell contents | `tabInValue`               | A value such as a link destination has a tab                   | Replace it with `%09` or `&#9;`           |

"Kind" is the name that `--output-format json` puts in `problem`.

### Find the kind from the message

The `text` and `github` forms show a message in English instead of the name of the kind.
`N` and `M` stand for numbers.
`N cells` becomes `1 cell` if the number is 1.

| Words in the message                                     | Kind                       |
| -------------------------------------------------------- | -------------------------- |
| `The header row has N cells but the delimiter row has M` | `headerDelimiterCellCount` |
| `Header cell N is empty`                                 | `emptyHeaderCell`          |
| `which has nothing above it to span`                     | `rowSpanInHeader`          |
| `This row has N cells but the header has M`              | `bodyCellCount`            |
| `is not a row: it ends the table`                        | `pipeOnlyLine`             |
| `The first cell of this row is empty`                    | `columnSpanInFirstColumn`  |
| `Cell N is empty`                                        | `emptyBodyCell`            |
| `which would span into the header`                       | `rowSpanInFirstBodyRow`    |
| `in the middle of a column span`                         | `rowSpanInsideColumnSpan`  |
| `but the cell it extends`                                | `rowSpanWidth`             |
| `Cell N has a tab`                                       | `tabInValue`               |

The line number is that of the row with the mistake.
Cells are numbered 1, 2 and so on from the left, and `||` and `^` count as one each.

### The header and the delimiter row differ in cell count

If the header and the `---` row below it differ in cell count, DocC shows that part as text, not as a table.
In this example, the delimiter row is one cell short.

```markdown
| Name | Value |
| --- |
| a | 1 |
```

### A body row and the header differ in cell count

If a body row has too few cells, DocC adds empty ones, and if it has too many, DocC drops the extra ones.
Both are hard to notice on the page, so they are errors.
To write a `|` in the text of a cell, write `\|`, or it counts as the end of the cell.

### A line has only a `|`

A line with only a `|` is not an empty row: the table ends there.
In this example, the row with `b` is not part of the table.

```markdown
| Name | Value |
| --- | --- |
| a | 1 |
|
| b | 2 |
```

### A cell is empty

An empty body cell in the second or a later column is a warning, since it may be a mistyped `||`.
If the table has no error, `format` turns this cell into `||`, which joins it to the cell on its left.
To keep it blank, write `-` or `&nbsp;`.

The first cell of a body row has no cell to join, so it is an error if it is empty.
An empty header cell is an `emptyHeaderCell` error in any column.

### A `^` points to the middle of a column span

In this example, "big" extends over the first and second columns.
A `^` in the second column of the row below points to the middle of "big".

```markdown
| Item | Description | Notes |
| --- | --- | --- |
| big || small |
| one | ^ | medium |
```

The message names the line of the cell that spans the columns, and the cell, empty or `||`, that makes it span them.

To extend "big" over the row below too, write the last row as `| ^ || medium |`.
Otherwise, write `-` or the like in the cell or cells that the message names to end the span there, or write a value instead of `^`.
An empty cell counts as `||`, so this error can appear although you did not mean to join cells.

### A `^` and the cell above differ in column count

In this example, "big" extends over two columns, but the `^` below it covers only one.
The message names the line of the cell that the `^` extends, and the cell, empty or `||`, that makes the widths differ.

```markdown
| Item | Description | Notes |
| --- | --- | --- |
| big || small |
| ^ | two | medium |
```

Here too, join as many columns as the cell above, as in `| ^ || medium |`.

An empty body cell in the second or a later column counts as `||` here.
If the numbers differ although you did not mean to join cells, write `-` or the like in the cell that the message names.

### A value has a tab

Formatting turns the tabs in a table into spaces.
In the URL and title of a link or an image, and in an HTML attribute value, that would change the value, so a tab there is an error and the table stays as it is.
Write a tab as `%09` in a URL, and as `&#9;` in a title or an attribute value.

### Tables that `format` leaves as they are

`format` lines up the columns of most tables with an error too.
It leaves these tables as they are, without lining up their columns.

- A table whose header, delimiter row and body rows differ in cell count
- A table with a row whose first cell is `||`
- A table with a tab in a value

Whatever the error, `format` does not turn the empty cells of that table into `||`.

### Formatting would change how the document is parsed

Apart from the 11 kinds, this error may appear.

```text
Formatting the table that starts here would change how the document is parsed, so nothing was formatted.
```

It means that formatting would change the structure of the document, for example because the table would no longer be parsed as one.
Then the whole document is left unformatted, even if only one table is the cause.
The line number is that of the header row of the table that causes it.
These are the three common causes.

- In a block directive, tabs indent the table deeper than the text
- In a block directive, the header row of the table ends with `}`
- A link definition in the form `[name]: URL` is right above the table, and the header row looks like a delimiter row, as in `---`

Fix the cause, or write `<!-- docc-table-ignore -->` right above the table to leave it out.
