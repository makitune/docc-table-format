# VS Codeで使う

VS Codeのタスクで表を検査、整形し、警告とエラーを該当する行に表示する方法です。

## 概要

プロジェクトに設定ファイルを1つ置くと、VS Codeから`lint`と`format`を実行できます。
拡張機能は要りません。
保存したときに自動で検査、整形する機能はないので、タスクを選んで実行します。

### タスクを設定する

先に、<doc:Getting-Started>の手順で、`docc-table-format`だけで動く状態にします。
SwiftPMのプラグインとして使うなら、この準備の代わりに、後の「SwiftPMプラグインで動かす」のとおりに設定を変えます。

VS Codeで開くフォルダーに、次の内容の`.vscode/tasks.json`を作ります。
すでにあれば、`tasks`の中の3つを書き足します。

```json
{
  "version": "2.0.0",
  "tasks": [
    {
      "label": "docc-table-format lint",
      "type": "process",
      "command": "docc-table-format",
      "args": ["lint", "."],
      "problemMatcher": {
        "owner": "docc-table-format",
        "source": "docc-table-format",
        "fileLocation": ["relative", "${workspaceFolder}"],
        "pattern": {
          "regexp": "^(.+?):(\\d+): (error|warning): (.+)$",
          "file": 1,
          "line": 2,
          "severity": 3,
          "message": 4
        }
      }
    },
    {
      "label": "docc-table-format format",
      "dependsOn": ["docc-table-format write", "docc-table-format lint"],
      "dependsOrder": "sequence",
      "problemMatcher": []
    },
    {
      "label": "docc-table-format write",
      "hide": true,
      "type": "process",
      "command": "docc-table-format",
      "args": ["format", "--write", "${fileDirname}/${fileBasenameNoExtension}.md"],
      "problemMatcher": []
    }
  ]
}
```

`docc-table-format format`は、ファイルを書き換える`docc-table-format write`と、検査を順に実行します。
`docc-table-format write`は単独で使わないので、`hide`でタスクの一覧から隠しています。

検査は、開いたフォルダーの中の`.md`ファイルが対象です。
ただし、`.github`のようにドットで始まる名前のファイルやフォルダーは含みません。
`node_modules`のように要らないフォルダーがあれば、検査の`args`に`"--exclude", "**/node_modules"`のように足します。
指定のしかたは、<doc:Choosing-Tables>にあります。
`tasks.json`では、パターンをシェル用の引用符 (`'`) で囲みません。

### 検査する

1. コマンドパレットで「タスク: タスクの実行」を選びます。
2. `docc-table-format lint`を選びます。

警告とエラーが、「問題」パネルと、エディターの該当する行に表示されます。
原因と直し方は、<doc:Problems>にあります。

読めないファイルのように、行番号のないエラーは「問題」パネルに出ません。
こうしたエラーは、ターミナルの出力で確かめてください。

### 整形する

1. 整形する`.md`ファイルを開きます。
2. 検査と同じ手順で、`docc-table-format format`を選びます。

整形の後に検査も実行され、「問題」パネルの表示が新しい結果に変わります。
整形で直らない誤りと、ほかのファイルの警告は残ります。

書き換えるのは、開いている`.md`ファイルだけです。
VS Codeの既定の設定では、保存していない編集は、タスクの前に保存されます。

`.md`以外のファイルを開いているときは、そのファイルの代わりに、同じフォルダーにある同じ名前の`.md`ファイルを整形します。
なければエラーになり、何も書き換えません。

整形に失敗すると、検査は実行されず、「問題」パネルの表示は前のまま残ります。
原因は、ターミナルの出力で確かめてください。
原因を直したら、もう一度整形するか検査します。

> Important: `format`は、本文の空のセルを、左のセルとの結合に変えます。
> 空のまま残す方法は、<doc:Cell-Spans>の「空のセル」にあります。

### SwiftPMプラグインで動かす

<doc:Continuous-Integration>の手順でパッケージを依存に加えてあれば、`PATH`に実行ファイルを置かずに使えます。
上の設定のうち、2つのタスクの`command`と`args`を、次のように変えます。

`docc-table-format lint`は、次のとおりです。

```json
"command": "swift",
"args": ["package", "docc-table-check"],
```

`docc-table-format write`は、次のとおりです。

```json
"command": "swift",
"args": [
  "package", "--allow-writing-to-package-directory", "docc-table-format",
  "${fileDirname}/${fileBasenameNoExtension}.md"
],
```

VS Codeでは、パッケージのルートを開きます。
プラグインはルートからの相対パスを表示するので、ほかのフォルダーを開くと、警告とエラーが該当する行に表示されません。
