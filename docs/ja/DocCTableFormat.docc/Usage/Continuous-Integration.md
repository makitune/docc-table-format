# CIとSwiftPMプラグイン

表の検査をCIやSwiftPMのプロジェクトに組み込む方法です。

## 概要

`lint`は、表にエラーがあるか、整形で変わる行があると、0以外の終了コードで終わります。
CIでは、`lint`を実行するだけで、そろっていない表に気づけます。
終了コードと、GitHub Actionsの注釈などの出力形式は、<doc:Output-And-Exit-Codes>にあります。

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
  対象から外す表には、<doc:Choosing-Tables>のコメントを付けます。
- パスに`$`、バッククォート、バックスラッシュのどれかがあると、検査せずに警告を出すことがあります
  Swiftパッケージではターゲットのフォルダー、Xcodeプロジェクトでは`.md`ファイルと`.docc`のパスが対象です。
  パッケージかプロジェクトのルート、またはビルド用フォルダーのパスにあると、そのターゲットは何も検査しません。
- Xcodeプロジェクトでは、このフェーズがビルドのたびに実行されるという警告も表示されます
