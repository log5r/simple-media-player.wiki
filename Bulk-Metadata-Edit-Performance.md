# 一括編集の所要時間と読み込み回数

Issue: [#65](https://github.com/log5r/simple-media-player/issues/65)（元は [#27](https://github.com/log5r/simple-media-player/issues/27)）、PR: [#56](https://github.com/log5r/simple-media-player/pull/56)、[#63](https://github.com/log5r/simple-media-player/pull/63)。確認日: 2026-10-11（JST）。

## 計測の条件

- 修正前は #63 のマージ直前の c77a105、修正後は main の 88f559c。修正後には #64・#67・#68・#69 も含まれる。一括編集の経路に関係するのは #64（ラウドネスのキャッシュの引き継ぎ）と #68（代替値の読み込み）である。
- 曲は 500 曲で、内訳は MP3 167・M4A 167・FLAC 166。どれも 30 秒、44.1 kHz ステレオのサイン波で、タイトル・アーティスト・アルバム・コメントを付けた。
  - MP3 は lame 3.100、ID3v2.3、余白なし。
  - M4A は ffmpeg の AAC で、`moov` が先頭にある。
  - FLAC は flac 1.5.0 で作り、8 KiB の PADDING がある。
- 書き込みの経路は前後で同じだった。MP3 と M4A は全体の書き直し、FLAC はその場での上書きになった。
- 入口は、`BulkMetadataEditView.save()` が呼ぶ `LibraryService.updateEmbeddedMetadata(for:patch:in:progress:)`。パッチは `fields: [.comment]`。画面と同じく、MainActor の Task から進捗のクロージャ付きで呼んだ。
- ストアは、アプリと同じスキーマのディスク上の SQLite。曲の登録は `BulkMetadataPatchTests` と同じ方法で、ブックマークの代わりにパスを使った。
- 時間は、Debug と Release で各 3 回の中央値。毎回、曲のコピーから始めた。
- 読み込み回数と `context.save()` の回数は、コミットしない一時的なカウンターで数えた。`context.save()` の回数は `ModelContext.didSave` の通知の数とも一致した。

## 結果

| 版 | 構成 | 所要時間 | `context.save()` | 1 回あたり | 保存の合計（割合） |
| --- | --- | --- | --- | --- | --- |
| 修正前 | Debug | 2.217 秒 | 500 回 | 0.60 ms | 0.340 秒（15%） |
| 修正後 | Debug | 1.484 秒 | 500 回 | 0.56 ms | 0.317 秒（21%） |
| 修正前 | Release | 2.106 秒 | 500 回 | 0.58 ms | 0.336 秒（16%） |
| 修正後 | Release | 1.470 秒 | 500 回 | 0.56 ms | 0.323 秒（22%） |

曲あたりのファイル読み込み回数は次のとおり。

| 読み込み | 修正前 | 修正後 |
| --- | --- | --- |
| AVAsset の全メタデータ（`allMetadata`） | 1 | 0 |
| 形式ごとのリーダー（ID3／MP4／Xiph） | 1 | 0 |
| FLAC の先頭の読み込み（`canWrite`） | 2 | 1（編集可否の確認だけ） |
| ライターが書き込み前に既存タグを読む | 1 | 1 |
| 下位の `MediaFileRewriter.read` | 平均 10.3 | 平均 7.7 |

すべての実行で、更新 500 件・失敗 0 件だった。500 ファイルとも新しいコメントを読み戻せた。

### 代替値を表示している曲

アーティストやアルバムが「Unknown Artist」「Unknown Album」になっている曲では、修正後も `itemDraftResolvingPlaceholders` が `editableMetadataDraft` を呼ぶ。このため、読み込み回数と時間は修正前と同じになる（Release で 2.089 秒 → 2.157 秒）。

## `context.save()` をまとめるかの判断

修正後の Release で、テストから差し込んだ保存処理によって、N 曲ごとにだけ保存した場合を試算した。

| 保存の間隔 | 回数 | 保存の合計 | 所要時間 |
| --- | --- | --- | --- |
| 1 曲ごと（現行） | 500 | 0.323 秒 | 1.470 秒 |
| 10 曲ごと | 50 | 0.109 秒 | 1.245 秒 |
| 50 曲ごと | 10 | 0.069 秒 | 1.060 秒 |
| 最後に 1 回 | 1 | 0.060 秒 | 1.053 秒 |

- 3 つの間隔は同じプロセスで続けて測ったため、2 つ目以降は温まった状態の値である。
- 曲ごとの保存のコストは、1 曲あたり約 0.6 ms、500 曲で約 0.3 秒だった。まとめた場合に縮む時間は最大で約 0.4 秒である。
- 判断: 曲ごとの保存（#56）を続ける。中断やクラッシュでストアとファイルの内容がずれない利点に比べ、まとめて得られる短縮は小さい。
- ただし、この計測には、実際のアプリで保存のたびに起きる `@Query` と一覧の更新の負荷が含まれていない。画面の応答に問題が見つかった場合は、次の方針でまとめる。
  - 10〜50 曲ごとに保存し、キャンセル時と終了時には必ず保存する。
  - 保存に失敗しても `ModelContext.rollback()` は使わない。mainContext の、そのバッチ以外の未保存の変更まで捨てるためである。メモリ上の変更を残し、次の区切りで保存し直す。

## UI テスト

| プラットフォーム | テスト | 結果 |
| --- | --- | --- |
| macOS | `BulkMetadataEditabilityUITests`、`SimpleMediaPlayerUITests/testDraggingAcrossRowsSelectsTheEntireRangeForEditing` | 成功 |
| iPhone 18 Pro（iOS 27.0 Simulator） | `BulkMetadataEditabilityUITests`、`IPhoneLibraryWorkflowUITests/testSettingsAndBulkEditing` | 成功 |
| iPad Pro 11-inch (M5)（iOS 27.0 Simulator） | `BulkMetadataEditabilityUITests` | 失敗（3 回とも） |

- **iPad の失敗**: 110 行目の `waitForValue("2", of: editSelectedMediaButton)` がタイムアウトする。iPad のツールバーのボタンには、`accessibilityValue` が公開されていない。
- **macOS の UI テストの実行**: 自動化モードを有効にするとき、利用者の認証を求められる。認証できない状態では「Timed out while enabling automation mode」で失敗する。署名は ad-hoc（`CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=- CODE_SIGNING_REQUIRED=NO`）にする。
- **iOS Simulator のビルド**: 通常のスキームで build-for-testing すると、単体テストのターゲットが型検査の時間切れでコンパイルできない（`VideoSpectrumAnalysisTests.swift:92`、`VisualizationSuppressionTests.swift:127`）。今回は、別の worktree でスキームから単体テストのターゲットを外してビルドした。
- **進捗バーとキャンセル**: 保存中の進捗バー（`bulkEditProgress`）とキャンセルボタン（`bulkEditStopButton`）を扱う UI テストはない。

## 未検証

- 実際のアプリで保存のたびに起きる画面の更新のコストと、画面の応答性
- セキュリティスコープ付きブックマークの解決コスト（修正前は曲ごとに 2 回、修正後は 1 回）
- 余白のある MP3、`moov` が末尾にある M4A、キャッシュが冷えた状態、キャンセル時
- Music・Finder・ほかのタグエディターでの読み込み
