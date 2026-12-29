# CIとSwiftPMプラグイン

表の検査をCIやSwiftPMのプロジェクトに組み込む方法と、`lint`の出力の読み方です。

## 概要

`lint`は、表にエラーがあるか、整形で変わる行があると、0以外の終了コードで終わります。
CIでは、`lint`を実行するだけで、そろっていない表に気づけます。

### SwiftPMプラグインを使う

SwiftPMのプロジェクトでは、`Package.swift`の`dependencies`に、このパッケージを加えます。
公開前のため、`<owner>`と`<version>`はまだ決まっていません。

```swift
.package(url: "https://github.com/<owner>/docc-table-format.git", from: "<version>")
```

これで、検査と整形のプラグインを実行できます。

```bash
swift package docc-table-check
swift package --allow-writing-to-package-directory docc-table-format
```

`docc-table-check`は、`lint`を実行します。
ファイルを書き換えないので許可が要らず、CIに向いています。
`docc-table-format`は、`format --write`を実行します。
ファイルを書き換えるので、`--allow-writing-to-package-directory`を付けないと、SwiftPMが許可を求めます。

ファイルを指定しなければ、パッケージの中の`.md`ファイルがすべて対象です。
ただし、`.build`のようにドットで始まるフォルダーの中は含みません。
`node_modules`のようなほかのフォルダーは含むので、要らなければ`--exclude`で外します。
`.md`ファイルが1つもないパッケージでは、`No file matches this pattern.`と表示して失敗します。

ファイルやオプションは、コマンドと同じように渡せます。

```bash
swift package docc-table-check README.md
swift package docc-table-check --exclude docs/archive
```

パッケージの中のどのフォルダーで実行しても、プラグインはパッケージのルートで動きます。
ファイル、フォルダー、パターン、`--exclude`は、ルートからの相対パスで書きます。
設定ファイルも、`--config`を付けなければ、ルートの`.docc-table-format.json`を読みます。

`--target`でターゲットを指定すると、そのターゲットのフォルダーの`.md`ファイル (`.docc`の中を含む) だけが対象になります。
`Package.swift`の`exclude`は見ないので、フォルダーの中にあれば、除いたファイルやほかのターゲットのファイルも含みます。
`--target`はプラグインだけの引数で、繰り返して指定できます。

```bash
swift package docc-table-check --target MyLibrary
```

`.md`ファイルのないターゲットは、ほかに`.md`ファイルのあるターゲットを指定していれば飛ばします。
指定したどのターゲットにもなければ、`This folder has no .md file.`と表示して失敗します。
ファイルも一緒に指定すると、そのファイルも対象になります。

SwiftパッケージをXcodeで開いているときは、プロジェクトナビゲータでパッケージを右クリックすると、2つのプラグインをメニューから実行できます。
実行するときに選んだターゲットが、対象になります。
選べるのは、実行ファイルのターゲットと、`Package.swift`の`products`に含まれるターゲットだけです。
ほかのターゲットには、`swift package`で`--target`を付けます。
結果は、レポートナビゲータのログに出ます。
`.md`ファイルの行に表示するには、下の「Xcodeのビルドで検査する」のプラグインを使います。
Xcodeプロジェクトでは、メニューから実行できません。

プラグインで使うときは、次の2点がコマンドと違います。

- 失敗すると0以外の終了コードになりますが、コマンドの終了コードと同じとは限りません
- `lint`の文言にある`docc-table-format format --write`は、`swift package --allow-writing-to-package-directory docc-table-format`に読み替えます

### Xcodeのビルドで検査する

`DocCTableCheckBuildPlugin`を使うと、ビルドのたびに`lint`が実行され、Xcodeが`.md`ファイルの該当する行に警告とエラーを表示します。

Swiftパッケージでは、検査したいターゲットの`plugins`に加えます。

パッケージの`platforms`は、`.macOS(.v15)`以上にします。
それより古いか、指定がないと、macOS向けのビルドが失敗します。

```swift
.target(
    name: "MyLibrary",
    plugins: [.plugin(name: "DocCTableCheckBuildPlugin", package: "docc-table-format")]
)
```

