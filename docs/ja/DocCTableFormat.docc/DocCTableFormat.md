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

初めて使うときは、<doc:Getting-Started>から読んでください。

このサイトに使われている第三者のコードの表示は、[THIRD-PARTY-NOTICES.txt](https://makitune.github.io/docc-table-format/THIRD-PARTY-NOTICES.txt)にあります。

## Topics

### 記事

- <doc:Usage>
- <doc:Development>
