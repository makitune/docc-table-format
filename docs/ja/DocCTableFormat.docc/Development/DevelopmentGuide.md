# 開発の手引き

このリポジトリをビルド、テストし、変更するための手順です。

## 概要

開発には、Swift 6.2以降と、macOS 15以降が必要です。
ユニバーサルバイナリを作るにはXcodeが、ドキュメントサイトを作るにはXcode 27以降が必要です。
コマンドは、リポジトリのルートで実行します。

動きの規則と理由は<doc:Specification>に、ツールを作った経緯は<doc:DesignBackground>にあります。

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
1分ほどかかります。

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

### ドキュメントサイトを作る

記事は、日本語 (`docs/ja`) と英語 (`docs/en`) のDocCのカタログです。
ページの上のリンクで言語を切り替えられるように、同じページは同じファイル名にします。

| 記事       | 置き場所                                   | 言語         |
| ---------- | ------------------------------------------ | ------------ |
| 利用者向け | カタログの`Usage`フォルダー                | 日本語と英語 |
| 開発者向け | `docs/ja/DocCTableFormat.docc/Development` | 日本語だけ   |

記事を足したら、同じフォルダーのまとめのページ (`Usage.md`か`Development.md`) の`## Topics`に、リンクを足します。
仕様の主題ごとの記事は、`Specification.md`の`## Topics`に足します。
利用者向けの記事が日本語と英語の片方にしかなければ、`Scripts/build-docs.sh`が失敗します。

記事を書いている間は、`docc preview`で見ます。
記事を保存するたびに、ページを作り直します。

```bash
mkdir -p .build
xcrun docc preview docs/ja/DocCTableFormat.docc --output-dir .build/docs-preview
```

`http://localhost:8080/documentation/docctableformat`を開き、終わったらControl+Cで止めます。
英語版を見るには、`docs/ja`を`docs/en`に変えます。
見られるのはカタログ1つだけで、言語を切り替えるリンクは出ず、見出しなどDocCが足す文字は英語になります。
英語版は配色もDocCの既定のままになり、表の背景色と罫線の色は、どちらの言語でも付きません。

公開するものと同じ、日英を合わせたサイトは、次のスクリプトで作ります。
記事の表を検査してから、`.build/docs/docc-table-format`に書き出します。
配色は日英で共通で、日本語のカタログの`theme-settings.json`で決めます。

```bash
Scripts/build-docs.sh
```

言語の切り替えも含めて確かめるには、`.build/docs`を配信し、`http://localhost:8000/docc-table-format/`を開きます。

```bash
python3 -m http.server -d .build/docs
```

### 英語の記事を訳し直す

利用者向けの記事は、日本語版を正とし、英語版はそれを翻訳して作ります。
日本語の記事を変えたら、リリースの前に、変わった記事だけを訳し直します。

まず、前の版のタグから変わった記事を調べます。
最初の版では、タグの代わりに、英語の記事を最後に訳したコミットを指定します。

```bash
git diff --stat <前の版のタグ> -- docs/ja/DocCTableFormat.docc/DocCTableFormat.md docs/ja/DocCTableFormat.docc/Usage
```

変わった箇所を、`docs/en`の同じ名前の記事に反映します。

- コマンド、オプション名、ツールの出力の文言は、日本語版と同じにする
- 例の表は中身を英語にし、ツールの出力の例は、その表で実行した結果に置き換える
- 用語は今の英語の記事に合わせ、「誤り」はmistake、「エラー」はerror、「警告」はwarningとする

最後に表を整形し、`Scripts/build-docs.sh`で確かめます。

```bash
swift run docc-table-format format --write 'docs/en/**/*.md'
```

### GitHub Actionsでの検査と公開

`.github/workflows/docs.yml`は、`main`へのpushとPull Requestのときに、`lint --output-format github`でMarkdownの表を検査し、`Scripts/build-docs.sh`でサイトを作ります。
`Tests`のfixtureは検査しません。

版のタグ (`1.2.3`のような形) をpushしたときと、Actionsの画面から手動で実行したときは、作ったサイトをGitHub Pagesに公開します。
手動で実行すると、選んだブランチかタグの内容がそのまま公開されます。
公開済みのサイトを直すときのほかは、版のタグを選びます。

### リリースする

リリースの変更は、Pull Requestで`main`に入れます。

1. `main`を最新にして、作業ブランチを作る

   ```bash
   git switch main
   git pull
   git switch -c release-1.2.3
   ```

2. `docs/ja`の<doc:ReleaseNotes>の表の一番上に、版、日付、種類、内容を書き、表を整形する

   ```bash
   swift run docc-table-format format --write docs/ja/DocCTableFormat.docc/Usage/ReleaseNotes.md
   ```

   最初の版では、表の「公開前」と「未定」を版と日付に置き換えます。
   `README.md`と`docs/ja`の記事から、まだ公開した版がないという説明と、`<owner>`と`<version>`が決まっていないという説明を消し、残りの`<owner>`と`<version>`を実際の値にします。
   手引きの`<owner>`も、実際の値にします。

3. 変わった記事を、「英語の記事を訳し直す」の手順で訳す

4. `Scripts/check.sh`と`Scripts/build-docs.sh`を実行する

5. 変更をコミットしてブランチをpushし、`main`へのPull Requestを作る

   ```bash
   git push -u origin release-1.2.3
   ```

6. Pull RequestでGitHub Actionsの検査が通るのを確かめてから、マージする

7. マージした後の`main`の最新のコミットに、版のタグを付けてpushする

   ```bash
   git switch main
   git pull
   git tag 1.2.3
   git push origin 1.2.3
   ```

8. ワークフローが終わったら、公開されたサイトの変更履歴を開いて確かめる

9. GitHub Releasesでそのタグのリリースを作り、本文に変更履歴へのリンクを書く

   ```text
   https://<owner>.github.io/docc-table-format/ja/documentation/docctableformat/releasenotes
   https://<owner>.github.io/docc-table-format/en/documentation/docctableformat/releasenotes
   ```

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