Xcodeプロジェクトでは、このパッケージをプロジェクトに追加し、ターゲットの「Build Phases」の「Run Build Tool Plug-ins」に`DocCTableCheckBuildPlugin`を加えます。
初めてのビルドでは、Xcodeがプラグインを信頼するか確認することがあります。

検査の範囲と結果は、次のとおりです。

- 対象は、プラグインを加えたターゲットの`.md`ファイルで、DocCのカタログ (`.docc`) の中も含みます
  ドットで始まるファイルとフォルダーは含みません。
  パッケージのルートの`README.md`のように、ターゲットの外にあるファイルは検査しません。
  Swiftパッケージでは、ターゲットのフォルダーの中をすべて調べるので、`Package.swift`の`exclude`に書いたファイルも検査します。
- ライブラリのターゲットに加えると、そのライブラリを使う側 (パッケージとXcodeプロジェクト) のビルドでも検査が実行されます
- エラーがあると、ビルドが失敗します
  警告と整形の差分は、表示するだけで、ビルドは成功します。
- 設定ファイルは、パッケージかプロジェクトのルートの`.docc-table-format.json`を読みます
- `--exclude`などのオプションは渡せません
  対象から外す表には、<doc:ChoosingTables>のコメントを付けます。
- パスに`$`、バッククォート、バックスラッシュのどれかがあると、検査せずに警告を出すことがあります
  Swiftパッケージではターゲットのフォルダー、Xcodeプロジェクトでは`.md`ファイルと`.docc`のパスが対象です。
  パッケージかプロジェクトのルート、またはビルド用フォルダーのパスにあると、そのターゲットは何も検査しません。
- Xcodeプロジェクトでは、このフェーズがビルドのたびに実行されるという警告も表示されます

### 終了コード

| 終了コード | `lint`                   | `format`                       |
| ---------- | ------------------------ | ------------------------------ |
| 0          | エラーも整形の差分もない | すべて処理できた               |
| 1          | エラーか整形の差分がある | 構造が変わるので整形を中止した |
| 2          | 読み書きの失敗か、対象のないフォルダーやパターンの指定   ||
| 64         | オプションか設定ファイルに誤りがある                     ||

1と2の両方に当てはまるときは、2になります。

表の誤りの警告そのものは、失敗になりません。
ただし、エラーのない表では、`format`が空のセルを`||`に変えるので差分になり、終了コードは1になります。

失敗したファイルがあっても、残りのファイルは処理します。
`format --write`で失敗したファイルは、元のまま残ります。

### 出力形式を選ぶ

`lint`の結果の形は、`--output-format`で選びます。

| 値            | 出力                                               |
| ------------- | -------------------------------------------------- |
| `text` (既定) | 誤りと整形で変わる箇所を、1行に1件ずつ表示する     |
| `github`      | GitHub Actionsの注釈として、該当する行に印を付ける |
| `json`        | ほかのツールで処理するための、1つの配列にまとめる  |
| `diff`        | 整形で変わる内容だけをunified diffの形式で表示する |

どの形式でも、終了コードは同じです。
読めないファイルと、対象のファイルがないフォルダーやパターンのエラーは、どの形式でも標準エラーに出ます。

例として、次の`broken.md`を検査します。

```markdown
| 項目 | 値 |
| --- | --- |
| ^ | 1 |
| 色 | 赤 |
```

### テキストで読む

リポジトリのルートで、次のように実行します。

```bash
docc-table-format lint broken.md
```

```text
broken.md:3: error: Cell 1 of the first body row is `^`, which would span into the header.
broken.md:1: warning: Formatting would change lines 1 to 4. Run `docc-table-format format --write`.
```

1行が1件で、`パス:行番号: error`か`warning`、文言の順に並びます。
整形で変わる箇所は、連続する行ごとに1件の警告になります。
この警告があると、終了コードは1になります。

### GitHub Actionsの注釈にする

リポジトリのルートで、次のように実行します。

