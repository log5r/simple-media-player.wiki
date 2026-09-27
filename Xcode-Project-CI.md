# Xcode プロジェクトの CI

検証日: 2026年9月27日

## 原因

このリポジトリには `Package.swift` がなく、ビルド対象は `SimpleMediaPlayer.xcodeproj` である。GitHub Actions の Swift Package 向けテンプレートにある `swift build` と `swift test` は、リポジトリ直下で実行すると `Could not find Package.swift` で失敗する。

## CI の構成

`.github/workflows/swift.yml` は、Xcode 27 と macOS 27／iOS 27 SDK を持つ GitHub Actions の [`xcode-27` ランナー](https://github.com/actions/runner-images/blob/main/images/macos/xcode-27-arm64-Readme.md)を指定する。`macos-latest` は Xcode 27 を保証しない。共有の `SimpleMediaPlayer` スキームを使い、`xcodebuild` で macOS と iOS Simulator 向けにビルドする。

テストは `-only-testing:SimpleMediaPlayerTests` を指定し、macOS の単体テストだけを実行する。スキームのテストプランには UI テストも含まれるため、この指定がないと UI テストまで実行される。SwiftLint は `scripts/lint.sh` を実行する。Xcode のビルド時にも SwiftLint プラグインが動く。

CI の `-skipPackagePluginValidation` は、初回実行時に SwiftLint のビルドツールプラグインの信頼確認で止まらないようにするための指定。`-clonedSourcePackagesDirPath .build/SourcePackages` は、ビルドと `scripts/lint.sh` で同じ SwiftLint バイナリを使うために指定する。署名のない CI ビルドには `CODE_SIGNING_ALLOWED=NO` を使う。

## 検証

Xcode 27.0（27A266a）、macOS 27.0 で、ワークフローと同じ `xcodebuild` コマンドによる macOS ビルド、iOS Simulator ビルド、macOS 単体テストが成功した。`scripts/lint.sh` も終了コード 0 で完了した。既存の lint 警告は残っている。GitHub Actions 上での実行結果は別途確認する。

## 単体テストの終了コード 65 の調査

[2026年9月27日の実行](https://github.com/log5r/simple-media-player/actions/runs/36285552048/job/108525531355)では、macOS と iOS Simulator のビルドが成功した後、macOS 単体テストが失敗して終了コード 65 となった。対象コミットは `64540f55605c1f00acf69755685e04221cd8b1e8`。ログ上の失敗は、引数別のケースを含めて `LazyLyricsLoadingTests` が 5 件、`AudioLoudnessNormalizationTests` が 15 件だった。

歌詞の失敗は約 3 秒、音量正規化の失敗は約 5.5〜5.8 秒に集中している。コードの待機期限はそれぞれ 3 秒と 5 秒であり、音量測定のテスト用処理は `Task.detached` 内で `NSCondition.wait` を使う。並列実行時のスレッド占有によるタイムアウトが候補だが、この実行では assertion の詳細と `.xcresult` artifact が残っていないため、原因は未確定である。

### 追加した診断設定と確認手順

2026年9月27日に、次の診断設定をローカルのワークフローへ追加した。GitHub Actions 上での動作確認は反映後に行う。

- 全体実行を `AllUnitTests.xcresult` に保存する。
- 全体実行が失敗した場合、上記 2 スイートを別々のステップで実行し、スイート名の `.xcresult` に保存する。一方が失敗しても他方を実行する。
- 再実行が成功しても、全体実行の失敗は維持する。スイート内の並列実行設定は変更しない。
- 結果を Actions の概要に表示し、生成済みの結果バンドルを `macOS-test-results` artifact として 14 日間保存する。

次回の失敗時は artifact をダウンロードし、Xcode で各 `.xcresult` を開いて、失敗行、assertion、所要時間を比較する。単独実行だけが成功する場合は、スイート間の競合や実行負荷を調べる。単独実行でも失敗する場合は、スイート内の並列実行や実装上の不具合も候補になる。いずれも単独実行の成否だけで原因を断定しない。

今回の設定変更では YAML の構文、全シェルブロックの `bash -n`、失敗時の実行条件、`git diff --check` を確認した。SwiftLint は終了コード 0（既存の警告 34 件、重大な違反 0 件）。Swift コードとビルド設定は変更しておらず、アプリのビルドとテストの再実行は省略した。

### 結果バンドルによるタイムアウトの確認

[後続の CI 実行](https://github.com/log5r/simple-media-player/actions/runs/36290748492/job/108540224006)（コミット `2e2b2c37a58e7c14ef17e666c7197e6538d3e93c`）では、artifact 内の 3 個の `.xcresult` を取得し、Xcode 27 の `xcresulttool get test-results summary --path <bundle>` で失敗内容を確認した。引数別の実行ケース数で比較すると、全体実行は 402 件中 26 件失敗、歌詞スイートの単独実行は 11 件すべて成功、音量正規化スイートの単独実行は 21 件中 7 件失敗だった。

全体実行の失敗は、歌詞 5 件と音量正規化 21 件である。歌詞は `waitForReads` の 3 秒待機後に `Expectation failed: await probe.readCount >= count`、音量正規化は `waitFor` の 5 秒待機で `Timed out waiting for the controlled loudness measurement.` と `.timeout` が記録されている。音量正規化の単独実行での 7 件も同じ待機タイムアウトだった。これにより直接の失敗理由は確認できた。

根本原因の有力候補は、音量測定のテスト用処理による Swift Concurrency のスレッド占有である。`Task.detached` から呼ばれる `ControlledLoudnessMeasurement.measure()` は `NSCondition.wait` で待機し、その解除にはテスト側の非同期処理が進む必要がある。スイート単独でも内部のテストは並列実行されるため、今回の単独実行は直列実行の検証にはならない。Swift の[実装者による説明](https://forums.swift.org/t/concurrency-blocking-a-detached-task/52870)でも、detached task は共有の協調スレッドプールを使い、別の処理による解除を待つブロッキングに注意が必要とされている。

ただし、今回の結果だけではスレッド枯渇まで確定しない。次の検証は音量正規化スイートの直列化、またはテスト用の同期ブロッキングを非同期の待機に変更したうえで、単独実行と全体実行を比較する。歌詞テストの失敗が音量テストによる二次的な影響かどうかも、その全体実行で確認する。

### 音量正規化テストの直列化

`AudioLoudnessNormalizationTests` に `@Suite(.serialized)` を追加した。同期的に待機する測定スタブを複数のテストから同時に動かさないための変更である。この指定は引数別ケースにも適用される。他スイートとの並列実行、アプリの音量測定処理、待機期限は変更していない。指定の適用範囲は [Swift Testing の公式資料](https://developer.apple.com/documentation/testing/parallelization)で確認した。

ローカルの Xcode 27.0（27A266a）では、音量正規化スイート単独の 21 ケースと、macOS 単体テスト全体の 402 ケースがすべて成功した。iOS Simulator 向けの `build-for-testing` も成功し、SwiftLint は既存の警告 34 件、重大な違反 0 件、`git diff --check` は問題なしだった。ベースラインは変更していない。

この結果はローカルでの検証であり、CI 環境でのタイムアウト解消は変更反映後に確認する。CI の `.xcresult` 保存と失敗時のスイート単独実行は引き続き利用できる。直列化後も CI で失敗する場合は、保存された結果を確認し、同期ブロッキングを避ける待機方式への変更を検討する。
