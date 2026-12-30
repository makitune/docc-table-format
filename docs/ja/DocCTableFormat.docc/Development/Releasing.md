# リリースと公開

英語版を訳し直し、版をリリースしてサイトを公開する手順です。

## 概要

コマンドは、リポジトリのルートで実行します。
サイトの作り方と必要なXcodeは、<doc:Building-The-Site>にあります。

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

2. `docs/ja`の<doc:Release-Notes>の表の一番上に、版、日付、種類、内容を書き、表を整形する

   ```bash
   swift run docc-table-format format --write docs/ja/DocCTableFormat.docc/Usage/Release-Notes.md
   ```

   最初の版では、表の「公開前」と「未定」を版と日付に置き換えます。
   `README.md`と`docs/ja`の記事から、まだ公開した版がないという説明と、`<owner>`と`<version>`が決まっていないという説明を消し、残りの`<owner>`と`<version>`を実際の値にします。
   この記事の`<owner>`も、実際の値にします。

3. 利用者向けの記事の例を実行し直し、出力や表示が違えば、記事かツールを直す

4. 本文と数列の表からなる1万行程度の文書を、1秒以内に処理することを手で測る

   自動のテストは、桁違いに遅くなる変更だけを見つけます。

   ```bash
   swift build -c release
   for i in $(seq 100); do printf '## Title\n\ntext\n\n| a | b | c |\n|-|-|-|\n'; printf '| 1 | 2 | %s |\n' $(seq 94); echo; done > .build/large.md
   time .build/release/docc-table-format lint .build/large.md > /dev/null
   time .build/release/docc-table-format format .build/large.md > /dev/null
   ```

5. 変わった記事を、「英語の記事を訳し直す」の手順で訳す

6. `Scripts/check.sh`と`Scripts/build-docs.sh`を実行する

7. 変更をコミットしてブランチをpushし、`main`へのPull Requestを作る

   ```bash
   git push -u origin release-1.2.3
   ```

8. Pull RequestでGitHub Actionsの検査が通るのを確かめてから、マージする

9. マージした後の`main`の最新のコミットに、版のタグを付けてpushする

   ```bash
   git switch main
   git pull
   git tag 1.2.3
   git push origin 1.2.3
   ```

10. ワークフローが終わったら、公開されたサイトの変更履歴を開いて確かめる

11. GitHub Releasesでそのタグのリリースを作り、本文に変更履歴へのリンクを書く

    ```text
    https://<owner>.github.io/docc-table-format/ja/documentation/docctableformat/release-notes
    https://<owner>.github.io/docc-table-format/en/documentation/docctableformat/release-notes
    ```
