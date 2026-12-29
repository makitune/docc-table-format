# VS Codeで使う

VS Codeのタスクで表を検査、整形し、警告とエラーを該当する行に表示する方法です。

## 概要

プロジェクトに設定ファイルを1つ置くと、VS Codeから`lint`と`format`を実行できます。
拡張機能は要りません。
保存したときに自動で検査、整形する機能はないので、タスクを選んで実行します。

### タスクを設定する

先に、<doc:GettingStarted>の手順で、`docc-table-format`だけで動く状態にします。
SwiftPMのプラグインとして使うなら、この準備の代わりに、後の「SwiftPMプラグインで動かす」のとおりに設定を変えます。

VS Codeで開くフォルダーに、次の内容の`.vscode/tasks.json`を作ります。
すでにあれば、`tasks`の中の2つを書き足します。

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
      "type": "process",
      "command": "docc-table-format",
      "args": ["format", "--write", "${fileDirname}/${fileBasenameNoExtension}.md"],
      "problemMatcher": []
    }
  ]
}
```

検査は、開いたフォルダーの中の`.md`ファイルが対象です。
ただし、`.github`のようにドットで始まる名前のファイルやフォルダーは含みません。
`node_modules`のように要らないフォルダーがあれば、検査の`args`に`"--exclude", "**/node_modules"`のように足します。
指定のしかたは、<doc:ChoosingTables>にあります。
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
3. もう一度検査します。
   検査するまでは、整形する前の警告が残ります。

書き換えるのは、開いている`.md`ファイルだけです。
VS Codeの既定の設定では、保存していない編集は、タスクの前に保存されます。

`.md`以外のファイルを開いているときは、そのファイルの代わりに、同じフォルダーにある同じ名前の`.md`ファイルを整形します。
なければエラーになり、何も書き換えません。

> Important: `format`は、本文の空のセルを、左のセルとの結合に変えます。
> 空のまま残す方法は、<doc:CellSpans>の「空のセル」にあります。

### SwiftPMプラグインで動かす

<doc:ContinuousIntegration>の手順でパッケージを依存に加えてあれば、`PATH`に実行ファイルを置かずに使えます。
上の設定の`command`と`args`を、次のように変えます。

検査のタスクは、次のとおりです。

```json
"command": "swift",
"args": ["package", "docc-table-check"],
```

整形のタスクは、次のとおりです。

```json
"command": "swift",
"args": [
  "package", "--allow-writing-to-package-directory", "docc-table-format",
  "${fileDirname}/${fileBasenameNoExtension}.md"
],
```

VS Codeでは、パッケージのルートを開きます。
プラグインはルートからの相対パスを表示するので、ほかのフォルダーを開くと、警告とエラーが該当する行に表示されません。
