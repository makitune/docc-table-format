# Using the Library

How to check and format tables from Swift code.

## Overview

The `DocCTableFormat` library checks and formats strings in the same way as the command.
It does not read or write files, or read the settings file.

### Add the dependency

Add the package to `dependencies` in `Package.swift`.
The package is not released yet, so `<owner>` and `<version>` are not decided.

```swift
.package(url: "https://github.com/<owner>/docc-table-format.git", from: "<version>")
```

Add the library to `dependencies` of the target that uses it.

```swift
.product(name: "DocCTableFormat", package: "docc-table-format")
```

The library runs on macOS 15 or later, so set `platforms` of your package to `.macOS(.v15)` or later.

### Check tables

`DocCTableFormat.check(_:)` returns the mistakes it finds, in the order of their lines.
If there are none, it returns an empty array.

```swift
import DocCTableFormat

let source = """
    | Item | Value |
    | --- | --- |
    | ^ | 1 |
    """

for diagnostic in DocCTableFormat.check(source) {
    print("\(diagnostic.line): \(diagnostic.message)")
}
// 3: Cell 1 of the first body row is `^`, which would span into the header.
```

`severity` tells an error from a warning, and `problem` tells the kind of mistake.
<doc:Problems> lists the kinds.
`check(_:)` does not look at whether the columns line up.

### Format tables

`DocCTableFormat.format(_:options:)` returns the whole document with its tables formatted.

```swift
import DocCTableFormat

let source = """
    | Name | Count |
    | --- | --: |
    | Apple | 3 |
    """

do {
    print(try DocCTableFormat.format(source))
} catch {
    print("\(error.line): \(error.message)")
}
// | Name  | Count |
// | ----- | ----: |
// | Apple |     3 |
```

It throws a `FormatError` if formatting would change the structure of the document.
It does not throw just because a table has a mistake, so use `check(_:)` to find mistakes.

`FormatOptions` changes the style.
What you leave out is the same as the default of the command.

```swift
let options = DocCTableFormat.FormatOptions(
    alignsCellContents: false,
    style: .tight,
    maxLineWidth: 100
)
let formatted = try DocCTableFormat.format(source, options: options)
```

Each has the same effect as the matching option in <doc:Style-And-Settings>.
