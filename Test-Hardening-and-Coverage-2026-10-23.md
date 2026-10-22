# テスト強化とカバレッジ再計測（2026-10-23）

指摘した競合・キャンセルのテストを強化し、iOS Simulatorの単体テストをCIへ追加した。修正後の全単体テストはmacOSとiOS Simulatorの両方で成功した。追加したPCM比較テストでWavPackのキャッシュ生成時の不具合も再現できたため、併せて修正した。

ローカル測定のソースは [`9a884ef`](https://github.com/log5r/simple-media-player/commit/9a884ef2ba45c85582b0e199bad9824ca2c086f4) としてコミットし、[PR #107](https://github.com/log5r/simple-media-player/pull/107)へpushした。比較元は [`269937a`](https://github.com/log5r/simple-media-player/commit/269937a56e0045681806f3da5ce6fd5f857012ec)。測定時の変更ファイルとSHA-256は[ソース一覧](https://raw.githubusercontent.com/wiki/log5r/simple-media-player/audits/test-hardening-2026-10-23/source-manifest.json)に記録した。後続の [`2af4f88`](https://github.com/log5r/simple-media-player/commit/2af4f888747590b3ed153801c1fcf8002ac38b55) はCI設定だけの修正で、アプリとテストのコードは変わっていない。iOSではローカルでもCIと同じ `build-for-testing` → `test-without-building` を実行した。

| 実行先 | 変更前の成功ケース | 変更後の成功ケース | 失敗／スキップ | アプリ行カバレッジ（変更前 → 変更後） |
| --- | ---: | ---: | --- | --- |
| macOS 27.0.1 / arm64 | 1,397 | 1,493 | 0 / 0 | 69.53% → **70.09%**（24,694/35,230行） |
| iOS 27.1 Simulator / iPhone Duo / arm64 | 1,366 | 1,469 | 0 / 0 | 45.53% → **46.55%**（18,608/39,970行） |

Xcode 27.1 RC（27A9274）、Apple Swift 6.4、Debug構成を使用した。アプリはSwift 6、テストはSwift 5の言語モード。ケース数は引数展開後の件数で、テストメソッド数はmacOS 914、iOS 902。各OS1回の最終実行結果であり、反復負荷試験の結果ではない。

**修正内容と対応する検証**

| 対象 | 変更と検証 |
| --- | --- |
| 再生終了通知・検索の逆順完了 | 通知生成と配信を分離して保留し、曲切替・seek・pause/resume・stop・suspend後に旧通知を配信する。検索は旧要求の結果適用タスクが終了してから状態を判定する。`AudioEngineFinishNotificationTests`、`LibraryListProjectionTests`、`PlaylistAddCandidateProjectionTests`。 |
| 書き込み中の項目変更・削除 | lyrics／メタデータの実書き込み完了後にも項目とファイル参照を再確認する。ファイルの途中まで実際に書いてから処理を止め、削除・名前変更・bookmark変更後の結果を拒否し、別の `ModelContext` から値を確認する。`MetadataWriteInvalidationTests` の8ケース。 |
| タイムアウト・取り込み競合 | 待機の期限切れを失敗にし、重複取り込みや取り込み中の再生はゲートで重なりを固定する。動画ロードや時計観測の固定yield回数を完了待機へ置き換える。`BookmarkResolutionRecorderTests`、`ExportPlanPreparationTests`、`MediaImportDeduplicationTests`、`ExtendedAudioImportPlaybackTests`など。 |
| 実デコーダー | WV/APEの全PCMフレーム、MPC/WMAの左右の周波数・振幅・末尾を確認する。PCM生成後・デコーダー終端排出・リサンプラー終端排出・完了直前でキャンセルし、部分出力の削除とキャッシュ非公開を確認する。短いWMAが終端排出で初めてPCMを返す経路も検査する。`ExtendedAudioSignalTests` と `ExtendedAudioDecodeCancellationTests` の22ケース。 |
| Music書き出し | 実 `AVAssetExportSession` のAAC変換成功、exporting中のキャンセル、MP3パケット書き込み後、出力検証中のキャンセルを確認する。`MusicLibraryTrackExporterLifecycleTests`。 |
| iOS音声セッション | カテゴリー設定を専用キューへ移し、有効化は非同期APIを使う。準備中のpause・stop・clear・曲切替を世代で照合し、失敗後の再試行も扱う。準備中のボタン・メニュー・アクセシビリティラベルも一時停止操作に揃える。注入したセッションでMainActorの進行と再生開始順、操作可否のObservationを確認する。`PlaybackAudioSessionTests`。 |
| 可視化の表示・解除 | 実ウィンドウへViewを配置し、Reduce Motionの値を注入して初期値・往復切替・非表示／再表示・host解除後のconsumer停止を確認する。`VisualizerHostLifecycleTests`。OS設定画面を操作する試験ではない。 |
| 未到達だった分岐 | SDKのCodable解析結果から本番の変換処理を直接検査する。Musicの許可状態の分岐と、音声エンコーダーの未対応形式・プロセス失敗も追加する。`MusicAnalysisConversionTests`、`MusicLibraryAccessTests`、`AudioFileEncodingTests`。 |

メタデータ保存の回帰検出力は、書き込み後の2か所の検証だけを一時的に外して確認した。項目変更・削除の6ケースはすべて失敗し、開始済みの書き込みをキャンセル後も完了する仕様の2ケースは成功した。元ファイルとの `cmp` で復元を確認した後、上記の全単体テストを実行した。負例の結果はローカルの `/private/tmp/SimpleMediaPlayer-metadata-invalidation-negative-20261023-0300.xcresult` に保存してある。

**PCM不具合とテスト入力の切り分け**

WavPackでは、採用版SFBAudioEngine 0.14.0の[SFBWavPackDecoder](https://github.com/sbooth/SFBAudioEngine/blob/7dea577e74723a182189687ab84d962c4607c3d5/Sources/CSFBAudioEngine/Decoders/SFBWavPackDecoder.m)が、16-bitのサンプルを32-bit整数格納の上位側に配置して返していた。この形式を直接 `AVAudioFile(settings:)` へ渡すとpacked Int16として再構成され、キャッシュのサンプル値が壊れた。修正では同じサンプルレートの非インターリーブFloat32へ変換してからCAFを書き、キャッシュキーの版も更新した。合成入力の44,137フレーム・両チャンネルを期待PCMと比較するテストが修正前に失敗し、修正後に成功した。

テスト用の圧縮データ生成にも問題があった。APEは実行時エンコード中に外部エンコーダーがクラッシュしたため、既存の固定APEとFFmpegで独立にデコードした参照WAVを使う。MPCは並行生成した入力の一部が異常な波形になり、その異常は外部FFmpegのデコードにも現れた。FFmpegの44,928フレームをprimingの481フレームだけずらすと、アプリの44,137フレームと最大約3.3×10⁻⁵の差で一致したため、アプリのPCM変換に起因する異常ではなかった。内部エンコーダーの原因までは確定していない。新旧のMPCテストを検証済みの固定合成データへ揃え、実行時エンコードへの依存をなくした。

WMAの周波数検査は、圧縮波形に影響されるゼロ交差推定から、分数周期を補間する自己相関へ変更した。期待値との差は2 Hz以内とし、振幅も確認する。末尾は符号化による減衰があるため、元の合成波形の振幅を仮定せず、独立デコードした参照WAVと比較する。参照ファイルの作成手順・ツール版・ハッシュは `SimpleMediaPlayerTests/Fixtures/README.md` に記録した。

**カバレッジの集計範囲**

`xccov` の `SimpleMediaPlayer.app` ターゲットの実行行数の合計を、実行可能行数の合計で割った。テスト、依存ライブラリ、UIテストは含めない。OSごとの母数が異なるため率を合算・平均しない。ファイル分割と実装変更で母数も変わっており、行率はUI操作やアクセシビリティの検証率を表さない。

| 領域 | macOS（変更前 → 変更後） | iOS Simulator（変更前 → 変更後） |
| --- | ---: | ---: |
| Models | 97.55% → 97.56%（2,236/2,292） | 97.51% → 97.51%（2,235/2,292） |
| Services | 93.65% → 94.41%（12,064/12,778） | 92.67% → 93.62%（11,880/12,690） |
| ViewModels | 94.83% → 96.44%（705/731） | 93.83% → 96.44%（705/731） |
| Support | 81.55% → 81.55%（1,092/1,339） | 39.23% → 39.23%（790/2,014） |
| Settings | 91.33% → 91.33%（432/473） | 64.90% → 64.90%（307/473） |
| Views | 45.84% → 45.92%（8,005/17,433） | 11.19% → 11.76%（2,541/21,604） |
| (root) | 86.96% → 86.96%（160/184） | 90.36% → 90.36%（150/166） |

重点箇所では `MusicLibraryTrackExporter.swift` が両OSで95.25%、`MusicAnalysisService.swift` が75.36%となった。iOSの `MusicLibraryAccess.swift` は31.67%で、許可状態の分岐を確認しても、実ライブラリへのアクセスまで検証したことにはならない。

全ファイルの値は[macOS CSV](https://raw.githubusercontent.com/wiki/log5r/simple-media-player/audits/test-hardening-2026-10-23/macos-coverage-files.csv)と[iOS CSV](https://raw.githubusercontent.com/wiki/log5r/simple-media-player/audits/test-hardening-2026-10-23/ios-coverage-files.csv)、集計範囲と未掲載ファイルは[macOS集計JSON](https://raw.githubusercontent.com/wiki/log5r/simple-media-player/audits/test-hardening-2026-10-23/macos-coverage-summary.json)と[iOS集計JSON](https://raw.githubusercontent.com/wiki/log5r/simple-media-player/audits/test-hardening-2026-10-23/ios-coverage-summary.json)を参照。

macOSの同じ最終実行について、LLVMでC／Objective-C++の分岐も再集計した。`FFmpegAudioBridge.m` は107/186（57.53%）から123/200（61.50%）、`PitchShiftAudioUnit.mm` は52/92（56.52%）から52/92（56.52%）だった。前者は分母も増えている。これはSwiftの分岐率を示す値ではない。[分岐集計JSON](https://raw.githubusercontent.com/wiki/log5r/simple-media-player/audits/test-hardening-2026-10-23/branch-coverage-summary.json)と、ローカルの `branch-audit/` に手順を保存した。最終実行のプロファイルと、変更のないC／Objective-C++のオブジェクトを使ったが、プロファイルにbinary IDがないためUUID照合は行えていない。

**音量測定テストのCI待機条件**

初回CIでは `measurementDoesNotBlockPlaybackControlQueue` が5秒でタイムアウトした。以前のテストは測定開始とキャンセル完了の待機が同じメッセージであり、保存済み結果だけではどちらの待機かを確定できない。そこで、測定開始の待機（30秒）と制御キュー応答の待機（1秒）を分離し、各段階を失敗メッセージへ含めた。スタブ自身の非常停止期限（60秒）はテスト側の待機期限より長くし、途中の自動終了を応答性の成功と誤認しないようにした。完了・失敗・解放のテストと共通fixtureは別ファイルに分け、lintのベースラインは追加していない。

測定を制御キューへ同期実行する一時変更では、setup応答の検査が1.003秒で失敗した。変更を復元した後はmacOSとiOS 27.1の対象スイートがそれぞれ11メソッドすべて成功した。負例ログは `.build-logs/loudness-negative-mutation-20261023-034342-81534.log`、正常系は `.build-logs/loudness-restored-macos-20261023-034539-83184.log` と `.build-logs/ios27.1-loudness-final-20261023-034545-83427.log`。これらのテスト改善とiOS 27.1へのCI固定は [`4ab8a78`](https://github.com/log5r/simple-media-player/commit/4ab8a7844ea8c698d3af9eaf1aea19dd874a99b9) に含まれる。上記のカバレッジ表は、その前のローカル全件実行の測定値である。

**CI・lint・実行時警告**

[GitHub Actions #201](https://github.com/log5r/simple-media-player/actions/runs/39834345972) は先頭コミット `4ab8a78` で全体が成功した。macOSの914メソッド、iOS 27.1 / iPhone Duoの902メソッドが成功し、引数展開後はmacOS 1,493ケース、iOS 1,469ケースで、失敗・スキップはいずれも0だった。SwiftLint、カバレッジ出力、結果バンドルのアップロードも成功した。PR実行ではarm64を検証し、定期実行だけで使うx86_64ビルドと失敗時専用の診断スイートは仕様どおりスキップされた。[CI集計JSON](https://raw.githubusercontent.com/wiki/log5r/simple-media-player/audits/test-hardening-2026-10-23/ci-run-201-summary.json)にも実行環境と件数を保存した。成果物 `ci-logs-coverage-test-results`（ID `12452825142`）は14日間保存される。

CIのログではXcode 27.1 / 27A9275、iOS Simulator SDK 27.1、iOS 27.1ランタイムのbuild `24A94232` と対応端末 `iPhone Duo` を確認した。アプリ名は `Xcode_27.1_Release_Candidate.app` だが、ビルド番号は[Appleの正式リリース](https://developer.apple.com/news/releases/?id=10152026a)と同じである。ランタイムは導入・端末選択後に明示的に起動し、その成功をテスト実行の条件にした。iOSのテスト本体は76.457秒だった一方、ステップ全体は約12分かかっており、本体時間とステップ全体に差がある。この時間差の原因は未確定である。


CIはXcode 27.1正式版のビルド27A9275とiOS 27.1 SDKを明示して選択する。`xcsift` は[公式リリース1.5.2](https://github.com/ldomaradzki/xcsift/releases/tag/v1.5.2)のmacOS arm64バイナリを一時ディレクトリへ導入し、固定SHA-256とバージョンを確認してからビルドする。iOS 27.1ランタイムが未導入なら `xcodebuild -downloadPlatform iOS -buildVersion 27.1 -architectureVariant arm64` で導入する。そのランタイムが対応するiPhoneの型から端末を作成し、起動完了を待ってテストする。iOS 27.0は代用しない。ランタイム選択の5件のPythonテストもCIで実行する。macOSとiOSは別のDerivedDataを使う。全 `xcodebuild` は `scripts/ci-xcodebuild.sh` 経由で、`pipefail`、実行ごとに異なる全ログ、`xcsift -f toon -w` を適用する。CIでは結果バンドル・ログ・カバレッジを成果物として保存する。`include-hidden-files: true` を指定し、明示した `.build-logs/` 配下も保存する。ラッパーはビルド失敗と整形処理の失敗の両方を終了コードへ反映することも確認した。

`./scripts/lint.sh --strict --quiet --reporter json` は0件で成功した。以前の37件を含めて解消し、ベースラインは変更していない。長い型やファイルは既存の責務に沿って分割した。SwiftLintとは別に、非推奨APIやSwift 5のテストに対するConcurrency診断などのビルド警告が残る。警告の件数は増分ビルドで変わるため、変更前との削減率比較には使わない。

ローカル全件測定の実行時警告はmacOS 6→2件、iOS 154→3件だった。残ったものは優先度の異なるスレッド間の待機に関する警告であり、今回解消したとは扱わない。未配置Viewの環境値参照警告と、以前iOSで147件あった同期音声セッション呼び出しの警告は、最終実行では0件だった。

CI #201の実行時警告はmacOS 31件、iOS 3件で、ローカル測定と件数は異なる。全件成功は、優先度逆転の警告が解消されたことを意味しない。

**再現・保存先と未検証範囲**

ローカルの `.build/test-hardening-20261023/` に`macos-final.xcresult` と `ios-final.xcresult`、カバレッジJSON・CSV・集計JSON、テストサマリー・ツリー、lint結果、ソース一覧を保存した。ビルドログは次の3ファイル。

- `.build-logs/hardening-coverage-macos-verified-20261023-024210-41999.log`
- `.build-logs/hardening-ios-verified-build-for-testing-20261023-024220-42275.log`
- `.build-logs/hardening-coverage-ios-verified-20261023-024407-43220.log`

再実行時は `.github/workflows/swift.yml` のビルド・テスト手順を使い、結果バンドルには新しいパスを指定する。対象は `SimpleMediaPlayerTests` のみ、`-parallel-testing-enabled NO -enableCodeCoverage YES CODE_SIGNING_ALLOWED=NO`。前者はXcodeのワーカー並列実行の指定であり、Swift Testing内の全ケースを逐次実行にする意味ではない。

実 `MusicUnderstandingSession.analyze` の成功・キャンセル伝搬、OSのMusic許可ダイアログと実ライブラリ・保護アセット、実端末での音声セッション応答時間、OS設定からのReduce Motion変更は未検証。最低対応macOS 26.5、iPad専用Simulator、実機、Intel Mac、Release構成、UIテストも今回の対象外である。
