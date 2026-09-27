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
