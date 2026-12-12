# DocCセル結合対応Markdownフォーマッター調査と表フォーマッター要件定義

Dec 6, 2026 · @makitune

## 結論

DocCのセル結合を壊さずに、lint・フォーマット・チェック・表の検証まで全部こなせる既製ツールは見つかりませんでした。一番近いのはApple公式の [swift-markdown](https://github.com/swiftlang/swift-markdown)（`MarkupFormatter` と同梱の `markdown-tool format`）です。

現実的な選択は、汎用のlint・整形ツールと、表だけを扱う自作ツールの組み合わせです。

## 検証結果

PrettierとmarkdownlintはDocCの列結合を壊すかエラーにします。
rumdlも表の整形 (MD060) を有効にすると列結合を壊します。
swift-markdownは結合を正しく扱いますが、そのままでは実用に足りません。
各ツールはソースや公式の説明を読み、Prettier、markdownlint、rumdlはDocCの表で実際に動かして確認しました。

### DocCの結合ルール

swift-cmark の `extensions/table.c` で確認した内容です。

- **列結合:** セル区切りの間に何もない `||` だけが結合になります。空白が入った `| |` はただの空セルです。1列目には使えません。
- **行結合:** 中身がちょうど `^` だけのセルが、上のセルとの結合になります。当初案の `"` ではなく、CommonMarkフォーラムの議論に合わせて `^` が採用されました（[Swift Forums](https://forums.swift.org/t/supporting-row-and-column-spanning-in-swift-docc-markdown-tables/59438/5)）。

```markdown
| 項目 | 説明 | 備考 |
| --- | --- | --- |
| big || small |
| ^ || 日本語 |
```

### Prettier 3.8.1

結合が壊れます。列は日本語の幅も含めてきれいに揃いますが、`| big || small |` が `| big  |      | small  |` に変わり、列結合が消えます。

### markdownlint

`||` が MD060（表の書式）のエラーになります。

### swift-markdown

結合セル（colspan・rowspan）を正しく扱い、整形の後も構造が変わらないことをテストで確かめています。`markdown-tool format` には、整形前後で構造が同じか検査する `--check-structural-equivalence` があります。

ただし、そのまま使えない点が4つあります。

1. 列幅を `String.count`（文字数）で計算しているため、**全角文字の列が揃いません**。
2. 出力は `|a  |b|` のような空白なしの詰めたスタイルで、設定で変えられません。
3. 文書全体を書き直すため、表以外の部分も変わります。
4. チェックモード（差分があれば失敗するモード）もlintルールもありません。CLIは標準入力から読んで標準出力に書くだけのサンプルツールです。

## 候補の比較

DocCの結合に対応しているのはswift-markdownだけで、汎用のlint・整形機能はほかのツールが上回ります。

| ツール | DocC結合 | 一般的なlint・整形 | チェックと適用 | 配布形態 |
| --- | --- | --- | --- | --- |
| [swift-markdown](https://github.com/swiftlang/swift-markdown) | ◎ 対応 | △ 整形のみ | ✕ | Swiftパッケージ |
| Prettier | ✕ 壊す | ◎ | ◎ | Node |
| markdownlint | ✕ エラー扱い | ◎ | ◎ | Node |
| [rumdl](https://docs.rs/crate/rumdl/0.4.2) | ✕ 壊す | ◎ | ◎ | 単一バイナリ |

rumdlは一つのネイティブバイナリでチェックと整形ができ、markdownlintの設定とも広く互換があります。
表の整形ルールMD060はPrettierと同じ動きを目指していて、初期状態ではオフです ([MD060の説明](https://docs.rs/crate/rumdl/0.4.2/source/docs/md060.md))。
0.4.2もDocCの結合に対応していません。
MD060で整形すると、どのスタイルでもDocCの結合が壊れるので、オフのまま使う前提にしています。
`tight`では空セルの`| |`が`||`の列結合になり、ほかのスタイルでは`||`の列結合が空セルになります。

## 推奨構成

一般的なlint・整形は既製ツールに任せ、表だけを自作ツールで扱います。

| 担当 | ツール | 設定 |
| --- | --- | --- |
| 一般的なlint・整形 | rumdl（単一バイナリ） | MD060 をオフ |
| 一般的なlint・整形（Node環境がある場合） | markdownlint-cli2 | MD060 をオフ |
| 表の検証と幅揃え | swift-markdown を使った自作ツール | 下の要件定義を参照 |

Prettierを使い続ける場合は、表の前に `<!-- prettier-ignore -->` を書いて除外します。DocCがこのコメントを表示しないかは、実際にビルドして確認が必要です。

## 自作表フォーマッターの要件定義

表だけを扱う整形・検査ツールを、Swiftパッケージ（ライブラリと実行ファイル）として作ります。中心部分は数百行程度の見込みで、手間の大半は全角幅の計算と結合セルの境界のテストです。

### 機能要件

1. **解析**
    - swift-markdown で解析します。セル結合は常に有効にし、ブロックディレクティブも解析します。
    - 表の位置情報（`SourceRange`）を使って表の部分だけを書き換え、それ以外は1バイトも変えません。
2. **幅揃え**
    - 幅は書記素クラスタ単位で数え、東アジアの文字幅（UAX #11）を考慮します。全角は2、絵文字も2です。
    - スタイルは「空白あり（`| a |`）」と「詰める（`|a|`）」から選べます。既定は「空白あり」です。
    - 列結合セルの幅は、結合する列の幅の合計に区切りの分を足して計算します。`||` の後ろ側のパイプが、他の行の列境界と同じ位置に来るように揃えます。
    - 区切り行の `:--`、`--:`、`:-:`（左・右・中央寄せ）を保ちます。セルの中身を寄せ方に合わせて詰めるかは設定で選べます。
    - 1行の長さが上限を超える表は、詰めるスタイルに切り替えます。
3. **検証**
    - ヘッダー: 見出しセルの数と区切り行のセル数が合っているか、空の見出しセルがないか、見出しに `^` がないか、必須の見出し名があるか（設定ファイルで指定）
    - 本文の列数: 結合を展開した後の列数が全部の行でそろっているか
    - 結合: 1列目の `||`、本文1行目の `^`、列結合の途中を指す `^` がないか。`| |`（空白入り）が結合のつもりで書かれていないか（警告）。`\^` のエスケープを正しく扱えているか
    - 整形の安全性: 整形の前後で構造が同じか（`hasSameStructure`）。整形を2回かけても結果が変わらないか
4. **CLI**
    - `check`: 差分を表示し、差分があれば終了コード1を返します。
    - `format --write`: ファイルを書き換えます。
    - 標準入出力、glob指定、除外パターンに対応します。
    - 出力形式は、人が読む形式、JSON、GitHub Actionsの注釈形式から選べます。
    - 表ごとに `<!-- docc-table-ignore -->` で対象外にできます。
5. **入れ子の表:** 引用（`>`）やリストの中の表も、行頭の記号を保ったまま整形します。

### 非機能要件

- 配布: macOS向けユニバーサルバイナリ、SwiftPMのコマンドプラグイン
- 性能: 1万行程度の文書を1秒以内に処理します。
- テスト: 結合を含む表と、全角文字を含む表のテストをそろえます。

### 対象外（または第2段階）

- 表以外のlintルール（rumdlなどに任せます）
- `.swift` ファイルのドキュメントコメント（`///`）の中の表（第2段階で対応を検討）
- 改行を含むセル（GFMの表では書けません）
- HTMLで書いた表
- Linux向け静的バイナリ (Static Linux SDK) とpre-commitのフック (要望が出てから対応)
  それまで、LinuxのCIではソースからビルドして使います。

## 実装言語の選定

実装言語はSwiftにします。DocC本体と同じパーサー（swift-cmark）をswift-markdown経由で使えるので、「どこが結合セルか」の判定がDocCとずれません。配布のしやすさを最優先するならGo、lint・整形まで一つにまとめたいならrumdl（Rust）へのDocC対応追加が候補です。

| 観点 | Swift | Go | Rust |
| --- | --- | --- | --- |
| DocCと同じ解析結果 | ◎ swift-markdown（DocCと同じswift-cmark）をそのまま使える | △ goldmarkなどは結合セル非対応。表の解析を自作するか、cgoでswift-cmarkを組み込む | △ comrak・pulldown-cmarkは結合セル非対応。swift-cmarkはC製なので、FFIで組み込むのは比較的容易 |
| 単一バイナリ配布 | ○ macOSは容易。LinuxはStatic Linux SDKで静的リンクできるが、Foundationを含むのでサイズは大きめ。Windowsはやや手間 | ◎ クロスコンパイルが一番簡単（cgoを使うと崩れる） | ○ muslで静的リンク可能。クロスビルドの準備がやや必要 |
| 全角文字の幅計算 | △ 標準にないので、EastAsianWidth.txtから表を自作 | ◎ go-runewidth | ◎ unicode-width・unicode-segmentation |
| Swiftプロジェクトへの組み込み | ◎ ライブラリとして直接使える。SwiftPMプラグインも素直に作れる | ○ artifactbundleにすればSwiftPMプラグインから呼べる（SwiftLintと同じ方式） | ○ Goと同じ |
| `///` コメント内の表（第2段階） | ◎ swift-syntaxでコメントを正確に取り出せる | △ 自前で抜き出す | △ 自前で抜き出す |
| 開発・CI環境 | △ LinuxのCIにSwiftツールチェーンが必要 | ◎ 軽い | ○ |

- **Swift（採用）:** DocC文書を書くチームはほぼSwift環境を持っています。弱点は全角幅の表の自作とLinux向けバイナリのサイズですが、どちらも致命的ではありません。swift-markdownは15ファイルでFoundationを使っていて、全角幅の処理は含みません。
- **Go:** Swiftのない環境（ドキュメント担当者のPCやWindows）にも配る場合に向きます。その場合、自作した表パーサーの結果をswift-markdownの解析結果と突き合わせる比較テストが必須です。
- **Rust（rumdlへのDocC対応追加）:** rumdlはGFM・MkDocs・MDXなど複数の記法に対応済みです。DocC対応が入れば、lint・整形・表の整形が一つのバイナリにまとまります。内部パーサーが結合セルを扱えるか、上流に取り込まれるかは未確認で、まずIssueでの相談が必要です。

## Sources

- [swift-markdown](https://github.com/swiftlang/swift-markdown)（`MarkupFormatter.swift`、`FormatCommand.swift`、`MarkupFormatterTests.swift` を確認）
- [swift-cmark](https://github.com/swiftlang/swift-cmark)（`gfm` ブランチの `extensions/table.c` を確認）
- [Supporting row and column spanning in Swift-DocC Markdown tables（Swift Forums）](https://forums.swift.org/t/supporting-row-and-column-spanning-in-swift-docc-markdown-tables/59438/5)
- [rumdl](https://docs.rs/crate/rumdl/0.4.2)
