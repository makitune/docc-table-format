# Using VS Code

How to check and format tables with tasks in VS Code, and see warnings and errors on their lines.

## Overview

With one settings file in your project, you can run `lint` and `format` from VS Code.
You do not need an extension.
Nothing is checked or formatted automatically when you save, so you choose a task to run.

### Set up the tasks

First, follow <doc:Getting-Started> so that `docc-table-format` runs by its name alone.
If you use the tool as a SwiftPM plugin, change the settings as in "Run the SwiftPM plugins" below instead.

In the folder that you open in VS Code, make `.vscode/tasks.json` with this content.
If the file already exists, add the three items in `tasks` to it.

```json
{
  "version": "2.0.0",
  "tasks": [
    {
      "label": "docc-table-format lint",
      "type": "process",
      "command": "docc-table-format",
      "args": ["lint", "."],
      "problemMatcher": {
        "owner": "docc-table-format",
        "source": "docc-table-format",
        "fileLocation": ["relative", "${workspaceFolder}"],
        "pattern": {
          "regexp": "^(.+?):(\\d+): (error|warning): (.+)$",
          "file": 1,
          "line": 2,
          "severity": 3,
          "message": 4
        }
      }
    },
    {
      "label": "docc-table-format format",
      "dependsOn": ["docc-table-format write", "docc-table-format lint"],
      "dependsOrder": "sequence",
      "problemMatcher": []
    },
    {
      "label": "docc-table-format write",
      "hide": true,
      "type": "process",
      "command": "docc-table-format",
      "args": ["format", "--write", "${fileDirname}/${fileBasenameNoExtension}.md"],
      "problemMatcher": []
    }
  ]
}
```

`docc-table-format format` runs `docc-table-format write`, which rewrites the file, and then the check.
`docc-table-format write` is not for use on its own, so `hide` leaves it out of the list of tasks.

The check covers the `.md` files in the folder that you opened.
Files and folders whose names start with a dot, such as `.github`, are not included.
To leave out a folder such as `node_modules`, add `"--exclude", "**/node_modules"` to `args` of the check.
<doc:Choosing-Tables> describes what you can write there.
In `tasks.json`, do not put shell quotes (`'`) around a pattern.

### Check tables

1. Choose "Tasks: Run Task" in the Command Palette.
2. Choose `docc-table-format lint`.

Warnings and errors appear in the Problems panel and on their lines in the editor.
<doc:Problems> has their causes and fixes.

An error without a line number, such as one for a file that cannot be read, does not appear in the Problems panel.
Look for such errors in the output in the terminal.

### Format tables

1. Open the `.md` file to format.
2. Choose `docc-table-format format` in the same way as for the check.

The check runs after formatting, and the Problems panel changes to the new results.
Mistakes that formatting does not fix, and warnings about other files, remain.

Only the open `.md` file is rewritten.
By default, VS Code saves unsaved edits before it runs a task.

If the open file is not a `.md` file, the task formats the `.md` file with the same name in the same folder instead.
If there is none, the task fails and rewrites nothing.

If formatting fails, the check does not run, and the Problems panel stays as it was.
Look for the cause in the output in the terminal.
After you fix it, format or check again.

> Important: `format` turns an empty cell in the body into a span with the cell on its left.
> To keep a cell blank, see "Empty cells" in <doc:Cell-Spans>.

### Run the SwiftPM plugins

If you added the package as a dependency as described in <doc:Continuous-Integration>, you do not need an executable in your `PATH`.
Change `command` and `args` of two tasks in the settings above as follows.

For `docc-table-format lint`:

```json
"command": "swift",
"args": ["package", "docc-table-check"],
```

For `docc-table-format write`:

```json
"command": "swift",
"args": [
  "package", "--allow-writing-to-package-directory", "docc-table-format",
  "${fileDirname}/${fileBasenameNoExtension}.md"
],
```

Open the root of the package in VS Code.
The plugins show paths relative to the root, so with another folder open, warnings and errors do not appear on their lines.
