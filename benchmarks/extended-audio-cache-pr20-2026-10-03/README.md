# 2026-10-03 PR #20レビュー修正後の拡張音声キャッシュ測定

`results.jsonl` はWMA・WavPack・APE・Musepackを25件ずつ処理した3組の実測値。`before/` と `after/` は実際にコンパイルしたアプリ処理のスナップショットで、全体容量だけ512 KiBへ縮小し、キャッシュ保存先だけ測定用ディレクトリへ差し替えている。製品の上限は全体8 GiBのまま。

変更前は `90557a1f14fbf269ebbee1a0100b620d4737afd8` の取り込み時にCAFを生成する処理、変更後はPR #20の読み取り用ハンドル・一時CAF回収・ロック分離を含む処理を測定した。変更後のアプリコミットは `ba9b596422371fc44a42330f7df3f2a4e39e4aeb`。取り込み検証がPCMキャッシュを書かないことと、最初の曲の再生準備で同じフレーム数を読み取れることを確認する。

アプリリポジトリをmacOS Debugでビルドし、`scripts/benchmark-extended-audio-cache.sh` を実行する。`DERIVED_DATA_DIRECTORY` でビルド出力、`BENCHMARK_DIRECTORY` で測定出力の保存先を指定できる。テスト音声は同リポジトリの `SimpleMediaPlayerTests/Fixtures/` にある。ここに保存したスクリプトは記録用であり、Wiki単独から実行する構成ではない。

アプリ処理は `swiftc -O -swift-version 6` でコンパイルし、同じmacOS Debugビルドの依存ライブラリとリンクする。測定結果はアプリ全体の取り込み時間、実機の電池消費、SSD内部の書き込み量を示さない。`source-sha256.json` は測定に使ったソース・スクリプト・結果のSHA-256。

`ReviewHarness.swift` と `reproduce-review.sh` は、2件のレビュー指摘を実キャッシュで再現する最小構成である。レビュー前の `4494b07b97f48e7fcfc2a2ac457c20a18b8f704f` と、指定したアプリリポジトリのキャッシュ実装をコンパイルする。`review-results.json` では、CAFを取得してから開くまでの保護と放棄した一時CAFの回収は、修正前では両方false、修正後では両方trueとなる。`after_alias` は `NSTemporaryDirectory()` が返す `/var` 表記のURLで同じ確認を行った結果である。

```sh
bash reproduce-review.sh /path/to/simple-media-player > review-results.json
```
