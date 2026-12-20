# Empty cells

Blank cells still become column spans:

|a  |b     |c   |
|---|------|----|
|one space||x   |
|x  |full width||

A table with an error keeps its empty cells, with white space in them:

|a  | b |  c|
|:--|:-:|--:|
|   |   |   |
|x  |   |  y|
