# UI テストの端末ごとの保証範囲と要素の探し方

iOS の UI テストを、通常の iPhone・iPad・iPhone Duo のどの画面構成で保証するかと、そのための要素の探し方をまとめます。決めたことは issue ごとに追記します。

## 通常の iPhone 向けのテストは Duo の外側画面でも保証する（#117、PR #129）

`IPhone*UITests` などの通常の iPhone 向けのテストは、iPhone Duo の外側画面（Closed、466×678pt）でも成功させます。Duo も `userInterfaceIdiom == .phone` なので、これらのスイートの `XCTSkipIf(userInterfaceIdiom != .phone)` ではスキップされません。スキップにすると Closed の画面の回帰に気づけないため、要素の探し方を両方の画面構成に対応させました。

### 画面構成の違い

2026-11-17 に `app.debugDescription` で確かめました（Xcode 27.2、iPhone 18 Pro は iOS 27.0、iPhone Duo は iOS 27.1）。

| 要素 | iPhone 18 Pro | iPhone Duo の Closed |
|---|---|---|
| タブ | `TabBar` の `Button`。ラベルがタブ名で、識別子はない | 画面右端の縦の `Toolbar` の `Button`。ラベルがタブ名で、識別子は SF Symbols 名（`music.note.house` など） |
| 戻る | `NavigationBar` の `Button`。識別子 `BackButton`、ラベルは前の画面の題名 | 縦の `Toolbar` の `Button`。識別子 `BackButton`、ラベルなし |
| Edit Lyrics… などのバーの項目 | `NavigationBar` の `Button` | 縦の `Toolbar` の `Button` |
| その他メニューのボタン | 識別子 `OverflowBarButtonItem` | 識別子 `BottomOverflowBarButtonItem` |

Closed にも `NavigationBar` はありますが、中身はタイトルだけで、ボタンは入っていません。デッキを表示しているときは、下の一覧の `Toolbar` とデッキの `Toolbar` が同時にあります。

### 補助関数

`SimpleMediaPlayerUITests/BarButtonUITestSupport.swift` の `XCUIApplication` の拡張を使います。

- `tabButton(_:)`：タブ。識別子 `BackButton` を除くのは、通常の iPhone では戻るボタンのラベルが「Library」などのタブ名と同じになるためです。
- `navigationBackButton()`：戻るボタン。先頭のボタン（`element(boundBy: 0)`）ではなく識別子で探します。
- `navigationBarButton(_:)`：バーに表示される項目。その他メニューは開かないので、メニューに移った項目は見つかりません。メニューの項目は `ToolbarOverflowUITestSupport.swift` の `openToolbarOverflowMenu(item:)` を使います。

`XCUIElementQuery` は 2 種類の祖先をまとめて指定できません。そこで、要素の種類の OR で「どちらかのバーの中のボタン」を 1 つのクエリにして `waitForExistence` で待ち、見つかった後でバーの種類ごとのクエリを優先順に調べて返します。起動直後の 1 回の `exists` で分岐すると、まだ表示されていない方を選ぶことがあるためです。通常の iPhone には画面全体の `Toolbar` もあるので、優先順はタブバー・ナビゲーションバーを先にします。

### ソフトウェアキーボード

「Simulate Hardware Keyboard」が有効だと、ソフトウェアキーボードの要素は存在しますが、画面の外（Duo の Closed では y=897）にあり、何も覆いません。この状態でキーボードのキーを `tap()` すると、`kAXScrollToVisibleAction` の失敗になります。キーボードを閉じる操作は、キーが押せる（`isHittable`）ときだけ行います。

## 実行方法

Duo の Closed は、simctl で起動すると既定でこの姿勢になります。姿勢は simctl からは変えられないので、Open で確かめるテストは Device Hub で切り替えてから実行します。

