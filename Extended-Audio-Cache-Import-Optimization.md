# 拡張音声の取り込み検証とPCMキャッシュ生成

2026-10-03、[Issue #13](https://github.com/log5r/simple-media-player/issues/13) の修正で確認した原因、設計、測定方法を記録する。対象形式はWMA、WavPack、Monkey's Audio、Musepack。変更前のソースは `90557a1f14fbf269ebbee1a0100b620d4737afd8`。修正コミットは [4494b07](https://github.com/log5r/simple-media-player/commit/4494b07b97f48e7fcfc2a2ac457c20a18b8f704f)。

## 取り込み時の書き込み

変更前は、取り込みの妥当性確認で `ExtendedAudioSource.readableURL` を呼び、全音声をCAFへ書いていた。キャッシュ容量を超える一括取り込みでは、初期に取り込んだ曲のCAFが後続の取り込みで削除され、初回再生で同じPCMをもう一度書く。44.1 kHz・ステレオ・32 bitの4分音声は1曲約80.7 MiB、3000曲で約236.6 GiBという計算になるが、この規模の実ファイル書き込みは測定していない。

修正後は、取り込み用の `validate` が全音声をデコードしてサンプルを破棄する。出力形式ごとに必要時にヘッダーだけのCAFを作成して付加サイズを測り、その値を再利用する。PCMサンプルはこの測定にも書かない。再生、音量正規化、音楽解析、変換書き出しだけが、必要になった時点で `readableURL` からCAFを生成する。原本のコピー、タグの取得、ライブラリ登録、元ファイル書き出しは従来の保存先を使う。全音声の検証を残すため、デコードのCPU時間は引き続き必要となる。

## 終端までの検証

取り込み用の破棄処理とCAF書き込みは、同じデコーダー初期化とフレーム検証を使う。SFBAudioEngineでは、出力バッファの確保、累積サイズ上限に加え、既知の宣言フレーム数と実際の出力フレーム数が一致することを確認する。採用したWavPackデコーダーは `WavpackUnpackSamples` が0を返すと終端として扱うため、先頭が読めただけの短い破損入力を成功としないためにフレーム数の比較が必要となる。

WMAはFFmpegBuild 3.6.0に含まれるFFmpeg n8.1.3を使う。通常パケットの出力を処理した後、NULLパケットを送り、`avcodec_receive_frame` が `AVERROR_EOF` を返すまで排出する。終端で初めて届くフレームも通常フレームと同じ初期化と検証を通す。途中の出力があっても、終端のデコーダーエラー、キャンセル、容量超過があれば成功にしない。契約は採用版の [avcodec.h](https://github.com/FFmpeg/FFmpeg/blob/n8.1.3/libavcodec/avcodec.h) と同梱ヘッダーを確認した。

## 4 GiB境界の検証

PCMを書かない検証へ分離すると、音声サンプルだけが4 GiB以内でもCAFのヘッダーを加えた全体が4 GiBを超える境界が生じる。これを放置すると、取り込みは成功し、初回再生のキャッシュ生成で容量超過になる。

検証とキャッシュ生成は、同じ出力形式のヘッダーサイズを測る共通処理を使い、PCMの累積サイズにこの付加サイズを含めて判定する。CAFのヘッダーサイズを固定値にせず、`AVAudioFile` でヘッダーだけのファイルを作って実測する。結果は形式ごとに再利用し、一時ファイルは削除する。取り込み時にはPCMキャッシュも音声サンプルのファイル出力も作らないが、この最初のヘッダー測定には少量のディスク書き込みがある。

## キャッシュの排他範囲と削除

変更前のキャッシュロックは全ファイルで共通であり、情報読み取り、全デコード、CAF書き込み、公開、容量調整を通して保持されていた。そのため、別の曲のキャッシュが完成済みでも、取り込み中のデコードの終了を待つ。

修正後は、保存先URLごとに要求状態を持ち、同じ原本への要求だけが実行中の変換を待つ。全デコードと一時CAF書き込みではロックを保持しない。キャッシュ確認、完成CAFの公開、容量調整だけを排他区間で行う。同じ保存先の待機中も、呼び出し元のキャンセルを確認する。容量調整は完成CAFだけを対象にし、並行生成中の一時CAFを削除しない。

公開時には、要求が無効化されていないことと、原本のパス・サイズ・更新日時から算出した識別情報が変わっていないことを再確認する。項目削除では原本を消す前に要求を無効化し、その後のキャッシュ削除を別タスクで行う。キャンセル要求だけで遅延結果を防ぐ設計にはしていない。再生準備では従来の読み込み世代と要求ID、解析では世代IDも確認する。

## 容量超過バッチの比較

実デコーダーとアプリの処理を抽出してコンパイルし、WMA、WavPack、APE、Musepackを25件ずつ、合計100件処理した。WMA/WavPackは既存の1秒テスト音源、APEは0.3秒のテスト音源、Musepackは既存WAVから生成する。異なるパスにコピーし、キャッシュキーの一致で処理が省略されないようにする。

測定用コピーだけキャッシュ全体の上限を512 KiBへ縮小し、保存先を一時ディレクトリへ変更した。変更前のCAF合計は約11.4 MiBで、容量を約23倍超える。製品の上限は1件4 GiB、全体8 GiBのまま。変更前と変更後を交互に3回実行し、中央値を比較する。準備用コピー、Musepack生成、メタデータの集約、データベース登録は計測に含めない。

| 取り込み時の検証100件 | 変更前 | 変更後 |
| --- | ---: | ---: |
| CAFの論理書き込み量 | 11,986,900 B | 0 B |
| プロセスのディスク書き込みカウンター増分 | 12,185,600 B | 12,288 B |
| 検証終了時に残るキャッシュ | 479,476 B | 0 B |
| 経過時間の中央値 | 0.300 s | 0.142 s |
| CPU時間の中央値（user + system） | 0.225 s | 0.138 s |

変更後の12,288 Bの書き込みは、このバッチで使う出力形式のヘッダーだけを測定した分である。PCM書き込みと完成キャッシュはともに0 B。

容量超過で変更前の最初の曲が退避済みとなるため、その曲の再生準備も別に計測した。両方とも176,128 BのCAFを新しく生成し、43,008フレームを読み取れた。準備時間の中央値は変更前1.67 ms、変更後3.55 ms。取り込み後の再生準備は、変更前も変更後もデコードが必要となる条件である。

測定はApple SiliconのmacOS 27で実行した。経過時間にはOSの背景負荷も含む。この測定では、3000曲のアプリ全体の取り込み時間、8 GiBを超える実キャッシュ、実機のフラッシュ書き込み量や電池消費は確認していない。プロセスカウンターはmacOSの `proc_pid_rusage` の `ri_diskio_byteswritten` であり、SSD内部の書き込み量ではない。

再現用スクリプトはアプリリポジトリの `scripts/benchmark-extended-audio-cache.sh` と `scripts/ExtendedAudioCacheBenchmark.swift`。macOS Debugビルド後に次のコマンドを実行する。詳細結果と測定対象ソースのハッシュは、このWikiの `benchmarks/extended-audio-cache-2026-10-03/` に保存する。

```sh
bash scripts/benchmark-extended-audio-cache.sh 90557a1f14fbf269ebbee1a0100b620d4737afd8
```

## 機能・競合の確認

- 拡張形式の取り込みでPCMキャッシュを作らず、元ファイル書き出しとタグ取得を維持する。
- デコードを意図的に保留した曲Aがある間に、完成済みの別曲Bを読み出せることを、保留の解除前の完了で確認する。
- 同じ保存先の同時要求を1回の変換へ集約し、待機側のキャンセル、変換失敗後の再試行、項目削除後の遅延完了を確認する。
- キャッシュ容量を小さくした試験で、完成結果の容量調整と並行作成中の一時CAFの保持を確認する。
- 短尺WMA、破損・切り詰めた入力、キャンセル、終端で失敗するデコーダー、1件の上限を超える入力を確認する。

Xcode 27で次のテストが成功した。macOSは全単体テスト、iOSシミュレーターは変更に関連する4スイートを対象にした。

| 実行先 | 結果 |
| --- | --- |
| macOS 27 | 441テスト、70スイート成功 |
| iPhone 18 Pro / iOS 27 Simulator | 29テスト、4スイート成功 |
| iPad Pro 11インチ（M5）/ iOS 27 Simulator | 29テスト、4スイート成功 |
| SwiftLint 0.65.1 | 新規違反なし、既存の警告43件 |

単体テストの再実行は、macOSでは `-only-testing:SimpleMediaPlayerTests`、iOS Simulatorでは次の4スイートを指定する。`ExtendedAudioValidationTests` には、実際のCAFサイズと同じ上限では成功し、1 B小さい上限では検証と変換の両方が失敗する試験を含む。

```sh
xcodebuild -project SimpleMediaPlayer.xcodeproj -scheme SimpleMediaPlayer \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro,OS=27.0' \
  -parallel-testing-enabled NO \
  -only-testing:SimpleMediaPlayerTests/ExtendedAudioSourceTests \
  -only-testing:SimpleMediaPlayerTests/ExtendedAudioValidationTests \
  -only-testing:SimpleMediaPlayerTests/ExtendedAudioCacheTests \
  -only-testing:SimpleMediaPlayerTests/ExtendedAudioImportPlaybackTests test
```

iPadは実行先を `iPad Pro 11-inch (M5)` に置き換える。同じ最終ビルドを使う場合は `test-without-building` で実行する。

3環境すべてで、256個の異なるWavPackファイルを実際に `LibraryService` へ取り込みながら、別のキャッシュ済みWMAを `AudioEngineService` で再生する試験も成功した。`LibraryService.isImporting` がtrueの間に、音声エンジンの解析用フレームを受信し、再生時間が進むことを確認する。これにより、キャッシュURLの取得だけで応答性を確認したとはしていない。

iPhone/iPad実機の音切れ、電池消費は未検証。シミュレーターの結果は実機の音声出力品質を保証しない。
