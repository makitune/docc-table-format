# Backslashes at the end of a cell

A space keeps a backslash from escaping the pipe after it.

|a\         |b     |
|-----------|------|
|longer text|c\    |
|\\         |d \| e|
|x          |\^    |

In a right column, a centered column and a column span:

|right|        center        |span|
|----:|:--------------------:|----|
|  a\ |         b\           |c   |
|a long span that ends in \ ||c   |