```bash
xcrun simctl boot "iPhone Duo"
xcodebuild test -project SimpleMediaPlayer.xcodeproj -scheme SimpleMediaPlayer \
  -destination 'platform=iOS Simulator,name=iPhone Duo' \
  -derivedDataPath .build/DerivedData -parallel-testing-enabled NO \
  -collect-test-diagnostics never CODE_SIGNING_ALLOWED=NO \
  -only-testing:SimpleMediaPlayerUITests/IPhoneSearchScopeUITests
```

zsh では、複数の `-only-testing:` を 1 つの変数に入れて渡すと単語に分割されず、1 件も実行されないまま成功になります。配列を使います。

## 結果（PR #129）

- iPhone Duo の Closed：対象の 13 件は、修正前に 13 件すべて失敗し、修正後にすべて成功しました。
- iPhone 18 Pro：変更した 7 スイートで、対象の 13 件を含む 19 件が成功しました。失敗した 2 件は、本変更と関係のない #119 と、続けて実行したときだけ起きる `testExportUsesShareSheet` です。

## Duo の外側画面でのスクロールとタップ（#111）

日本語で文字サイズを最大（AX5）にして、再生デッキの情報ページと LED 設定を確認しました。2026-11-23、Xcode 27.2 の Simulator で測定した値です。[Issue #111](https://github.com/log5r/simple-media-player/issues/111)

**情報ページ**で「アートワークがありません」を表示すると、ラベルの高さは 249.3pt になります。Duo の外側画面でスクロールすると、表示領域の高さは 203pt から 261pt に広がります。以前のテストは最初の高さを基準に、ドラッグする前に失敗していました。スクロールするたびに領域を測り直し、ラベル全体が領域内に収まったところで文字サイズを確認します。

**LED 設定**で「ベベルガラス」から「オフ」に戻すとき、「オフ」の上端は画面上端から 93pt、シートのナビゲーションバーの下端は 164pt でした。以前のテストは画面上端から 80pt を基準に、バーと重なったボタンをタップしていました。設定シートの「閉じる」ボタンを含むバーの下端を取得し、選択肢全体がその下に見えるまでスクロールします。その後に「オフ」をタップし、選択が切り替わることを確認します。

修正前、日本語 AX5 の対象2件は Duo（iOS 27.1、Closed）で失敗し、iPhone 18 Pro（iOS 27.0）で成功しました。修正後は両端末とも2件が成功しました。Duo では外側画面の縦向きを確認するテストも成功しました。[PR #149](https://github.com/log5r/simple-media-player/pull/149)

## 検索後にプレイリストを並べ替えるテスト（#119）

`DuoBrowsingUITests` の compact 向けのケースは、通常の iPhone と Duo の Closed で実行します。どちらも同じ検索タブとプレイリストを使います。Open や Book など特定の姿勢を前提とするケースは、対象の姿勢で検証します。[Issue #119](https://github.com/log5r/simple-media-player/issues/119)

`testCompactPlaylistMovesTheDisplayedTrackAfterSearching` は「Layout Track 2」を入力して Return で検索を確定してから、`tabButton("Playlists")` でタブを選びます。プレイリストに3曲すべてが表示されていることを確かめ、2曲目を下へ移します。検索タブに戻ると検索語が残っています。検索欄をタップし、標準の「Close」ボタンで検索を終了します。検索結果が3曲に戻ったことと、プレイリストの曲順が 1 → 3 → 2 になったことを順に確認します。

2026-11-24 に Xcode 27.2（27B52）、iOS 27.2 の iPhone 18 Pro 縦向きで Device Hub の「Simulate Hardware Keyboard」を切り替えました。オフでは入力時にコンテンツの高さが 778pt から 484pt になり、検索を確定すると 778pt に戻りました。オンでは入力中も 778pt でした。この環境ではオフでも修正前のテストが成功しました。#119 に記録された iOS 27.0 の失敗は再現していません。

修正後は iPhone 18 Pro の両設定と iPhone Duo の Closed 縦向きで、このテストが1件ずつ成功しました。同じタブの探し方を使う残りの compact 向け2件も、iPhone Air で成功しました。[PR #154](https://github.com/log5r/simple-media-player/pull/154)

## Duo の Open 専用のブラウズテスト（#118）

`DuoBrowsingUITests` のうち、アルバム・アーティスト・ジャンルをたどるテストと、プレイリストを編集するテストは、Open の内側画面で実行します。Closed では XCTest から横向きを要求しても実画面が縦向きのままなので、回転を待つ前に `duoLayoutMetrics` を読みます。iOS 27.1 以降では、通常の iPhone と Closed は `division` が空、Book は折り目が active、Open は折り目があり inactive です。iOS 27.0 にはこの API がないため、Open 専用の2件はスキップします。[Issue #118](https://github.com/log5r/simple-media-player/issues/118)

Open の確認では Device Hub で対象の Duo を開き、同じ端末を `-parallel-testing-enabled NO` で指定します。`TEST_RUNNER_DUO_INTERACTIVE_ORIENTATION_TESTS=1` を設定すると、グループのテストは `DuoOrientationStep` のたびに Device Hub で回転した後の画面寸法を待ちます。結果は対象の2件の成功数とスキップ数で確認できます。

2026-11-24 に Xcode 27.2（27B52）と iOS 27.2 Simulator で確認しました。修正前の Duo Closed 縦向きでは、両方とも最初の横向きへの回転を10秒待って失敗しました。修正後の結果は次のとおりです。

| 端末と姿勢 | Open 専用の2件 |
| --- | --- |
| iPhone Duo・Closed 縦向き | 2件スキップ。同じスイートの compact 向け3件はすべて成功 |
| iPhone 18 Pro | 2件スキップ |
| iPhone Duo・Book 横向き | 2件スキップ |
| iPhone Duo・Open 横向きから開始 | 2件成功、スキップ0件 |

スキップ理由は3条件とも「Expanded browsing requires iPhone Duo's Open posture in Device Hub.」です。Open ではアルバム・アーティスト・ジャンルの各一覧で横→縦→横と実画面を回転し、グループ名・再生中の曲・キューが維持されることを確認しました。プレイリストでは曲の並べ替えと取り除き、プレイリスト名の変更と削除を確認しました。

## iPad のグループ検索でキーボードを閉じる操作（#120）

横向きの iPad でソフトウェアキーボードが開いて一覧の高さが縮むと、グループ内の曲や「No Media」がアクセシビリティツリーから外れることがあります。`ExpandedGroupFilteringUITests` は、検索語を Return で確定します。解除するときは検索欄の「Clear text」を押し、Escape で編集を終了します。どちらの操作でも、本文が起動時の高さの90%以上に戻ったことを確かめてから、検索語、曲、閲覧経路、一括選択を検証します。[Issue #120](https://github.com/log5r/simple-media-player/issues/120)

詳細フィルタのポップオーバーでは、キーボードの表示中に「Done」を押すとポップオーバーが閉じない場合がありました（iPad Air 13-inch、iOS 27.2）。ここでは「Hide keyboard」が画面内にあれば、タップできる状態になってから押します。本文の高さが戻った時点で「Done」を押せます。キーボードのボタンがアクセシビリティツリーから消えるまで待つ必要はありません。

2026-11-24 に Xcode 27.2（27B52）、iPad Pro 13-inch（M5）、iOS 27.0 で、#120 にある5スイートを並列化せずに実行しました。対象のアーティスト・ジャンルの検索テストの直前は、アルバム検索中の一括選択を検証するテストでした。修正前の `135260e` では「Hide keyboard」の存在を8回調べ、4回タップして消失を待ちました。修正後の `1d40757` では、このテストから同ボタンを問い合わせた回数は0回でした。対象テストはどちらも成功しました。報告当時の `891920c` でも同じ順で成功しており、11月17日にタイムアウトした個別の問い合わせは特定できていません。[当時の検証記録](https://github.com/log5r/simple-media-player/pull/110)

修正後の iPad Pro 13-inch（M5）、iOS 27.2 の全件実行でも、グループ検索の3件はすべて成功しました。全90件では24件成功、65件スキップ、1件失敗でした。失敗は compact 表示の Command+I で情報シートの「Close」を探すテストで、同じ端末で単独実行しても同じ箇所で失敗しました。

## iPad と iPhone Duo のシーク時刻を測る（#144）

アクセシビリティラベルからは、省略された時刻も全文を取得できます。そこで、再生中の経過時間と残り時間を AX5 の等幅数字の footnote で測り、それぞれの表示枠の幅と比較します。高さとスライダーとの位置関係、時刻同士が重ならないことも UI テストで確認します。[Issue #144](https://github.com/log5r/simple-media-player/issues/144)

2026-11-24 に Xcode 27.2（27B52）と iOS 27.2 Simulator で測定しました。テストで表示した時刻の全文には、経過時間が 117.67 pt、先頭にマイナス記号が付く残り時間が 136.90 pt 必要でした。

| 画面 | 修正前の経過時間の幅 | 修正後の経過時間の幅 | 修正後の残り時間の幅 |
| --- | ---: | ---: | ---: |
| iPad Pro 13-inch（M5）横向きのライブラリ | 26.50 pt | 118 pt | 137 pt |
| iPhone Duo の Open 縦向きの再生画面 | 26.67 pt | 118 pt | 137 pt |
| iPhone Duo の Book 縦向きの再生画面 | 26.67 pt | 118 pt | 137 pt |
| iPhone Duo の Closed から Open 横向きに展開したデッキ | 26.67 pt | 118 pt | 137 pt |

横向きのデッキは、Device Hub で Closed 縦向きにしてから `testOpenLandscapeDeckShowsFullAccessibilitySeekTimes` を実行します。xcodebuild に `TEST_RUNNER_DUO_INTERACTIVE_POSE_TESTS=1` と `-parallel-testing-enabled NO` を指定し、ログに `DuoPostureStep Open landscape` が出たら Open 横向きに切り替えます。展開後はライブラリと前面のデッキの両方に同じ時刻の識別子が現れるため、デッキの `duoLandscapePlayer` 内の操作部に絞って測定します。

## iPhone 横向きで大きな文字の本文とシーク時刻を測る（#143）

iPhone 18 Pro を横向きにし、文字サイズを AX5 にすると、歌詞ページで経過時間 `00:11` の表示幅は 26.67 pt でした。全文には 117.67 pt 必要です。時刻をスライダーの下に移して高さ 90 pt の LED 帯を省いても、縦に積んだ配置では歌詞の表示領域が 35 pt しかなく、選択中の歌詞が上下に切れました。本文と再生操作を左右に並べた配置では、歌詞の表示領域が 200 pt になり、高さ 65.7 pt の「Second lyric」がその中に収まりました。[Issue #143](https://github.com/log5r/simple-media-player/issues/143)

Xcode 27.2（27B52）と iOS 27.2 Simulator での再確認には、`IPhoneDeckLayoutUITests/testLandscapeAccessibilityPagesShowFullSeekTimesAndReadableContent` を使います。歌詞・情報・次に再生の各ページで、経過時間の表示幅は 118 pt、残り時間は 137 pt あり、AX5 のフォントで全文を描くのに足りました。シーク後は選択された歌詞が表示領域内に収まり、情報はスクロールでき、キューから曲を再生できました。キューの曲名は、半幅の列に `Layout Track 1` を2行で表示できることも確認します。ページを切り替えるメニュー自体も AX5 ではスクロールします。

長い曲の確認には `SeekBarLayoutTests/testLongSeekTimesUseTwoRowsOnlyWhenTheyCannotShareTheColumn` を使います。実際のシークバーに `100:00` と `-110:00` を表示し、幅 360 pt では時刻が1行、180 pt では2行の高さを占めることを確認します。

## 残っていること

- #120 で報告された個別の AX クエリの特定（今回の再実行では再現せず）
- 全端末での全件実行：#128
