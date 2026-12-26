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

### Empty cells

A cell with a space in it, `| |`, is an empty cell, not a span.
However, `docc-table-format format` turns an empty cell in the body into `||`, which joins it to the cell on its left.
To keep a cell blank, write `-` or `&nbsp;` in it.

The first cell of a row has no cell on its left, so it cannot be a column span.
If it is empty, `docc-table-format check` reports an error.
`format` turns no empty cell of a table with an error into a span.
