# CI and SwiftPM Plugins

How to check tables in CI or in a SwiftPM project.

## Overview

`lint` ends with a nonzero exit code if a table has an error or if formatting would change a line.
In CI, running `lint` is enough to notice tables that do not line up.
For the exit codes and the output formats, such as GitHub Actions annotations, see <doc:Output-And-Exit-Codes>.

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
  To leave out a table, use the comment in <doc:Choosing-Tables>.
- A path with `$`, a backtick or a backslash may be left unchecked, with a warning instead
  This is about the folder of the target in a Swift package, and about `.md` files and `.docc` catalogs in an Xcode project.
  If the path of the root of the package or project, or of the build folder, has one, nothing in the target is checked.
- In an Xcode project, there is also a warning that this phase runs in every build
