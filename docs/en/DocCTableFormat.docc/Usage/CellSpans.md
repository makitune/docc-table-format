# Cell Spans

How to join cells across columns and rows in a DocC table.

## Overview

A DocC table can join neighboring cells into one.
Use `||` to join columns and `^` to join rows.

### Join columns

Write two pipes with nothing between them, `||`, to extend the cell on the left over the next column.

```markdown
| Item | Description | Notes |
| ---- | ----------- | ----- |
| big               || small |
| one  | two         | three |
```

The table looks like this.
"big" extends over the "Item" and "Description" columns.

| Item | Description | Notes |
| ---- | ----------- | ----- |
| big               || small |
| one  | two         | three |

### Join rows

A cell that holds exactly `^` joins the cell above it.

```markdown
| Kind      | Name   |
| --------- | ------ |
| Fruit     | Apple  |
| ^         | Orange |
| Vegetable | Carrot |
```

The table looks like this.
"Fruit" extends over two rows.

| Kind      | Name   |
| --------- | ------ |
| Fruit     | Apple  |
| ^         | Orange |
| Vegetable | Carrot |

The first row of the body cannot use `^`, because the cell above it is in the header.
`docc-table-format check` reports it as an error.

### Join columns and rows together

Below a cell that spans columns, write `^` followed by `||` to extend it over both columns and rows.
The lower row must join as many columns as the cell above.
If the numbers differ, `check` reports an error.

```markdown
| Item | Description | Notes  |
| ---- | ----------- | ------ |
| big               || small  |
| ^                 || medium |
```

| Item | Description | Notes  |
| ---- | ----------- | ------ |
| big               || small  |
| ^                 || medium |

### Example: the revision history of a document

A revision history, common in business documents, is easier to read by version if you join its rows.
Write one change per row, and from the second row of a version on, write `^` for the version and the date.

```markdown
| Version | Date       | Change                     | Author |
| ------- | ---------- | -------------------------- | ------ |
| 1.2     | 2026-11-20 | Add the steps for returns  | Sato   |
| ^       | ^          | Change the contact address | Suzuki |
| ^       | ^          | Explain the terms          | Sato   |
| 1.1     | 2026-08-03 | Update the shipping rates  | Tanaka |
| 1.0     | 2026-06-15 | First version              | Tanaka |
```

The table looks like this.

| Version | Date       | Change                     | Author |
| ------- | ---------- | -------------------------- | ------ |
| 1.2     | 2026-11-20 | Add the steps for returns  | Sato   |
| ^       | ^          | Change the contact address | Suzuki |
| ^       | ^          | Explain the terms          | Sato   |
| 1.1     | 2026-08-03 | Update the shipping rates  | Tanaka |
| 1.0     | 2026-06-15 | First version              | Tanaka |

Add a new version right below the header.
Always write the version and the date in the first row of that version.

### Empty cells

A cell with a space in it, `| |`, is an empty cell, not a span.
However, `docc-table-format format` turns an empty cell in the body into `||`, which joins it to the cell on its left.
To keep a cell blank, write `-` or `&nbsp;` in it.

The first cell of a row has no cell on its left, so it cannot be a column span.
Even if you write `||` there, it does not become a span, and the cell disappears from the page.
If the first cell is empty or `||`, `docc-table-format check` reports an error.
`format` turns no empty cell of a table with an error into a span.

<doc:Problems> lists the kinds of mistakes and how to fix them.
