# ライブラリの使い方

Swiftのコードから、表を検査、整形する方法です。

## 概要

`DocCTableFormat`ライブラリは、コマンドと同じ検査と整形を、文字列に対して行います。
ファイルの読み書きと、設定ファイルの読み込みは含みません。

### 依存に加える

`Package.swift`の`dependencies`にパッケージを加えます。
公開前のため、`<owner>`と`<version>`はまだ決まっていません。

```swift
.package(url: "https://github.com/<owner>/docc-table-format.git", from: "<version>")
```

使うターゲットの`dependencies`には、ライブラリを加えます。

```swift
.product(name: "DocCTableFormat", package: "docc-table-format")
```

ライブラリはmacOS 15以降で動くので、パッケージの`platforms`には`.macOS(.v15)`以降を指定します。

### 検査する

`DocCTableFormat.check(_:)`は、見つけた誤りを行の順に返します。
誤りがなければ、空の配列を返します。

```swift
import DocCTableFormat

let source = """
    | 項目 | 値 |
    | --- | --- |
    | ^ | 1 |
    """

for diagnostic in DocCTableFormat.check(source) {
    print("\(diagnostic.line): \(diagnostic.message)")
}
// 3: Cell 1 of the first body row is `^`, which would span into the header.
```

`severity`でエラーか警告かを、`problem`で誤りの種類を見分けます。
種類の一覧は、<doc:Problems>にあります。
`check(_:)`は、列の幅がそろっているかどうかは調べません。

### 整形する

`DocCTableFormat.format(_:options:)`は、表を整形した文書全体を返します。

```swift
import DocCTableFormat

let source = """
    | 名前 | 個数 |
    | --- | --: |
    | りんご | 3 |
    """

do {
    print(try DocCTableFormat.format(source))
} catch {
    print("\(error.line): \(error.message)")
}
// | 名前   | 個数 |
// | ------ | ---: |
// | りんご |    3 |
```

整形すると文書の構造が変わる場合は、`FormatError`を投げます。
表に誤りがあるだけでは投げないので、誤りは`check(_:)`で調べます。

スタイルは、`FormatOptions`で変えられます。
省略した項目は、コマンドの既定と同じになります。

```swift
let options = DocCTableFormat.FormatOptions(
    alignsCellContents: false,
    style: .tight,
    maxLineWidth: 100
)
let formatted = try DocCTableFormat.format(source, options: options)
```

それぞれの働きは、<doc:Style-And-Settings>にあるオプションと同じです。
