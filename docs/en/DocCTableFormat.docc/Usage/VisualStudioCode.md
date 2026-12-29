# Using VS Code

How to check and format tables with tasks in VS Code, and see warnings and errors on their lines.

## Overview

With one settings file in your project, you can run `lint` and `format` from VS Code.
You do not need an extension.
Nothing is checked or formatted automatically when you save, so you choose a task to run.

### Set up the tasks

First, follow <doc:GettingStarted> so that `docc-table-format` runs by its name alone.
If you use the tool as a SwiftPM plugin, change the settings as in "Run the SwiftPM plugins" below instead.

In the folder that you open in VS Code, make `.vscode/tasks.json` with this content.
If the file already exists, add the two items in `tasks` to it.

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
      "type": "process",
      "command": "docc-table-format",
      "args": ["format", "--write", "${fileDirname}/${fileBasenameNoExtension}.md"],
      "problemMatcher": []
    }
  ]
}
```

The check covers the `.md` files in the folder that you opened.
Files and folders whose names start with a dot, such as `.github`, are not included.
To leave out a folder such as `node_modules`, add `"--exclude", "**/node_modules"` to `args` of the check.
<doc:ChoosingTables> describes what you can write there.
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
3. Run the check again.
   Until you do, the warnings from before formatting remain.

Only the open `.md` file is rewritten.
By default, VS Code saves unsaved edits before it runs a task.

If the open file is not a `.md` file, the task formats the `.md` file with the same name in the same folder instead.
If there is none, the task fails and rewrites nothing.

> Important: `format` turns an empty cell in the body into a span with the cell on its left.
> To keep a cell blank, see "Empty cells" in <doc:CellSpans>.

### Run the SwiftPM plugins

If you added the package as a dependency as described in <doc:ContinuousIntegration>, you do not need an executable in your `PATH`.
Change `command` and `args` in the settings above as follows.

For the check:

```json
"command": "swift",
"args": ["package", "docc-table-check"],
```

For formatting:

```json
"command": "swift",
"args": [
  "package", "--allow-writing-to-package-directory", "docc-table-format",
  "${fileDirname}/${fileBasenameNoExtension}.md"
],
```

Open the root of the package in VS Code.
The plugins show paths relative to the root, so with another folder open, warnings and errors do not appear on their lines.
