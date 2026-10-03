# Issue #9 一覧計算の比較

修正前はアプリの `85cbb31e4e170e03f8ebe31069a70f55b605a437`、修正後は `50cb22b6d8ed1d1e1758bb79a4c2fb8d1419902c` から、一覧計算に必要な実ソースを抽出した。`before/` は比較資料として保持する。`after/results.txt` は結果適用時の削除確認を追加したソースで再測定した値。抽出したソースのSHA-256を `source-sha256.json` に保存した。

`before/Models.swift` と `after/Models.swift` はMediaItem、検索条件、ソート定義を含む。修正後にはライブラリのセクションとプレイリストの順序定義も含む。ローカライズと列名は `Stubs.swift` を使用し、アプリの画面はコンパイルしない。修正後の `LibraryListSnapshot.swift` と `LibraryListProjection.swift` は実ファイルのコピー。結果復元の時間を測るため、`instrument_publish.py` でpublishの先頭と終了時に時計の記録だけを追加したコピーを生成する。保存した `instrumented/` は最終計測に使ったコピーであり、アプリ本体は変更しない。`extract_sources.py` で別のリビジョンまたは作業ツリーから再抽出できる。

## 保存済みのソースで再実行

Wikiリポジトリのルートで実行する。macOS27.0、Xcode27.0のSwift6.4を使用した。

```sh
probe_dir=$(mktemp -d)
sources=benchmarks/issue-9-2026-10-03
swiftc -O -swift-version 6 -parse-as-library \
  "$sources/before/Models.swift" "$sources/before/Benchmark.swift" \
  -o "$probe_dir/before-one"
"$probe_dir/before-one"
swiftc -O -swift-version 6 -parse-as-library \
  "$sources/before/Models.swift" "$sources/before/FourReadsBenchmark.swift" \
  -o "$probe_dir/before-four"
"$probe_dir/before-four"
python3 "$sources/instrument_publish.py" \
  "$sources/after/LibraryListProjection.swift" "$probe_dir/instrumented"
swiftc -O -swift-version 6 -default-isolation MainActor -parse-as-library \
  "$sources/after/Models.swift" "$sources/after/LibraryListSnapshot.swift" \
  "$probe_dir/instrumented/LibraryListProjection.swift" \
  "$probe_dir/instrumented/PublicationTimings.swift" "$sources/Fixture.swift" \
  "$sources/ProjectionBenchmark.swift" -o "$probe_dir/after"
"$probe_dir/after"
```

修正前も測定関数に `@MainActor` を付けており、同期の検索とソートはMainActor上で実行する。修正後はアプリのビルド設定に合わせて `-default-isolation MainActor` を指定する。

## ソースの再抽出

出力先の既存ファイルを上書きする。修正前資料を保持するため、再調査では新しいディレクトリを指定する。

```sh
sources=benchmarks/issue-9-2026-10-03
probe_dir=$(mktemp -d)
python3 "$sources/extract_sources.py" /path/to/simple-media-player "$probe_dir/after" \
  --ref 50cb22b6d8ed1d1e1758bb79a4c2fb8d1419902c
python3 "$sources/extract_sources.py" /path/to/simple-media-player "$probe_dir/before" \
  --ref 85cbb31e4e170e03f8ebe31069a70f55b605a437 --before
```

`--ref` を省略すると作業ツリーを読み取る。上のコンパイル例で、実ソースと計測専用コピーの生成元を再抽出先へ変更する。将来ファイル構成やAPIが変わった場合は、抽出境界とharnessも確認する。

## 測定範囲

3000件をin-memory SwiftDataへ保存してから測る。タイトルは `(index * 7919) % count` で擬似乱順にし、アーティスト100種類、アルバム250種類を使う。画像は付けず、ブックマークは空にする。初回のあと5回を測り、その中央値を示す。修正前の1回計算用harnessは100・3000・10000件、4回計算用と修正後用は3000件を対象にする。

修正前の4回計算は、desktop画面の一覧表示・再生キュー・選択項目・下部パネルが同じ一覧を参照していた処理に対応する。SwiftUIのbodyや描画そのものは実行しない。修正後の `fourCachedReads` は3回の件数参照と1回の選択項目取得を1000回繰り返し、1回当たりへ換算する。`lookup` は全項目を一度ずつ取得した時間を項目数で割る。

修正後の `snapshotSync` は初回updateが同期的に戻るまでの時間で、SwiftDataからの値の取得とObservation登録を含む。`worker` はバックグラウンドの検索とソート、`mainPublish` は返ってきたIDをモデルへ対応付け、削除状態を検証し、表示用の辞書・配列へ反映するpublish全体の時間。`mainPublish` は条件変更の同期update時間 `mainSync` に含まれない。`total` はworkerの計算とschedulerの待ちを含め、結果がMainActorの配列に反映されるまでの経過時間であり、MainActorの占有総量ではない。query-only計測では30件に絞った結果を先に公開し、その後に条件を変更するため、件数の変化で公開完了を判定できる。待機中には `Task.yield()` を使う。

`unchangedQuery` は条件不変のquery-only update、`unchangedSource` は条件不変のsource付きupdateを各1000回繰り返した1回当たりの時間。これらの計測はUIの入力イベント、アクセシビリティの待ち時間、スクロール、描画、取り込み中の更新頻度を含まない。選択時の一覧再計算の削減は、このharnessと計算回数を確認する単体テストを併用して判断する。
