# Issue #11：アルバム集計の修正前後測定

2026-10-03、修正前 `9842b65d4bc31f5e5750a874ee22f237ec1be36b` と、修正後 `04f42cd12f996af11cd30ac80c862be98fbaed7b` の実装を比較した。`before/` と `after/` には実ソースの `LibraryAlbum`、`MediaItem.swift`、`Localization.swift` を保存した。`MediaItem.swift` と `Localization.swift` は両方で同じ内容である。抽出では、外側の `private` と `summarizedArtist` の `private` だけを取り除き、測定から呼べるようにした。計算内容は変更していない。

`CountedSummary.swift` は、実ソースの `summarizedArtist` に比較回数のカウンターを入れた測定専用コピーである。回数は時計の計測外で取得する。時間の測定にはカウンターを入れていない `LibraryAlbum.swift` を使う。

## 保存済みソースの実行

Xcode 27 / Swift 6.4 が必要。Wiki リポジトリを clone したディレクトリから実行する。

```sh
probe_dir=$(mktemp -d)
sources=benchmarks/issue-11-2026-10-03
for phase in before after; do
    xcrun swiftc -O -swift-version 6 -default-isolation MainActor \
        -module-cache-path "$probe_dir/module-cache" -parse-as-library \
        "$sources/$phase/MediaItem.swift" \
        "$sources/$phase/Localization.swift" \
        "$sources/$phase/LibraryAlbum.swift" \
        "$sources/$phase/CountedSummary.swift" \
        "$sources/Benchmark.swift" -o "$probe_dir/album-$phase"
    "$probe_dir/album-$phase"
done
```

時間を比較する場合は、並行ビルドやテストを停止してから順番に測る。公開ログは、同時にビルド・テストを行わず、コンパイル済みの実行ファイルを順番に実行した値である。初回を除く3回の中央値と、初回・全測定値を記録した。

## 現在のアプリソースから再抽出

アプリのリポジトリをカレントディレクトリにして、Wiki リポジトリの `extract.py` の絶対パスを指定する。

```sh
python3 /absolute/path/to/wiki/benchmarks/issue-11-2026-10-03/extract.py \
    SimpleMediaPlayer/Views/Top/MediaListView.swift \
    SimpleMediaPlayer/Models/MediaItem.swift \
    SimpleMediaPlayer/Support/Localization.swift \
    /private/tmp/issue-11-current
```

以前のコミットから抽出する場合は、上の3ファイルを `git show <commit>:<path>` で一時ディレクトリへ書き出し、その3パスを `extract.py` に渡す。

## 条件と測定の範囲

- macOS 27.0.1（26A434）、Xcode 27.0（27A266a）、Swift 6.4、arm64、`ja_JP`。`environment.log` にバージョンと抽出ソースのハッシュを記録した。
- `L10n` は実ソースを使用したが、単体実行ファイルにはアプリの `Localizable.xcstrings` を同梱していない。そのため、ログの `Unknown Album` や `Various Artists` は英語のフォールバック値となる。名前の比較は同じ `ja_JP` 環境で Foundation の `localizedStandardCompare` を使用する。
- 3000件を in-memory SwiftData へ保存して取得した。各項目は同じ `Unknown Album`、`albumArtist = nil`、画像なし、空のブックマーク。アーティストは `Artist i % distinctArtists`、タイトルは `Track i`。セットアップ・保存・取得・入力の並べ替えは計測外。
- `@MainActor` の同期関数内で測り、`MainActor.assertIsolated()` と `Thread.isMainThread` を確認した。`-default-isolation MainActor` はアプリの設定とそろえた。測定対象に `await` や `yield` はない。
- `summary` は `summarizedArtist` だけ。`grouped1_mainActor` は実装の `LibraryAlbum.grouped` 1回で、グループ化・曲順の並べ替え・アルバムアーティストの検索・集計・付加情報生成・アルバム順の並べ替えを含む。
- `grouped2_mainActor` は同じ同期処理を2回呼び、2回目の ID 配列を生成する。アルバム画面のグリッドと `onChange` が計算プロパティを参照する処理を再現した。SwiftUI が特定の操作で何回再評価するか、レイアウト・画像のデコード・描画・スクロール・入力から画面更新までの時間は測っていない。
- 同期呼び出しの経過時間を MainActor を占有する区間として測った。OS のスケジューリング待ちは含みうる。CPU 実行時間だけの値ではない。
- 全項目が同一アーティストの場合は、修正後も2999回比較する。複数アーティストの fixture は先頭2件で違いが見つかるため、修正後は1回となる。最初の違いが末尾にある場合の上限は2999回で、入力の順序に依存する。
- iPhone/iPad の性能、実アプリの3000曲の描画応答時間、画像を含む場合の性能は、この測定から保証しない。
