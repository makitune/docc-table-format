# DocCTableFormat

DocCのセル結合を保ったまま、Markdownの表を整形、検査するツールです。

@Metadata {
    @TechnologyRoot
}

## Overview

PrettierやmarkdownlintなどのMarkdown用の整形ツールは、DocCのセル結合を壊すか、誤りとして扱います。
`docc-table-format`は、DocCと同じ[swift-markdown](https://github.com/swiftlang/swift-markdown)で表を読み取り、表だけを書き換えます。

## Topics

### 表の書き方

- <doc:CellSpans>
