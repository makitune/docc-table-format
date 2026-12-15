# Tables right after a paragraph

Paragraph text right above the table
continues on this line.
| a   | 日本 |
| --- | ---- |
| 1   | 2    |

Text after the table.

@Row {
  @Column {
    Text inside a directive.
    | a         | b   |
    | --------- | --- |
    | long cell | x   |
  }
}
