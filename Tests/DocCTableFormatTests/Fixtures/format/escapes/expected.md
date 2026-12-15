# Escapes

Escapes stay as written: `\^` is not a row span, and `\|` does not split a cell.

| Text   | Meaning                            |
| ------ | ---------------------------------- |
| \^     | not a row span                     |
| ^      | a row span over the cell above     |
| a \| b | one cell                           |
| `x\|y` | an escaped pipe in a code span     |
| \\     | a backslash                        |
| a\     | a backslash at the end of the cell |