```bash
docc-table-format lint --output-format github broken.md
```

```text
::error file=broken.md,line=3::Cell 1 of the first body row is `^`, which would span into the header.
::error file=broken.md,line=1,endLine=4::Formatting would change these lines. Run `docc-table-format format --write`.
```

GitHub Actionsは、この出力を読んで、該当する行に注釈を付けます。
エラーと整形の差分は`::error`、警告は`::warning`になります。
`file`には、渡したパスがそのまま入ります。
注釈がファイルに結び付くように、リポジトリのルートで実行してください。

### JSONで受け取る

`--output-format json`の結果は、ファイルごとの項目を並べた配列です。
同じ`broken.md`では、次のようになります。

```json
[
  {
    "changes" : [
      {
        "count" : 4,
        "line" : 1,
        "new" : [
          "| 項目 | 値  |",
          "| ---- | --- |",
          "| ^    | 1   |",
          "| 色   | 赤  |"
        ],
        "old" : [
          "| 項目 | 値 |",
          "| --- | --- |",
          "| ^ | 1 |",
          "| 色 | 赤 |"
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

報告することがないファイルは、配列に入りません。
どのファイルにもなければ、空の配列になります。

| 場所          | キー          | 内容                                          |
| ------------- | ------------- | --------------------------------------------- |
| ファイル      | `path`        | 渡したパス                                    |
| ^             | `diagnostics` | エラーと警告の配列                            |
| ^             | `changes`     | 整形で変わる行の配列 (連続する行ごとに1項目)  |
| ^             | `formatError` | 整形できない文書だけに付く、`line`と`message` |
| `diagnostics` | `line`        | 行番号                                        |
| ^             | `column`      | 左から数えたセルの番号 (セルの誤りだけ)       |
| ^             | `severity`    | `error`か`warning`                            |
| ^             | `problem`     | 誤りの種類の名前                              |
| ^             | `message`     | 英語の文言                                    |
| `changes`     | `line`        | 変わる範囲の最初の行番号                      |
| ^             | `count`       | 変わる行数                                    |
| ^             | `old`         | 今の行の配列                                  |
| ^             | `new`         | 整形した後の行の配列                          |

行番号とセルの番号は、1から数えます。
`problem`に入る名前は、<doc:Problems>にあります。
`formatError`があるときは、`changes`は空の配列です。

### 整形の差分だけを見る

`--output-format diff`では、誤りの代わりに、整形で変わる内容だけをunified diffの形式で表示します。
ファイルは書き換えません。

```bash
docc-table-format lint --output-format diff broken.md
```

```text
--- broken.md
+++ broken.md (formatted)
@@ -1,4 +1,4 @@
-| 項目 | 値 |
-| --- | --- |
-| ^ | 1 |
-| 色 | 赤 |
+| 項目 | 値  |
+| ---- | --- |
+| ^    | 1   |
+| 色   | 赤  |
```

差分には、変わらない前後の行を含めません。
差分は読むためのもので、改行コードの違い (`\r\n`など) は表しません。
そのため、`patch`などで当てられないことがあります。
ファイルを直すには、`format --write`を使います。
表の誤りは表示しませんが、終了コードはほかの形式と同じです。
そのため、エラーがあって整形で変わる行がないと、何も表示せずに1で終わります。
整形すると構造が変わる表がある文書は、差分を作れないので、そのエラーを標準エラーに出します。

### 色を付ける

`text`の形式の結果と、標準エラーに出るエラーは、出力先が端末のときに色が付きます。
`format`のエラーも同じです。
端末かどうかは、標準出力と標準エラーで別々に判定するので、ファイルやパイプへの出力には、色の制御文字が入りません。

`--color-diagnostics`を付けると出力先にかかわらず色を付け、`--no-color-diagnostics`を付けると色を付けません。
SwiftPMプラグインの出力は端末に直接届かないので、色を付けるには`--color-diagnostics`を渡します。
`json`、`github`、`diff`の形式の結果には、どちらの場合も色を付けません。
オプションか設定ファイルの誤りを知らせる表示にも、色は付きません。
