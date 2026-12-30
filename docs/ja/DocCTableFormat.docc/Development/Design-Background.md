# 設計の背景

このツールを作ると決めたときの、調査、比較、選定の記録です。

## 概要

2026年12月6日の調査をもとに、12月12日までに確かめたことを加えた記録です。
当時の判断の理由を残すためのもので、原則として更新しません。
今の動きは、<doc:Specification>と利用者向けの記事を見てください。

結論は、次の2つでした。

- DocCのセル結合を壊さずに、lint、整形、検査、表の検証まですべてこなせる既製のツールは見つからなかった

  一番近いのは、Apple公式の[swift-markdown](https://github.com/swiftlang/swift-markdown) (`MarkupFormatter`と、同梱の`markdown-tool format`) だった。

- 現実的な選択は、汎用のlintと整形のツールと、表だけを扱う自作のツールの組み合わせである

### 検証結果

各ツールのソースや公式の説明を読み、Prettier、markdownlint、rumdlは、DocCの表で実際に動かして確認しました。

- Prettier 3.8.1: 列の結合を壊す

  列は日本語の幅も含めてきれいにそろうが、`| big || small |`が`| big  |      | small  |`に変わり、列の結合が消える。

- markdownlint: `||`がMD060 (表の書式) のエラーになる

- rumdl 0.4.2: 表の整形 (MD060) を有効にすると、どのスタイルでも結合を壊す

  `tight`では空のセルの`| |`が`||`の列の結合になり、ほかのスタイルでは`||`の列の結合が空のセルになる。

- swift-markdown: 結合を正しく扱うが、そのままでは実用に足りない

結合の書き方は、swift-cmarkの`extensions/table.c`で確認しました。
行の結合の記号は、当初の案では`"`でしたが、CommonMarkのフォーラムの議論に合わせて`^`が採用されています ([Swift Forums](https://forums.swift.org/t/supporting-row-and-column-spanning-in-swift-docc-markdown-tables/59438/5))。
書き方の説明は、<doc:Cell-Spans>にあります。

### swift-markdownに足りない点

swift-markdownは、結合したセル (colspanとrowspan) を正しく扱い、整形の後も構造が変わらないことをテストで確かめています。
`markdown-tool format`には、整形の前後で構造が同じかを検査する`--check-structural-equivalence`もあります。
ただし、そのまま使えない点が5つありました。

1. 列の幅を`String.count` (文字数) で計算するので、全角文字の列がそろわない

2. 出力は`|a  |b|`のような空白なしの詰めたスタイルで、設定で変えられない

3. 文書全体を書き直すので、表以外の部分も変わる

4. チェックモード (差分があれば失敗するモード) もlintのルールもない

   CLIは、入力を読んで整形の結果を標準出力に書くだけのサンプルである。

5. 整形すると、セルの中の`\^`と`\|`のエスケープが失われ、行や列の結合に変わる

### 候補の比較

DocCの結合に対応しているのはswift-markdownだけで、汎用のlintと整形の機能は、ほかのツールが上回りました。

| ツール         | DocCの結合   | 一般的なlintと整形 | チェックと適用 |
| -------------- | ------------ | ------------------ | -------------- |
| swift-markdown | ◎ 対応       | △ 整形のみ         | ✕              |
| Prettier       | ✕ 壊す       | ◎                  | ◎              |
| markdownlint   | ✕ エラー扱い | ◎                  | ◎              |
| rumdl          | ✕ 壊す       | ◎                  | ◎              |

配布の形は、swift-markdownがSwiftパッケージ、PrettierとmarkdownlintがNode、rumdlが単一のバイナリです。

rumdlは、1つのネイティブバイナリでチェックと整形ができ、markdownlintの設定とも広く互換があります。
表の整形のルールMD060は、Prettierと同じ動きを目指していて、初期状態ではオフです ([MD060の説明](https://docs.rs/crate/rumdl/0.4.2/source/docs/md060.md))。
結合を壊すので、オフのまま使う前提にしました。

### 推奨構成

一般的なlintと整形は既製のツールに任せ、表だけを自作のツールで扱います。

| 担当                                      | ツール                             | 設定                |
| ----------------------------------------- | ---------------------------------- | ------------------- |
| 一般的なlintと整形                        | rumdl                              | MD060をオフ         |
| 一般的なlintと整形 (Nodeの環境がある場合) | markdownlint-cli2                  | MD060をオフ         |
| 表の検証と幅の調整                        | swift-markdownを使った自作のツール | <doc:Specification> |

Prettierを使い続ける場合は、表の前に`<!-- prettier-ignore -->`を書いて除外します。
DocCがこのコメントを表示しないことは、2026年12月26日に実際にビルドして確かめました。

自作のツールは、Swiftパッケージ (ライブラリと実行ファイル) として作ることにしました。
中心の部分は数百行程度で、手間の大半は、全角の幅の計算と、結合したセルの境界のテストになる見込みでした。

### 実装言語の選定

実装言語はSwiftにしました。
DocC本体と同じパーサー (swift-cmark) をswift-markdown経由で使えるので、「どこが結合したセルか」の判定がDocCとずれないためです。

| 観点                            | Swift                  | Go               | Rust             |
| ------------------------------- | ---------------------- | ---------------- | ---------------- |
| DocCと同じ解析結果              | ◎ そのまま使える       | △ 自作か組み込み | △ 組み込み       |
| 単一バイナリの配布              | ○ macOSは容易          | ◎ 一番簡単       | ○ 準備がやや必要 |
| 全角文字の幅の計算              | △ 表を自作             | ◎ 既製品がある   | ◎ 既製品がある   |
| Swiftのプロジェクトへの組み込み | ◎ 直接使える           | ○ プラグイン経由 | ○ プラグイン経由 |
| `///`コメントの中の表           | ◎ 正確に取り出せる     | △ 自前で抜き出す | △ 自前で抜き出す |
| 開発とCIの環境                  | △ LinuxでもSwiftが必要 | ◎ 軽い           | ○                |

それぞれの詳細は、次のとおりです。

- 解析: Swiftでは、DocCと同じswift-cmarkを使うswift-markdownがそのまま使える

  Goのgoldmarkなどは結合したセルに対応していないので、表の解析を自作するか、cgoでswift-cmarkを組み込む。
  Rustのcomrakとpulldown-cmarkも対応していないが、swift-cmarkはC製なので、FFIで組み込むのは比較的容易である。

- 配布: Swiftは、LinuxではStatic Linux SDKで静的にリンクできるが、Foundationを含むのでサイズが大きめで、Windowsはやや手間がかかる

  Goはクロスコンパイルが一番簡単だが、cgoを使うと崩れる。
  Rustはmuslで静的にリンクできるが、クロスビルドの準備がやや要る。

- 幅の計算: Swiftには標準の機能がないので、`EastAsianWidth.txt`から表を自作する

  Goにはgo-runewidth、Rustにはunicode-widthとunicode-segmentationがある。

- 組み込み: Swiftは、ライブラリとして直接使え、SwiftPMプラグインも素直に作れる

  GoとRustは、artifactbundleにすれば、SwiftLintと同じ方式でSwiftPMプラグインから呼べる。

- `///`コメントの中の表 (後の段階で対応を検討): Swiftは、swift-syntaxでコメントを正確に取り出せる

言語ごとの判断は、次のとおりです。

- Swift (採用): DocCの文書を書くチームは、ほぼSwiftの環境を持っている

  弱点は、全角の幅の表の自作とLinux向けバイナリのサイズだが、どちらも致命的ではない。
  swift-markdownは、15ファイルでFoundationを使っていて、全角の幅の処理は含まない。

- Go: 配布のしやすさを最優先し、Swiftのない環境 (ドキュメント担当者のPCやWindows) にも配る場合に向く

  その場合、自作した表のパーサーの結果を、swift-markdownの解析結果と突き合わせる比較テストが必須になる。

- Rust (rumdlへのDocC対応の追加): lintと整形まで1つにまとめたい場合の候補になる

  rumdlは、GFM、MkDocs、MDXなど複数の記法に対応済みである。
  内部のパーサーが結合したセルを扱えるか、上流に取り込まれるかは未確認で、まずIssueでの相談が必要になる。

### 出典

- [swift-markdown](https://github.com/swiftlang/swift-markdown) (`MarkupFormatter.swift`、`FormatCommand.swift`、`MarkupFormatterTests.swift`を確認)
- [swift-cmark](https://github.com/swiftlang/swift-cmark) (`gfm`ブランチの`extensions/table.c`を確認)
- [Supporting row and column spanning in Swift-DocC Markdown tables (Swift Forums)](https://forums.swift.org/t/supporting-row-and-column-spanning-in-swift-docc-markdown-tables/59438/5)
- [rumdl 0.4.2](https://docs.rs/crate/rumdl/0.4.2)
