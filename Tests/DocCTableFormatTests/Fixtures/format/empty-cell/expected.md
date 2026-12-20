# Empty cells

An empty body cell after the first one becomes a column span.
Half width spaces, tabs, full width spaces and a mix of them all count as empty.

| a   | b             | c   |
| --- | ------------- | --- |
| one space          || x   |
| three spaces       || x   |
| a tab              || x   |
| a full width space || x   |
| a mix              || x   |
| x   | last               ||
| x   | last               ||
| two cells               |||
| after a span            |||
| before a span           |||
| 1   | 2             | 3   |

Cells with text stay apart, full width spaces around the text included:

| a   | b      |
| --- | ------ |
| 1   | -      |
| 2   | &nbsp; |
| 3   | 　x　  |

A span made from an empty cell can be extended by a `^` of the same width:

| a   | b   | c   |
| --- | --- | --- |
| big      || 3   |
| ^        || 4   |
| big      || 5   |
| ^        || 6   |

The text follows the alignment of the first column of the span, and text that no longer fits widens the last one:

|   a |             b             | c   |
| --: | :-----------------------: | --- |
|                          right || x   |
|   1 |             center             ||
| a text wider than both columns || x   |
|   1 |             2             | 3   |

Without outer pipes:

| a   | b   | c   |
| --- | --- | --- |
| 1        || 3   |
| 1   | 2        ||
