# Choosing Files and Tables

How to choose the files and tables to check and format.

## Overview

Choose files with the paths of files or folders, or with patterns, and leave some out with `--exclude`.
To leave out a single table, write a comment in the document.

### Choose files with a folder

A folder stands for every `.md` file in it and in the folders below it.

```bash
docc-table-format check docs
```

`docs` chooses the same files as the pattern `'docs/**/*.md'`.
Files and folders whose names start with a dot, such as `.build`, are not included.
A folder without any `.md` file is an error.

### Choose files with a pattern

Quote the pattern.
Otherwise the shell expands it instead of the tool, and the result may differ.

```bash
docc-table-format check 'docs/**/*.md'
```

| Symbol | Matches                               |
| ------ | ------------------------------------- |
| `*`    | Zero or more characters in a name     |
| `?`    | One character in a name               |
| `**`   | Any number of folders, including none |

These three are the only symbols you can use.
None of them matches a name that starts with a dot, such as `.build`.
If no file matches, it is an error.

### Leave out files

Pass `--exclude` a file, a folder or a pattern, as a path relative to the current folder.
A folder leaves out everything below it too.
To leave out more than one, repeat `--exclude`.

```bash
docc-table-format check '**/*.md' --exclude docs/archive --exclude '**/node_modules'
```

A file or folder that you pass by name is also left out if it matches `--exclude`.
If every file is left out, the command ends without an error and without doing anything.

### Leave out a single table

A table right below this comment is neither checked nor formatted.

```markdown
<!-- docc-table-ignore -->
| a | b |
| - | - |
| 1 | |
```

There may be blank lines between the comment and the table.
The comment works only for the one table right below it.

In a block quote or a list, put the comment in the same quote or list item as the table.

```markdown
> <!-- docc-table-ignore -->
> | a | b |
> | - | - |
> | 1 | |

- Item

  <!-- docc-table-ignore -->
  | a | b |
  | - | - |
  | 1 | |
```

A comment on the line of a checkbox, as in `- [ ] <!-- docc-table-ignore -->`, does not work, because it becomes part of the item's text.
Put it on the next line.

### Tables in block quotes and lists

Tables in block quotes and lists are checked and formatted too.
The markers at the start of their lines, such as `>` and `- `, stay as they are.
However, tabs around the markers become spaces.

The pipes line up between lines whose markers and indentation are equally wide.
A table that starts on the line of a `- ` lines up as a whole, since its other lines are indented by the same width.

```markdown
- | Name  | Count |
  | ----- | ----- |
  | Apple | 3     |
```

In a table that starts on the line of a checkbox, only the first line does not line up.
If the other lines were indented past the `[ ] ` too, it would no longer be a table.

```markdown
- [ ] | Name  | Count |
  | ----- | ----- |
  | Apple | 3     |
```
