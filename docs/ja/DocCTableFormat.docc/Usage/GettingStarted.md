# はじめに

ツールを用意して、最初の表を検査、整形するまでの手順です。

## 概要

`docc-table-format`には、2つのコマンドがあります。
`check`は、表の誤りと、整形で変わる行を表示します。
ファイルは変えません。
`format`は、表の列の幅をそろえます。

### ツールを用意する

Swift 6.2以降と、macOS 15以降が必要です。
使い方に合わせて、次のどちらかを選びます。

- SwiftPMのプロジェクトで使うなら、依存に加えてプラグインとして動かします。
  手順は<doc:ContinuousIntegration>にあります。
- それ以外の場所で使うなら、このリポジトリを手元に置き、実行ファイルをビルドします。

実行ファイルをビルドするには、リポジトリのフォルダーで次のコマンドを実行します。

```bash
swift build -c release
```

できた`.build/release/docc-table-format`を、`PATH`の通ったフォルダーにコピーします。
記事のコマンドの例は、こうして`docc-table-format`だけで動く状態を前提にしています。
コピーせずに試すなら、リポジトリのフォルダーで`swift run docc-table-format check README.md`のように実行します。

Swiftの入っていないMacで使うなら、`Scripts/build-universal.sh`で、AppleシリコンとIntelの両方で動く実行ファイルを作れます。
ビルドする側のMacには、Xcodeが必要です。
できた`.build/universal/docc-table-format`には署名も公証もないので、ダウンロードして使うと、macOSが警告を出すことがあります。

### 表を検査する

例として、次の内容の`guide.md`を用意します。

```markdown
# 料金

| プラン | 月額 | 備考 |
| :-- | --: | --- |
| 無料 | 0円 | 個人向け |
| 標準 | 1,200円 | チーム向け |
```

`check`にファイルを渡します。

```bash
docc-table-format check guide.md
```

この表に誤りはありませんが、列の幅がそろっていないので、整形で変わる行が警告で表示されます。
パスの後の数字は、変わる範囲の最初の行番号です。

```text
guide.md:3: warning: Formatting would change lines 3 to 6. Run `docc-table-format format --write`.
```

表に誤りがあれば、この警告の前に、行番号と内容が表示されます。
それぞれの原因と直し方は、<doc:Problems>にあります。

### 表を整形する

`format`に`--write`を付けると、ファイルを書き換えます。

```bash
docc-table-format format --write guide.md
```

書き換えるのは表だけで、ほかの行は変わりません。
`--write`を付けなければ、ファイルは変えずに、結果を標準出力に書きます。

`format`は省けます。
`docc-table-format --write guide.md`は、上のコマンドと同じ動きです。
何も付けずに`docc-table-format`だけを実行すると、ヘルプは表示せず、標準入力を読みます。
ヘルプは`docc-table-format --help`で表示します。
`check`、`lint`、`format`、`help`という名前のファイルやフォルダーを最初に渡すときは、`./check`のように書きます。

`format`は表の誤りを報告せず、直せない誤りはそのまま残します。
誤りを確かめるには、`check`を使います。
`lint`は`check`の別名で、同じ動きをします。

> Important: `format`は、本文の空のセルを、左のセルとの結合に変えます。
> 空のまま残す方法は、<doc:CellSpans>の「空のセル」にあります。

### 複数のファイルを渡す

ファイルは、続けて並べるか、フォルダーやパターンで指定します。

```bash
docc-table-format check README.md docs
```

フォルダーとパターンの指定のしかたと、ファイルや表を対象から外す方法は、<doc:ChoosingTables>にあります。

ファイルを渡さなければ、`check`も`format`も標準入力を読みます。
ただし、`--write`を付けるときは、ファイルの指定が必要です。
ファイルの文字コードは、UTF-8だけに対応しています。
