# docc-table-format

[日本語](#日本語) | [English](#english)

## 日本語

DocCのセル結合を保ったまま、Markdownの表を整形、検査するツールです。
開発中で、まだ公開した版はありません。

```markdown
| プラン | 容量 | 月額    | 年額     |
| ------ | ---- | ------- | -------- |
| 無料   | 1GB  | なし              ||
| ^      | 2GB  | 広告を表示        ||
| 標準   | 50GB | 1,200円 | 12,000円 |
```

`||`は左のセルと、`^`は上のセルとの結合です。

### 導入

Swift 6.2以降と、macOS 15以降が必要です。
このリポジトリのフォルダーでビルドし、できた`.build/release/docc-table-format`を、`PATH`の通ったフォルダーにコピーします。
SwiftPMのプロジェクトでは、プラグインとしても使えます。
Xcodeのビルドで検査して、`.md`の行に警告とエラーを表示するプラグインもあります。
VS Codeでは、タスクの設定で、検査と整形を実行できます。

```bash
swift build -c release
```

### 使い方

```bash
docc-table-format lint README.md docs
docc-table-format format --write docs
```

`lint`は、表の誤りと、整形で変わる行を表示します。
`check`は`lint`の別名です。
`format --write`は、表の列の幅をそろえて、ファイルを書き換えます。
本文の空のセルは、左のセルとの結合に変わります。

詳しい使い方は、[ドキュメント](https://<owner>.github.io/docc-table-format/ja/documentation/docctableformat/)にあります。
開発に参加する方は、[CONTRIBUTING.md](CONTRIBUTING.md)を読んでください。

### ライセンス

[MIT License](LICENSE)です。
Unicodeのデータと、ビルドしたバイナリに含まれる第三者のコードに必要な表示は、[THIRD-PARTY-NOTICES.txt](THIRD-PARTY-NOTICES.txt)にあります。

## English

A formatter and checker for Markdown tables that keeps DocC cell spans intact.
It is under development, and no version has been released yet.

```markdown
| Plan     | Storage | Monthly | Yearly |
| -------- | ------- | ------- | ------ |
| Free     | 1GB     | No charge       ||
| ^        | 2GB     | Shows ads       ||
| Standard | 50GB    | $12     | $120   |
```

`||` joins a cell to the one on its left, and `^` to the one above.

### Installation

You need Swift 6.2 or later and macOS 15 or later.
Build the tool in the folder of this repository, and copy the resulting `.build/release/docc-table-format` to a folder in your `PATH`.
In a SwiftPM project, you can also use it as a plugin.
Another plugin checks tables when Xcode builds, and shows warnings and errors on the lines of `.md` files.
In VS Code, you can check and format tables with tasks.

```bash
swift build -c release
```

### Usage

```bash
docc-table-format lint README.md docs
docc-table-format format --write docs
```

`lint` shows the mistakes in tables and the lines that formatting would change.
`check` is an alias of `lint`.
`format --write` lines up the columns of the tables and rewrites the files.
It turns an empty cell in the body into a span with the cell on its left.

For more, see the [documentation](https://<owner>.github.io/docc-table-format/en/documentation/docctableformat/).
To contribute, read [CONTRIBUTING.md](CONTRIBUTING.md).

### License

[MIT License](LICENSE).
[THIRD-PARTY-NOTICES.txt](THIRD-PARTY-NOTICES.txt) has the notices for the Unicode data, and those required for third-party code in a built binary.
