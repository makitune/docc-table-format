# CI and SwiftPM Plugins

How to check tables in CI or in a SwiftPM project, and how to read the output of `lint`.

## Overview

`lint` ends with a nonzero exit code if a table has an error or if formatting would change a line.
In CI, running `lint` is enough to notice tables that do not line up.

### Use the SwiftPM plugins

In a SwiftPM project, add this package to `dependencies` in `Package.swift`.
The package is not released yet, so `<owner>` and `<version>` are not decided.

```swift
.package(url: "https://github.com/<owner>/docc-table-format.git", from: "<version>")
```

You can then run the plugins that check and format.

```bash
swift package docc-table-check
swift package --allow-writing-to-package-directory docc-table-format
```

`docc-table-check` runs `lint`.
It does not rewrite files, so it needs no permission and suits CI.
`docc-table-format` runs `format --write`.
It rewrites files, so SwiftPM asks for permission unless you pass `--allow-writing-to-package-directory`.

Without files, the plugins cover every `.md` file in the package.
Files in folders whose names start with a dot, such as `.build`, are not included.
Other folders, such as `node_modules`, are included, so leave them out with `--exclude` if you do not need them.
A package without a `.md` file fails with `No file matches this pattern.`

Pass files and options in the same way as to the command.

```bash
swift package docc-table-check README.md
swift package docc-table-check --exclude docs/archive
```

The plugins run in the root of the package, whichever folder of the package you run them in.
Write files, folders, patterns and `--exclude` as paths relative to the root.
They also read the settings file, `.docc-table-format.json`, from the root, unless you pass `--config`.

With `--target`, only the `.md` files in the folder of that target are covered, including those in `.docc` catalogs.
`exclude` of `Package.swift` is not used, so excluded files and files of other targets are covered if they are in the folder.
`--target` is an argument of the plugins only, and can be repeated.

```bash
swift package docc-table-check --target MyLibrary
```

A target without a `.md` file is skipped if another target you name has one.
If none of them has one, the plugin fails with `This folder has no .md file.`
Files that you also pass are covered too.

When a Swift package is open in Xcode, secondary-click the package in the Project navigator to run either plugin from the menu.
The targets that you choose there are covered.
You can choose only executable targets and targets that are in the `products` of `Package.swift`.
For other targets, use `swift package` with `--target`.
The results are in the log in the Report navigator.
To see them on the lines of the `.md` files, use the plugin under "Check tables when Xcode builds" below.
An Xcode project cannot run them from the menu.

The plugins differ from the command in two ways.

- If they fail, the exit code is nonzero, but not necessarily the same as that of the command
- Where a message of `lint` says `docc-table-format format --write`, run `swift package --allow-writing-to-package-directory docc-table-format` instead

### Check tables when Xcode builds

With `DocCTableCheckBuildPlugin`, every build runs `lint`, and Xcode shows the warnings and errors on the lines of the `.md` files.

In a Swift package, add it to `plugins` of each target to check.

Set `platforms` of the package to `.macOS(.v15)` or later.
With an older version, or without one, a build for macOS fails.

```swift
.target(
    name: "MyLibrary",
    plugins: [.plugin(name: "DocCTableCheckBuildPlugin", package: "docc-table-format")]
)
```

In an Xcode project, add this package to the project, and then add `DocCTableCheckBuildPlugin` to "Run Build Tool Plug-ins" in "Build Phases" of the target.
In the first build, Xcode may ask whether to trust the plugin.

This is what is checked and what happens.

- The `.md` files of the targets that have the plugin are checked, including those in DocC catalogs (`.docc`)
  Files and folders whose names start with a dot are not included.
  A file outside the targets, such as `README.md` in the root of the package, is not checked.
  In a Swift package, the whole folder of the target is checked, including the files in `exclude` of `Package.swift`.
- On a library target, the check also runs in builds of the packages and Xcode projects that use the library
- An error fails the build
  Warnings and formatting diffs are only shown, and the build succeeds.
- The settings file is `.docc-table-format.json` in the root of the package or project
- Options such as `--exclude` cannot be passed
  To leave out a table, use the comment in <doc:ChoosingTables>.
- A path with `$`, a backtick or a backslash may be left unchecked, with a warning instead
  This is about the folder of the target in a Swift package, and about `.md` files and `.docc` catalogs in an Xcode project.
  If the path of the root of the package or project, or of the build folder, has one, nothing in the target is checked.
- In an Xcode project, there is also a warning that this phase runs in every build

### Exit codes

| Exit code | `lint`                                   | `format`                              |
| --------- | ---------------------------------------- | ------------------------------------- |
| 0         | There is no error and no formatting diff | Everything was processed              |
| 1         | There is an error or a formatting diff   | Formatting would change the structure |
| 2         | Reading or writing failed, or a folder or pattern without files was given       ||
| 64        | An option or the settings file is wrong                                         ||

If both 1 and 2 apply, the exit code is 2.

A warning about a mistake in a table is not itself a failure.
However, in a table without errors, `format` turns an empty cell into `||`, which makes a diff, so the exit code is 1.

If a file fails, the remaining files are still processed.
A file that `format --write` fails on stays as it was.

