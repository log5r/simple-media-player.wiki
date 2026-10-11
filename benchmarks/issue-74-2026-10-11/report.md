# #74: 代替値を表示している曲の一括メタデータ編集

確認日: 2026-10-11（JST）。対象は [#74](https://github.com/log5r/simple-media-player/issues/74)。既存の `Bulk-Metadata-Edit-Performance` の結果は維持し、その「代替値を表示している曲」の追記として扱う。

## 原因と修正

未編集の曲に `Unknown Artist` または `Unknown Album` が表示されている場合、従来の一括編集は、その文字列が原本のタグにもあるかを編集画面用の全メタデータ読取で確かめていた。コメントだけを更新する場合も曲ごとに AVAsset のメタデータと各形式のタグを読み、不要な文字列・アートワーク・歌詞を扱っていた。

修正後は、未変更の代替値に対応する artist／album だけを既存の形式リーダーで読む。この代替値読取のブックマーク解決と同期読取は `BlockingWorkExecutor` 上で行う。原本のタグに同じ文字列があれば保持し、タグが空なら空として記録する。既存の編集値と今回の変更対象を原本の値で上書きしない。永続モデルは変更しない。

| 形式・条件 | 読取と優先順位 |
| --- | --- |
| MP3 の ID3v2 | ID3 リーダーが指定された textFields だけを解釈する。未解決のフィールドがあり、ID3v1 の末尾 `TAG` がある場合だけ AVAsset の commonMetadata を補完に使い、ID3v2 を優先する。AVFoundation は ID3v2 があると ID3v1 の album を合成しないため、従来どおりその値を復元しない。 |
| M4A／MP4／M4V／MOV の iTunes metadata | MP4 リーダーが指定フィールドと対応する sort fallback を読み、その他の payload を飛ばす。通常の無タグファイルでは AVAsset に戻らない。 |
| QuickTime keyed metadata／user-data | `keys` や udta の文字タグをボックスヘッダで検出した場合、commonMetadata の artist／album を読む。iTunes リーダーで得られた値を優先する。 |
| FLAC／WAV／Ogg／Opus | 既存リーダーで artist／album のみを解釈する。FLAC の PICTURE ブロックや Xiph の画像復号、ID3 の画像・歌詞抽出を省く。 |
| AIFF | commonMetadata の artist／album を読む。 |
| WMA／WavPack／Monkey’s Audio／Musepack | 既存の ExtendedAudioSource の情報を使う。今回の高速化対象外。 |
| native リーダーが扱えないタグ | commonMetadata の artist／album に限定して補完する。全 metadata formats の走査を行わない。 |

読み終わった後、要求時の項目 ID・ブックマーク・ファイル名と削除状態を確認する。キャンセルと遅れた結果を破棄し、読取中に編集された値は現在のモデル値から作った draft に従う。呼び出し元は一括更新と加工コピーの書き出しで、両方とも同じ判定を使う。

## 機能・競合の回帰確認

`ImportOverridePlaceholderTests` に以下の確認を追加した。iPhone 17e の全単体テスト実行では、追加した 9 形式×3 条件、7 競合条件、変更対象除外、native reader の対象外 ID3 layout、選択読取が成功した。初回は ID3v1/v2 混在入力の期待値に2件、QuickTime の fallback 検出に3件の失敗があった。混在入力では従来 draft も album が空であることを macOS の同入力でも確認し、従来値との一致を検証する期待に修正した。QuickTime は従来 draft が literal 値を保持して新経路が空にした真の退行で、full box でない meta 配置をヘッダで検出する修正を加えた。修正後の iPhone 17e（iOS 27.0 Simulator／Xcode 27.1 RC）全単体797件・130 suite は54.632秒で成功した。QuickTime と ID3v1/v2 の修正後ケースを含む。macOS の最終全単体804件・129 suite も39.156秒ですべて成功した。

- MP3／M4A／FLAC／WAV／Ogg／Opus／AIFF／M4V／MOV について、原本が文字どおりの代替値・タグなし・保存済みの空値の3条件でコメント更新と再読込を確認する。
- 変更対象の artist を原本の代替値で復元しない。
- ブックマーク解決を意図的に停止し、MainActor から競合する操作を行えることと、ID／ブックマーク／ファイル名の変更・削除・キャンセル後に結果が適用されないことを確認する。
- 読取中に artist または保存済みテキスト編集が変わった場合、現在の値を使う。
- ID3v1 にしか値がない場合は literal artist／album を保持する。ID3v2 の artist と ID3v1 の album が混在する場合は、macOS・iOS とも従来 draft の album が空だった。新経路も空で一致し、ID3v2 の artist を優先する。
- ID3v2.3 unsynchronization は有効なタグだが native reader は対象外とする。AVAsset で読める artist／album を保持する。
- AVAssetExportSession で生成した 4,438 bytes の固定 QuickTime keyed fixture（quicktime-keyed-audio.m4a）を両OSで読み、従来 draft が読む literal artist／album を保持する。QuickTime の meta は ISO full box の version/flags がない場合があるため、ボックスヘッダの判定では両配置を扱う。
- 形式リーダーの限定読取で、タイトル・コメント・アートワーク・歌詞が結果に含まれない。

通常の ffmpeg `-movflags use_metadata_tags` で M4A に `artist`／`album` を付けると、この環境の AVFoundation はそれらを common identifiers に対応付けず、従来の編集画面でも取得できなかった。したがって keyed metadata の回帰テストには、AVAssetExportSession で作った `mdta/com.apple.quicktime.artist` と `mdta/com.apple.quicktime.album` を用いた。

## 500 曲の Release 比較

旧 #65 の `gen-one.sh` で同じ条件の500曲を再生成した。MP3 167・M4A 167・FLAC 166、各30秒、44.1 kHz ステレオのサイン波。タイトル・アーティスト・アルバム・コメント付き。モデルは未編集で `Unknown Artist` と `Unknown Album` を表示する。更新はコメントだけで、ストアはディスク上の SQLite、各曲の保存と progress クロージャを含む。

前後とも今回の作業中コードのコピーを使い、before だけ `LibraryService+StoredMetadata.swift` を HEAD の版に戻した。他の Issue の作業内容とリーダーの実装は同じにして、この呼び出し経路の差を比較する。一時カウンターで AVAsset の全 metadata 読取、各形式リーダー、限定 commonMetadata fallback の回数を数える。各曲のファイルとモデルを毎回作り直し、Release で3回ずつ測定する。

資材: `/private/tmp/smp-issues-74/`。再生成は `python3 tools/generate.py`、snapshot とハーネスの作成は `python3 tools/prepare.py`、ビルドと3回の測定は `zsh tools/benchmark.sh before` および `zsh tools/benchmark.sh after`。生ログは `results/` に保存する。

### 実測結果

前後3回ずつの実行では、各回とも Swift Testing の対象1 test・1 suite が成功した。未選択で0件成功した最初の3ログは測定に含めず `not-selected-before-*.log` に保存した。再現用スクリプトも1 test／1 suiteと新規JSON1件を必須として、0件成功を防ぐ。

| 版 | 1回目 | 2回目 | 3回目 | 中央値 |
| --- | --- | --- | --- | --- |
| 修正前 | 2.522520667 秒 | 2.122585875 秒 | 2.152280250 秒 | 2.152280250 秒 |
| 修正後 | 1.398556958 秒 | 1.397510958 秒 | 1.465908792 秒 | 1.398556958 秒 |

中央値は2.152280250秒から1.398556958秒になり、35.02%短縮した。6回とも更新500件・失敗0件・未処理0件で、500ファイルの新コメントと別 ModelContext からの永続化500件を確認した。`context.save()` と didSave 通知は各回500件。進捗クロージャと曲ごとの保存を含む。

| 読取 | 修正前（各回） | 修正後（各回） |
| --- | --- | --- |
| AVAsset の全metadata（allMetadata） | 500 | 0 |
| 限定 commonMetadata fallback | 対象カウンターなし | 0 |
| ID3 reader | 167 | 167 |
| MP4 reader | 167 | 167 |
| FLAC reader | 166 | 166 |

修正後も原本の代替値を判定する形式リーダーは残る。短縮したのは全metadataと不要な値を読む経路であり、原本読取をなくした結果ではない。曲ごとの保存時間の合計は、修正前0.388528086／0.330664999／0.345315954秒、修正後0.303131141／0.306848666／0.316056503秒だった。

実行時はほかのbuild／test／エンコード／UI操作を停止した専用枠を使った。修正前3回の後に修正後3回を実行した。元ファイルのキャッシュを強制破棄する操作は行っていないため、冷えたキャッシュの比較ではない。

基準 HEAD は `88f559c81a294505c6a5663beb551ad3a3ab58a1`。実行 source は作業中snapshotで、`results/source-sha256-before.json` と `source-sha256-after.json` に各ソース・project・resourceのSHA-256、`binary-sha256.json` に実行binaryを保存した。前後のソース差は `LibraryService+StoredMetadata.swift` とハーネスの版名だけ。計数箇所は `repro/instrumentation.patch` に残した。

after StoredMetadata の SHA-256（計数hookを含む）: `34d0d4c33f9e034e2f3059913af27890e8d28b8b1a3e4dc546e2b584a4b4bb9d`。

再現資材は `repro/generate.py`／`gen-one.sh`、`prepare.py`、`Issue65BulkBenchmarkTests.swift`、`benchmark.sh`、`run_compiled.py`、`summarize.py`。ビルド済みsnapshotの測定は `python3 repro/run_compiled.py before ROOT PACKAGES` と `after`、照合は `python3 repro/summarize.py ROOT`。toolのパスとroot/repository/package引数は `repro/README.md` に記載した。今回の各回JSONと集計は `results/*-Release-placeholders-*.json` と `summary.json`。


## 残る条件

- 実際の画面で `@Query` や一覧を更新するコストは、このサービス経路のベンチマークに含まれない。
- ネットワークや外部ボリュームにあるブックマーク、冷えたファイルシステムキャッシュの性能は未測定。単項目の書込処理に既存の MainActor 上の同期ブックマーク解決が残るため、一括編集全体の I/O が MainActor 外にあるとは扱わない。
- ExtendedAudioSource の元情報読取は今回の高速化対象に含めない。

## 測定中の revision と実行済み検証

基準 HEAD は `88f559c81a294505c6a5663beb551ad3a3ab58a1`。before は今回の作業中 snapshot に HEAD 版の StoredMetadata を使う。after は同 snapshot の専用 reader 経路を使う。通常 checkout の全体 `scripts/lint.sh --quiet` は成功し、baseline は変更していない。before Release build-for-testing は成功した。実行ログは results/build-before.log。軽い parser probe で QuickTime 固定 fixture／ffmpeg keyed metadata は fallback が必要、untagged AAC／通常 iTunes タグ付き AAC は不要と確認した。

修正後 iPhone 全単体の証跡: `.build/IssuesFinalIPhoneUnits.xcresult`、`/private/tmp/smp-issues-ui-validation/final-iphone-units.log`。after Release build-for-testing と before incremental rebuild も成功し、ログは `results/build-after.log` と `results/build-before-incremental.log`。

macOS 全単体の証跡: `/private/tmp/smp-issues-75-76/macos-sort-tests.log`、`.build/Issue75DerivedData/Logs/Test/Test-SimpleMediaPlayer-2026.10.11_12-08-06-+0900.xcresult`。
