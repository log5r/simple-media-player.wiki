# ユニットテスト精査とコードカバレッジ（2026-10-23）

対象コミット: [`269937a`](https://github.com/log5r/simple-media-player/blob/269937a56e0045681806f3da5ce6fd5f857012ec)。macOS と iOS Simulator で、既存ユニットテストをカバレッジ付きで各1回実行した。両方とも全件成功した。アプリとテストのソース、テストプラン、CI、SwiftLintのベースラインは変更していない。

| 実行先 | 成功メソッド数 | 引数展開後の成功ケース数 | 失敗 | スキップ | アプリ本体の行カバレッジ |
| --- | ---: | ---: | ---: | ---: | ---: |
| macOS 27.0.1 / arm64 | 881 | 1,397 | 0 | 0 | 69.53%（24,301/34,949） |
| iOS 27.1 Simulator / iPhone Duo / arm64 | 866 | 1,366 | 0 | 0 | 45.53%（18,063/39,677） |

Xcode 27.1 RC（27A9274）、Apple Swift 6.4、Debug構成を使用した。アプリの言語モードはSwift 6、テストターゲットはSwift 5。実行OSとSDKのバージョンは区別し、macOSの対応下限26.5では実行していない。iPad専用の実行先、実機、Intel Mac、Release構成、UIテストは今回の測定対象外である。

メソッド数は `xcresulttool` の `passedTests`、引数展開後の件数は `devicesAndConfigurations[].passedTests`。静的に存在する定義はSwift Testing 887メソッドとXCTest 2メソッドで、うち207メソッドがパラメーター付き。OS条件によって実行数が異なる。macOSでは206メソッドが722ケース、iOSでは205メソッドが705ケースに展開された。

**カバレッジの集計範囲**

行カバレッジは `xccov` の `SimpleMediaPlayer.app` ターゲットについて、実行行数の合計を実行可能行数の合計で割った値である。ファイルごとの率の単純平均ではない。テストコード、SFBAudioEngine、未実行UIテストのターゲットは除外した。OS別にコンパイルされるコードと母数が違うため、両OSの率を平均・合算していない。

| 領域 | macOS | iOS Simulator |
| --- | ---: | ---: |
| Models | 97.55%（2,234/2,290） | 97.51%（2,233/2,290） |
| Services | 93.65%（11,761/12,559） | 92.67%（11,540/12,453） |
| ViewModels | 94.83%（624/658） | 93.83%（623/664） |
| Support | 81.55%（1,092/1,339） | 39.23%（790/2,014） |
| Settings | 91.33%（432/473） | 64.90%（307/473） |
| Views | 45.84%（7,998/17,446） | 11.19%（2,420/21,617） |
| (root) | 86.96%（160/184） | 90.36%（150/166） |

全体の未実行行は画面コードに集中している。単体テストのホストアプリ起動やViewの直接評価でも行が実行されるため、画面の実行率はUI操作・アクセシビリティの検証率とは一致しない。UIテストはこの測定に含まない。例えばmacOSのEqualizerPanelViewは0/825行、MediaInfoViewは0/786行、BulkMetadataEditViewは0/778行だった。

自前Swiftだけの行率は macOS 69.23%（23,858/34,463）、iOS 44.96%（17,620/39,191）。主集計にはObjective-CのFFmpegブリッジとObjective-C++のピッチ実装も含む。`xccov` に現れないSignalsmithのベンダーヘッダーは主集計に含まれない。OS条件等でレポートに現れないファイルを、0%のファイルと同一視しない。

全ファイルの数値: [macOS CSV](https://raw.githubusercontent.com/wiki/log5r/simple-media-player/audits/unit-tests-2026-10-23/macos-coverage-files.csv)、[iOS CSV](https://raw.githubusercontent.com/wiki/log5r/simple-media-player/audits/unit-tests-2026-10-23/ios-coverage-files.csv)。母集団と未掲載ファイルの一覧: [macOS集計JSON](https://raw.githubusercontent.com/wiki/log5r/simple-media-player/audits/unit-tests-2026-10-23/macos-coverage-summary.json)、[iOS集計JSON](https://raw.githubusercontent.com/wiki/log5r/simple-media-player/audits/unit-tests-2026-10-23/ios-coverage-summary.json)。

**実測で確認した未到達箇所と警告**

| 箇所 | macOS | iOS Simulator | 次に確認する条件 |
| --- | ---: | ---: | --- |
| MusicAnalysisService.swift | 61.14%（258/422） | 61.14%（258/422） | MusicUnderstandingの実解析成功・結果変換・キャンセル伝搬 |
| MusicLibraryAccess.swift | 対象外 | 0.00%（0/56） | Musicライブラリの許可・取得・実アセット連携 |
| MediaInfoInspector.swift | 79.38%（485/611） | 67.27%（411/611） | 未到達の形式・メタデータ表示分岐 |
| MusicLibraryTrackExporter.swift | 82.23%（199/242） | 82.23%（199/242） | 変換フォールバックと稼働中キャンセル |
| AudioFileEncoding.swift | 69.49%（82/118） | 46.15%（24/52） | 未到達の形式とエラー分岐 |

解析サービスでは、[analyzeKey](https://github.com/log5r/simple-media-player/blob/269937a56e0045681806f3da5ce6fd5f857012ec/SimpleMediaPlayer/Services/MusicAnalysisService.swift#L251)（0/21行）、[analyzeRhythm](https://github.com/log5r/simple-media-player/blob/269937a56e0045681806f3da5ce6fd5f857012ec/SimpleMediaPlayer/Services/MusicAnalysisService.swift#L310)（0/22行）、[convert](https://github.com/log5r/simple-media-player/blob/269937a56e0045681806f3da5ce6fd5f857012ec/SimpleMediaPlayer/Services/MusicAnalysisService.swift#L334)（0/32行）がmacOSで未実行。`analyzeWholeSong`も4/20行で、実際の `session.analyze` のクロージャは呼ばれていない。解析結果の統合や世代管理の成功から、実解析セッションの成功を推定できない。

**P2：iOS音声セッション初期化のMainActor実行を見直す。** iOSの実行時警告154件のうち147件は、音声セッションの同期呼び出しによるUI応答停止への警告だった。[PlayerViewModel.init](https://github.com/log5r/simple-media-player/blob/269937a56e0045681806f3da5ce6fd5f857012ec/SimpleMediaPlayer/ViewModels/PlayerViewModel.swift#L225) が、MainActor上で [setCategory / setActive(true)](https://github.com/log5r/simple-media-player/blob/269937a56e0045681806f3da5ce6fd5f857012ec/SimpleMediaPlayer/ViewModels/PlayerViewModel.swift#L627) を呼ぶ。テストでは音声・動画サービスをFakeにしても、この初期化は実AudioSessionへ到達する。通常アプリの起動も同じ経路を通る。初期化を注入可能にし、本番の有効化順序を保った非同期処理と、テスト側のFake化を検討する。実際にMainActorが停止した時間は今回計測していない。

macOSの実行時警告は6件（優先度逆転2件、未配置Viewの環境値参照4件）。iOSの残り7件は優先度逆転3件と同じ環境値警告4件だった。ビルドは成功したが、xcsift集計の警告はmacOS57件、iOS79件。`./scripts/lint.sh --strict --quiet --reporter json` は37件の既存違反で終了コード2になった（アプリ24件、ユニットテスト13件）。strict指定により警告も失敗扱いになる。ベースラインへの追加は行っていない。

**C / Objective-C++ の分岐**

同じmacOSのプロファイルをLLVMで集計すると、行率が高くても分岐率には差があった。

| ファイル | 行カバレッジ | 分岐カバレッジ |
| --- | ---: | ---: |
| PitchShiftAudioUnit.mm | 187/201 = 93.03% | 52/92 = 56.52% |
| FFmpegAudioBridge.m | 256/285 = 89.82% | 107/186 = 57.53% |

自前Swift174ファイルのLLVM分岐欄はすべて `0 0 -` で、この測定ではSwiftの分岐データを得ていない。分岐がないという意味ではない。Signalsmithの `signalsmith-stretch.h` はLLVM上で522/650行（80.31%）、183/275分岐（66.55%）だが、外部実装を含むLLVMのTOTALはアプリ本体の率として使用しない。

**テストの判定条件の精査**

今回の精査で優先したのは、テスト件数の追加よりも、既存テストが狙った処理順序を通るかという点である。以下はコードと実測カバレッジを照合した指摘であり、意図的に実装を壊す mutation test や製品不具合の再現は実施していない。

1. **P2：終了通知の競合順序を固定する。** [終了通知テスト](https://github.com/log5r/simple-media-player/blob/269937a56e0045681806f3da5ce6fd5f857012ec/SimpleMediaPlayerTests/AudioEngineFinishNotificationTests.swift#L47) は `play()` の直後に `seek()`、曲変更、一時停止、エンジンの `suspend()` を呼ぶ。旧通知の生成を待っていないため、[performPlay の入口](https://github.com/log5r/simple-media-player/blob/269937a56e0045681806f3da5ce6fd5f857012ec/SimpleMediaPlayer/Services/AudioEngineService.swift#L519)で旧要求が棄却される順序でも成功する。この順序では、通知適用時の世代チェックに回帰があっても検出できない。通知を保留する仕組みで「旧通知生成→次の操作→旧通知配信」を確定し、各操作後の状態を確認する。

2. **P2：検索結果の逆順完了を最後まで待つ。** [LibraryListProjectionTests](https://github.com/log5r/simple-media-player/blob/269937a56e0045681806f3da5ce6fd5f857012ec/SimpleMediaPlayerTests/LibraryListProjectionTests.swift#L48) と [PlaylistAddCandidateProjectionTests](https://github.com/log5r/simple-media-player/blob/269937a56e0045681806f3da5ce6fd5f857012ec/SimpleMediaPlayerTests/PlaylistAddCandidateProjectionTests.swift#L55) は、旧 continuation を再開して10 ms後に状態を確認する。旧結果を適用するタスクの終了までは待たないため、遅れて適用される回帰を見逃す余地がある。キャンセル・非表示テストにも同形がある。旧 completion の終了を明示的に待ってから、不変であるべき状態を確認する。

3. **P2：実デコーダー・Music書き出しの処理途中キャンセルを追加する。** [拡張形式テスト](https://github.com/log5r/simple-media-player/blob/269937a56e0045681806f3da5ce6fd5f857012ec/SimpleMediaPlayerTests/ExtendedAudioSourceTests.swift#L87) は開始前に自己キャンセルし、[Music書き出しテスト](https://github.com/log5r/simple-media-player/blob/269937a56e0045681806f3da5ce6fd5f857012ec/SimpleMediaPlayerTests/MusicLibraryTrackExporterTests.swift#L95) は開始を確認せずキャンセルする。冒頭チェックだけで成功でき、実デコーダーの終端排出や `AVAssetExportSession.cancelExport()` の検証にはならない。PCM生成後・終端排出中・MP3読み取り中・出力検証中にそれぞれキャンセルし、エラー、部分出力の削除、キャッシュ非公開を確認する。偽デコーダーを使ったキャッシュ層の途中キャンセル検証は既にある。

4. **P2：実書き込み開始後の項目変更・削除を確認する。** [編集可否テスト](https://github.com/log5r/simple-media-player/blob/269937a56e0045681806f3da5ce6fd5f857012ec/SimpleMediaPlayerTests/EmbeddedMetadataEditabilityTests.swift#L75) は、書き込み前の可否確認を保留して項目を変更・削除する。[歌詞保存](https://github.com/log5r/simple-media-player/blob/269937a56e0045681806f3da5ce6fd5f857012ec/SimpleMediaPlayer/Services/LibraryService.swift#L249)と[メタデータ保存](https://github.com/log5r/simple-media-player/blob/269937a56e0045681806f3da5ce6fd5f857012ec/SimpleMediaPlayer/Services/LibraryService.swift#L370)は実書き込み完了後に項目の同一性を再確認せずモデルへ反映するため、この待機中の変更・削除は別に確認する必要がある。実書き込みを保留し、ファイル参照変更または削除後に解放して、別 ModelContext から再取得する。コード上の懸念であり、今回の実行で製品不具合を再現したという意味ではない。開始済みの1件をキャンセル後も保存し終える仕様とは区別する。

5. **P2：ゲートのタイムアウトをテスト失敗にする。** [BookmarkResolutionRecorder](https://github.com/log5r/simple-media-player/blob/269937a56e0045681806f3da5ce6fd5f857012ec/SimpleMediaPlayerTests/LibraryBookmarkTestSupport.swift#L104) は「タイムアウトを失敗にする」というコメントに反し、待機結果を捨てて正常URLを返す。[書き出し準備のキャンセルテスト](https://github.com/log5r/simple-media-player/blob/269937a56e0045681806f3da5ce6fd5f857012ec/SimpleMediaPlayerTests/ExportPlanPreparationTests.swift#L92)は、即時中断の回帰で30秒待っても成功し得る。タイムアウトを明示的な失敗として伝え、期限のない `waitForCalls` にも上限を設ける。

6. **P2：iOS の単体テストを CI で実行する。** [CI](https://github.com/log5r/simple-media-player/blob/269937a56e0045681806f3da5ce6fd5f857012ec/.github/workflows/swift.yml#L67)は iOS Simulator でアプリをビルドするが、単体テストをビルド・実行するのは macOS のみ。iOS限定の `DetailAreaCommandTests`、`CompactLibraryCommandDestinationTests`、`IPhoneShareSheetTests` の計12ケースが通常の CI 検証から抜ける。今回はこの12ケースもすべて成功したことを結果ツリーで確認した。iOS Simulator の `build-for-testing` と単体テスト実行を追加する。カバレッジ有効化も現行の共有スキーム・テストプラン・CIに設定されていない。

その他に、次の検証を補う余地がある。

- [重複取り込みテスト](https://github.com/log5r/simple-media-player/blob/269937a56e0045681806f3da5ce6fd5f857012ec/SimpleMediaPlayerTests/MediaImportDeduplicationTests.swift#L197)は2個のTaskを作るだけで実際の重なりを固定しない。[取り込み中の実再生テスト](https://github.com/log5r/simple-media-player/blob/269937a56e0045681806f3da5ce6fd5f857012ec/SimpleMediaPlayerTests/ExtendedAudioImportPlaybackTests.swift#L39)は256件の取り込みが終わる前に再生されることを要求し、実行速度に依存する。先行処理を保留するゲートで順序を確定する。
- [iOS動画コマンドテスト](https://github.com/log5r/simple-media-player/blob/269937a56e0045681806f3da5ce6fd5f857012ec/SimpleMediaPlayerTests/DetailAreaCommandTests.swift#L18)、[コンパクト表示の補助](https://github.com/log5r/simple-media-player/blob/269937a56e0045681806f3da5ce6fd5f857012ec/SimpleMediaPlayerTests/CompactLibraryCommandDestinationTests.swift#L175)、[時計監視テスト](https://github.com/log5r/simple-media-player/blob/269937a56e0045681806f3da5ce6fd5f857012ec/SimpleMediaPlayerTests/PlaybackClockObservationTests.swift#L166)の固定20回の `Task.yield()` はロード完了を保証しない。期限付きの条件待機または完了通知へ変更する。
- APE/Musepack等の[デコード成功テスト](https://github.com/log5r/simple-media-player/blob/269937a56e0045681806f3da5ce6fd5f857012ec/SimpleMediaPlayerTests/ExtendedAudioSourceTests.swift#L94)は主に長さが正であることを確認する。既知PCMとの比較、周波数・エネルギー・左右チャンネル・末尾の確認を追加すれば、無音化やチャンネル入れ替えを検出できる。
- [Visualizer の観測テスト](https://github.com/log5r/simple-media-player/blob/269937a56e0045681806f3da5ce6fd5f857012ec/SimpleMediaPlayerTests/VisualizationSuppressionTests.swift#L176)は未配置のViewの `body` を評価するため、環境値がデフォルトになる警告がmacOSで4件出た。通常時のObservation検証が空振りという証拠ではないが、Reduce Motion=true／切替とconsumer解除は未検証。実測でも `VisualizerHostView.swift:21` のReduce Motion側クロージャは0/8行、106行のonDisappearは実行0回だった。
- 解析系には `guard #available(macOS 27, iOS 27, *) else { return }` があり、macOS 26.5では主要検証を通らず成功扱いになる。今回の実行OSは27以降のため、この早期returnによる除外はない。古いOSで再測定するときはスキップと成功を区別する。

一方、削除したメタデータを別ModelContextから再読込する検証、Oggの独立CRC検証と原本保持、WMA/WavPackの途中破損とキャッシュ非公開、キャッシュのリース・世代・ロック保持の競合、解析結果の保存競合、変換書き出しの遅延完了と清掃、ピッチの周波数・遅延・クリッピング・短い入力・リセット競合には具体的な検証がある。追加テストは、これらと重複する正常系よりも上記の完了順序と未到達分岐を優先する。

**再計測と成果物**

ユニットテストだけを選択し、並列実行を無効化して計測した。各実行を別の結果バンドルに保存し、失敗時も全ログを残す。以下はリポジトリルートでのmacOS用の再実行例。iOSでは `destination` を対象Simulatorの `platform=iOS Simulator,id=<UDID>` に、`platform` を `ios` に変更する。

```sh
set -o pipefail
command -v xcsift >/dev/null 2>&1 || { echo "xcsift is required." >&2; exit 1; }
export DEVELOPER_DIR=/Applications/Xcode-27.1.0-Release.Candidate.app/Contents/Developer
platform=macos
destination='platform=macOS,arch=arm64'
run_tag="$(date +%Y%m%d-%H%M%S)-$$"
audit_dir=".build/test-audit-${run_tag}"
mkdir -p .build-logs "$audit_dir" || exit "$?"
build_log=".build-logs/coverage-${platform}-${run_tag}.log"
build_status=0
xcodebuild -project SimpleMediaPlayer.xcodeproj -scheme SimpleMediaPlayer \
  -configuration Debug -destination "$destination" \
  -derivedDataPath ".build/coverage-${platform}" \
  -clonedSourcePackagesDirPath .build/SourcePackages \
  -skipPackagePluginValidation -only-testing:SimpleMediaPlayerTests \
  -parallel-testing-enabled NO -enableCodeCoverage YES \
  -resultBundlePath "$audit_dir/$platform.xcresult" \
  CODE_SIGNING_ALLOWED=NO test 2>&1 \
  | tee "$build_log" | xcsift -f toon -w || build_status=$?
printf 'Full build log: %s\n' "$build_log"
if [ "$build_status" -ne 0 ]; then exit "$build_status"; fi
xcrun xccov view --report --json "$audit_dir/$platform.xcresult" \
  > "$audit_dir/$platform-coverage.json" || exit "$?"
xcrun xcresulttool get test-results summary --path "$audit_dir/$platform.xcresult" \
  > "$audit_dir/$platform-tests.json"
```

`-skipPackagePluginValidation` は、既存CIと同様、固定済みSwiftLintプラグインのコードを確認したうえで使用した。

今回のローカル保存先は `.build/test-audit-20261023/`。`macos.xcresult`、`ios.xcresult`、各OSのカバレッジJSON・CSV・集計JSON、テストサマリー・ツリー、LLVM集計、SwiftLint JSONを保存した。全ビルドログは `.build-logs/coverage-macos-20261023-011426-64586.log` と `.build-logs/coverage-ios-20261023-011823-73052.log`。JSONサマリーとCSVはWikiにも添付し、元の結果バンドルと詳細ログはローカルに保持した。

今回の結果は各OS1回の実測であり、負荷を変えた反復・TSan・mutation testの結果ではない。テストを追加する際は、実行行数の増加に加え、狙った処理順序に到達したことと、処理完了後の状態まで判定したことを確認する。