### Choose the output form

`--output-format` chooses the form of the results of `lint`.

| Value            | Output                                                                    |
| ---------------- | ------------------------------------------------------------------------- |
| `text` (default) | One line for each mistake and for each place that formatting would change |
| `github`         | GitHub Actions annotations that mark the lines                            |
| `json`           | A single array, for other tools to process                                |
| `diff`           | Only what formatting would change, as a unified diff                      |

The exit code is the same in every form.
Errors about files that cannot be read and folders and patterns without files go to the standard error in every form.

As an example, check this `broken.md`.

```markdown
| Item | Value |
| --- | --- |
| ^ | 1 |
| Color | Red |
```

### Read the text output

Run this at the root of the repository.

```bash
docc-table-format lint broken.md
```

```text
broken.md:3: error: Cell 1 of the first body row is `^`, which would span into the header.
broken.md:1: warning: Formatting would change lines 1 to 4. Run `docc-table-format format --write`.
```

Each line is one finding: `path:line: error` or `warning`, then the message.
Each run of lines that formatting would change gets one warning.
With such a warning, the exit code is 1.

### Make GitHub Actions annotations

Run this in the root of the repository.

```bash
docc-table-format lint --output-format github broken.md
```

```text
::error file=broken.md,line=3::Cell 1 of the first body row is `^`, which would span into the header.
::error file=broken.md,line=1,endLine=4::Formatting would change these lines. Run `docc-table-format format --write`.
```

GitHub Actions reads this output and annotates the lines.
Errors and formatting diffs become `::error`, and warnings become `::warning`.
`file` is the path exactly as you passed it.
Run the command in the root of the repository, so that the annotations find the files.

### Get the results as JSON

The result of `--output-format json` is an array with an item for each file.
For the same `broken.md`, it looks like this.

```json
[
  {
    "changes" : [
      {
        "count" : 4,
        "line" : 1,
        "new" : [
          "| Item  | Value |",
          "| ----- | ----- |",
          "| ^     | 1     |",
          "| Color | Red   |"
        ],
        "old" : [
          "| Item | Value |",
          "| --- | --- |",
          "| ^ | 1 |",
          "| Color | Red |"
        ]
      }
    ],
    "diagnostics" : [
      {
        "column" : 1,
        "line" : 3,
        "message" : "Cell 1 of the first body row is `^`, which would span into the header.",
        "problem" : "rowSpanInFirstBodyRow",
        "severity" : "error"
      }
    ],
    "path" : "broken.md"
  }
]
```

A file with nothing to report is not in the array.
If no file has anything to report, the array is empty.

| Place         | Key           | Content                                                                             |
| ------------- | ------------- | ----------------------------------------------------------------------------------- |
| File          | `path`        | The path as you passed it                                                           |
| ^             | `diagnostics` | An array of errors and warnings                                                     |
| ^             | `changes`     | An array of the lines that formatting would change (one item for each run of lines) |
| ^             | `formatError` | `line` and `message`, only for a document that cannot be formatted                  |
| `diagnostics` | `line`        | The line number                                                                     |
| ^             | `column`      | The number of the cell from the left (only for a mistake in a cell)                 |
| ^             | `severity`    | `error` or `warning`                                                                |
| ^             | `problem`     | The name of the kind of mistake                                                     |
| ^             | `message`     | The message in English                                                              |
| `changes`     | `line`        | The number of the first line that changes                                           |
| ^             | `count`       | The number of lines that change                                                     |
| ^             | `old`         | An array of the current lines                                                       |
| ^             | `new`         | An array of the lines after formatting                                              |

Lines and cells are numbered from 1.
<doc:Problems> lists the names that appear in `problem`.
If there is a `formatError`, `changes` is an empty array.

### Show only what formatting would change

`--output-format diff` shows only what formatting would change, as a unified diff, instead of the problems.
It does not rewrite the files.

```bash
docc-table-format lint --output-format diff broken.md
```

```text
--- broken.md
+++ broken.md (formatted)
@@ -1,4 +1,4 @@
-| Item | Value |
-| --- | --- |
-| ^ | 1 |
-| Color | Red |
+| Item  | Value |
+| ----- | ----- |
+| ^     | 1     |
+| Color | Red   |
```

The diff has no unchanged lines around the changes.
The diff is meant to be read and does not show line endings such as `\r\n`, so tools like `patch` may fail to apply it.
To change the files, use `format --write`.
Problems in tables are not shown, but the exit code is the same as in the other forms.
So a file with an error and no line to change ends with 1 and prints nothing.
A document with a table whose structure formatting would change has no diff, so its error goes to the standard error.

### Color the output

The results in the `text` form and the errors on the standard error are colored when they are printed to a terminal.
The same applies to the errors of `format`.
The standard output and the standard error are checked separately, so output to a file or pipe has no color control characters.

`--color-diagnostics` colors them wherever they go, and `--no-color-diagnostics` turns the colors off.
The output of the SwiftPM plugins does not reach the terminal directly, so pass `--color-diagnostics` to color it.
Results in the `json`, `github` and `diff` forms are never colored.
Messages about mistakes in options or the settings file are not colored either.
