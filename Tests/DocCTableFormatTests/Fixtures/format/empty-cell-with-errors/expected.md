# Empty cells in tables with errors

If a table has an error with its empty cells taken as `||`, none of them becomes a column span.
The columns are still lined up.

An empty cell in the first column:

| a   | b   | c   |
| --- | --- | --- |
|     | x   |     |
|     |     | y   |
|     | z   |     |
| z        ||     |
|          || x   |
| x   |          ||
|     |     |     |

The same with a full width space in the first column:

| a         | b   |
| --------- | --- |
| long text |     |
| 　        | 2   |

An empty cell in the header:

| a         |     | c   |
| --------- | --- | --- |
| long text |     | 3   |

A `^` of another width than the span above, if the empty cell were part of it:

| a         | b   |
| --------- | --- |
| long text |     |
| ^         | 2   |
| 3         | 　  |

A `^` below the middle of the span:

| a         | b   |
| --------- | --- |
| long text |     |
| 1         | ^   |

A line with only `|` right below the table:

| a         | b   |
| --------- | --- |
| long text |     |
|
| 1 | |

The other tables of the document are not affected:

| a   | b    |
| --- | ---- |
| long text ||
