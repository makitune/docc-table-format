# Tables in block quotes

Only the table lines change; the markers and the other lines stay as they are.

> A quoted table with spans and full width text:
>
> | 項目 | 説明 |         備考 |
> | ---- | :--: | -----------: |
> | big        ||        small |
> | ^          || 日本語のメモ |

Without a space after the marker, and with a tab:

>| a   | b   |
>| --- | --- |
>| 1   | 2   |

>   | a    | b   |
>   | ---- | --- |
>   | 全角 | x   |

Nested quotes, and a table in a note:

> > | outer | inner |
> > | ----- | ----- |
> > | 1     | 2     |
>
> Note: text above the table.
> | a   | b         |
> | --- | --------- |
> | wide span text ||
