# DocCTableFormat

DocCのセル結合を保ったまま、Markdownの表を整形、検査するツールです。

@Metadata {
    @TechnologyRoot
}

## 概要

PrettierやmarkdownlintなどのMarkdown用の整形ツールは、DocCのセル結合を壊すか、誤りとして扱います。
`docc-table-format`は、DocCと同じ[swift-markdown](https://github.com/swiftlang/swift-markdown)で表を読み取り、表だけを書き換えます。

次の表では、「無料」が2行に、「なし」が2列に広がっています。
`docc-table-format`は、この結合を保ったまま、列の幅をそろえます。

```markdown
| プラン | 容量 | 月額    | 年額     |
| ------ | ---- | ------- | -------- |
| 無料   | 1GB  | なし              ||
| ^      | 2GB  | 広告を表示        ||
| 標準   | 50GB | 1,200円 | 12,000円 |
```

| プラン | 容量 | 月額    | 年額     |
| ------ | ---- | ------- | -------- |
| 無料   | 1GB  | なし              ||
| ^      | 2GB  | 広告を表示        ||
| 標準   | 50GB | 1,200円 | 12,000円 |

初めて使うときは、<doc:GettingStarted>から読んでください。

> Note: このツールは開発中で、まだ公開した版はありません。

## Topics

### 使い始める

- <doc:GettingStarted>

### 表の書き方

- <doc:CellSpans>
- <doc:Problems>

### 検査と整形の設定

- <doc:ChoosingTables>
- <doc:StyleAndSettings>

### 組み込み

- <doc:ContinuousIntegration>
- <doc:UsingTheLibrary>

### 変更の記録

- <doc:ReleaseNotes>

### 開発者向け

- <doc:DevelopmentGuide>
- <doc:Specification>
- <doc:DesignBackground>
