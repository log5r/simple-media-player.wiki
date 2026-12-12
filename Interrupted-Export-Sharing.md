# iPhone・iPad での共有の中断と書き出し対象

共有シートを表示したまま端末を開閉すると、iOS が共有用のコントローラーを作り直すことがあります。そこで、アプリはコントローラーを破棄した後も、同じ画面を再構成できるように書き出し済みのファイルを保持します。

[Issue #186](https://github.com/log5r/simple-media-player/issues/186) で報告されたのは、リスト A の共有画面が完了通知なしで閉じた後、リスト B で「書き出す…」を選んでも、A のファイルが共有画面に表示される問題です。従来の `MainView.startExport` は、未完了の共有セッションがあると、そのセッションを再表示して処理を終えていました。

## 共有シートを作り直す場合と新しく書き出す場合

[PR #204](https://github.com/log5r/simple-media-player/pull/204) では、共有シートの表示状態と一時ファイルを保持するセッションを [`IPhoneExportPresentation`](https://github.com/log5r/simple-media-player/blob/57534fac9c2d7bf3a2c79f5fe8ffb0db18515e5e/SimpleMediaPlayer/Views/Top/IPhoneShareSheet.swift) にまとめ、操作ごとに次のように扱います。

| 操作 | 一時ファイルと完了通知の扱い |
| --- | --- |
| 同じ共有シートのコントローラーを作り直す | 同じ `SharedExportSession` のファイルを使います。提示 ID が異なる古いコントローラーの完了通知は無視します。 |
| 共有が中断した後に「書き出す…」を選ぶ | `IPhoneExportPresentation.beginExport` で前回のセッションをキャンセルします。前回の一時ファイルの削除を予約し、保留していたエラー表示を取り消して、今回の項目から書き出しを始めます。 |
| 共有を完了するか、共有画面でキャンセルする | そのセッションの一時ファイルを削除します。現在のセッション ID と一致する場合だけシートを閉じ、一部のファイルを書き出せなかった場合はエラーを一度だけ表示します。 |

リストが前回と同じでも、「書き出す…」を選んだ時点の項目から準備します。前回の書き出し後に曲の情報やリストの内容が変わっている場合もあるためです。

## 回帰テスト

[`IPhoneShareSheetTests`](https://github.com/log5r/simple-media-player/blob/57534fac9c2d7bf3a2c79f5fe8ffb0db18515e5e/SimpleMediaPlayerTests/IPhoneShareSheetTests.swift) では、完了通知を送らずに `dismantleUIViewController` を呼びます。同じセッションでコントローラーを作り直すテストでは、共有完了までファイルが残ることを確認します。

別のリストを書き出すテストでは、前回のセッションを保持したまま、一時ディレクトリの削除を待ちます。これで、セッションの解放に伴う削除と、新しい書き出しを始めたことによる削除を区別できます。さらに、古い完了通知を送っても新しいシートが閉じず、共有対象が今回の音声ファイル 1 件だけで、元の音声とバイト単位で一致することを確認します。

`SharedExportSessionTests` では、ファイルを 1 件も書き出せず、アルバムのフォルダーだけが残った場合も確認します。この場合は共有セッションを作らず、一時ディレクトリを削除します。
