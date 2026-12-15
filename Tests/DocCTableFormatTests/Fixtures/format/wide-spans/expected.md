# Several spans wider than their columns

The span that ends further left widens its last column first.
The second span then needs less room, because it covers that widened column too.

| a   | b             | c      |
| --- | ------------- | ------ |
| first span is long || x      |
| y   | second span is longer ||

A span inside another span's columns, and one that starts inside it:

| a   | b   | c                   | d     |
| --- | --- | ------------------- | ----- |
| spans the first three columns ||| d     |
| p   | spans two                || q     |
| r   | s   | spans the last two columns ||

Spans in the header and the body that end in the same column:

| 全角の見出しが結合の幅を超える || c   |
| --- | ------------------------- | --- |
| 1   | 2                         | 3   |
| a longer span in the body      || 3   |
