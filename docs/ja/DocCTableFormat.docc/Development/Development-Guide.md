# 開発の手引き

このリポジトリをビルド、テストし、変更するための手順です。

## 概要

開発には、Swift 6.2以降と、macOS 15以降が必要です。
ユニバーサルバイナリを作るには、Xcodeが必要です。
コマンドは、リポジトリのルートで実行します。

ドキュメントサイトの作り方は<doc:Building-The-Site>に、リリースの手順は<doc:Releasing>にあります。
動きの規則と理由は<doc:Specification>に、ツールを作った経緯は<doc:Design-Background>にあります。

### 変更を確かめる

変更を終えたら、次のスクリプトを実行します。

```bash
Scripts/check.sh
```

ビルド、テスト、lintを順に実行し、最初に失敗したところで止まります。
`Package.swift`か`Plugins/`か`Scripts/test-plugins.sh`が`main`と違うときは、プラグインのテストも実行します。
最後に整形した表を表示するので、パイプの位置がそろっていることを目で確かめます。

1つずつ実行するときは、次のコマンドを使います。

```bash
swift build
swift test
swift format lint -r -s Package.swift Plugins Sources Tests
```

テストを絞るには、`swift test --filter <名前>`を使います。
コードの書式は、リポジトリのルートの`.swift-format`に従います。

### GitHub Actionsでのテスト

`.github/workflows/test.yml`は、`main`へのpushとPull Requestのときに、`swift build`、`swift test`、lint、`Scripts/test-plugins.sh`を順に実行します。
`Scripts/check.sh`と違い、プラグインのテストは何を変えても実行します。
lintには`-s`を付けるので、書式の指摘が1件でもあれば失敗します。
ランナーはCPUが3個で、ファイルを1つずつ処理するので、複数のファイルを同時に処理する動きは確かめられません。
その動きは、4コア以上の手元で`Scripts/check.sh`を実行して確かめます。

### プラグインをテストする

SwiftPMプラグインは、`swift test`では確かめられません。
次のスクリプトは、このパッケージに依存する一時的なパッケージと、このパッケージの一時的なコピーを作り、それぞれの中でプラグインを動かします。
そのコピーに依存するXcodeプロジェクトも作り、`xcodebuild`でビルドします。
3分ほどかかります。

```bash
Scripts/test-plugins.sh
```

### goldenテスト

表のテストケースは、`Tests/DocCTableFormatTests/Fixtures/<グループ>/<ケース>/`に、`input.md`と`expected.md`の組で置きます。
テストは、`Golden.cases("<グループ>")`でグループのケースをすべて読み、`Golden.check`で比べます。
一致しなければ、違う行だけを表示します。
ケースを足しても、`Package.swift`を変える必要はありません。

期待する出力を今のコードから作り直すには、次のコマンドを実行します。

```bash
UPDATE_GOLDEN=1 swift test
```

コミットする前に、差分を読んで確かめます。

> Important: fixtureの表は、わざと崩してあります。
> エディターの保存時の整形も含めて、Markdownの整形やlintの自動修正をかけないでください。

### ユニバーサルバイナリを作る

AppleシリコンとIntelの両方で動くリリース用の実行ファイルは、次のスクリプトで作ります。

```bash
Scripts/build-universal.sh
```

`.build/universal/docc-table-format`に書き出します。
別の場所に書き出すには、フォルダーではなくファイルのパスを渡します。
ビルドには、Xcodeを含むSwiftのツールチェーンが必要で、30秒ほどかかります。
動かす側のMacには、Swiftは要りません。
署名も公証もしないので、ダウンロードしたものには、Gatekeeperが警告を出すことがあります。
Linux向けのバイナリは作れません。

### 第三者のコードの表示

配るものに入る第三者のコードの表示は、2つのファイルにあります。
表示を足すか直すのは、次のときです。

- `THIRD-PARTY-NOTICES.txt`: ソースと、ビルドしたバイナリに入る分

  `Package.resolved`の依存か、Unicodeのデータを更新したら見直します。

- `docs/site-third-party-notices.txt`: ドキュメントサイトに入る、`docc`のJavaScriptとCSSの分

  `Scripts/build-docs.sh`が、サイトの`THIRD-PARTY-NOTICES.txt`に写します。
  手元かGitHub ActionsのランナーのXcodeが変わったら、ツールチェーンの`usr/share/docc/render`に入るライブラリと版を確かめて見直します。

### Claude Codeの設定

リポジトリには、Claude Codeの設定が入っています (`.claude/`)。
エージェント向けの指示は、ルートの`CLAUDE.md`にあります。

- `settings.json`で、ビルド、テスト、lint、`Scripts/check.sh`を、確認なしで実行できるようにしている

- PostToolUseフックが、Claudeが編集した`.swift`ファイルに`swift format`をかける

- Stopフックが、Claudeが作業を終える前に、`swift build`、`swift test`、lintを実行する

  実行するのは、コミットしていない`.swift`ファイルの変更があるか、セッションの開始後に`.swift`ファイルの変更をコミットしたときだけである。
  どれかが失敗している間、Claudeは作業を続ける。
  3回続けて止めた後は、失敗したままであることを知らせて、終了を許す。

- フックは、JSONの処理に`jq`を使う

  macOSに標準で入っている。
  `jq`がなければ、エラーを出して何もしない。

- `settings.json`で、`claude-plugins-official`マーケットプレイスの`swift-lsp`プラグインを有効にしている

  XcodeとSwiftのツールチェーンに付属する`sourcekit-lsp`を通して、定義への移動、参照の検索、型の情報をClaudeが使える。
