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
