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

詳細フィルタでも、タイトル欄の Return でキーボードを閉じ、本文の高さが戻ってから「Done」を押します。キーボードを開いたまま「Done」を押した試行では、ポップオーバーが閉じない場合がありました（iPad Air 13-inch、iOS 27.2）。

2026-11-24 に Xcode 27.2（27B52）、iPad Pro 13-inch（M5）、iOS 27.0 で、#120 にある5スイートを並列化せずに実行しました。対象のアーティスト・ジャンルの検索テストの直前は、アルバム検索中の一括選択を検証するテストでした。修正前の `135260e` では「Hide keyboard」の存在を8回調べ、4回タップして消失を待ちました。修正後の `1d40757` では、このテストから同ボタンを問い合わせた回数は0回でした。対象テストはどちらも成功しました。報告当時の `891920c` の再実行でも、同じ順で成功しました。[検索操作の修正と検証](https://github.com/log5r/simple-media-player/pull/156)

2026-11-17 の全件実行と5スイート実行の保存ログでは、どちらも `testAlbumQueryPreservesItsRouteAndBulkSelectionWhenTracksAreHidden` の直後にアーティスト・ジャンルのテストが始まりました。アーティストグループで2つ目の検索語 `No matching track` を入力した後、XCTest がアプリのアイドル通知を60秒待ちました。続く `app.buttons["Hide keyboard"].firstMatch.waitForExistence(timeout: 2)` は、スナップショットの取得を再試行してタイムアウトしました。アイドル通知が届かなかった理由と、直前のテストとの因果関係は未特定です。[当時の問い合わせ処理](https://github.com/log5r/simple-media-player/blob/891920c/SimpleMediaPlayerUITests/ExpandedGroupFilteringUITests.swift#L156-L160)

PR #156 の修正後に iPad Pro 13-inch（M5）、iOS 27.2 で全件実行した際も、グループ検索の3件はすべて成功しました。全90件では24件成功、65件スキップ、1件失敗でした。失敗は compact 表示の Command+I で情報シートの「Close」を探すテストで、同じ端末で単独実行しても同じ箇所で失敗しました。

2026-11-29 に Xcode 27.2（27B52）、iPad Pro 13-inch（M5）、iOS 27.0 で報告の5スイートを `-parallel-testing-enabled NO` で実行しました。今回の修正前後とも15件成功、1件スキップ、失敗0件でした。同じログで、`ExpandedGroupFilteringUITests` が「Hide keyboard」の存在を調べた回数は、修正前が1回、修正後が0回でした。[詳細フィルタの修正と検証（PR #169）](https://github.com/log5r/simple-media-player/pull/169)

iPad Air 13-inch（M4）、iOS 27.0 の全件実行を2ワーカーで行ったとき、対象ケースはアーティストグループの2回目の検索で再び失敗しました。アプリのログでは、11月17日の実行は `No m`、今回の実行は `No mat` で検索語の更新が止まりました。どちらも XCTest のアクセシビリティ診断には、メインスレッドが30秒間応答しなかった記録があります。今回は `duoLayoutMetrics` の取得がタイムアウトしました。スピンダンプにはサンプルがなく、処理が止まった箇所は未特定です。

同じ iPad Air で対象スイートの3件を直列に各3回実行したところ、9件すべて成功しました。詳細フィルタのケースは並列の全件実行でも成功しました。

同じ条件で再現中のメインスレッドを採取すると、SwiftUI の描画処理と UIKit のレイアウトが2分以上繰り返されていました。詳細領域の観測値を寸法からパネルの表示可否に減らす試行でも停止し、検索バーの幅計算と浮動ツールバーのレイアウトがスタックに現れました。

修正では、iPad の広いライブラリの検索欄を詳細列の `.navigationBarDrawer(displayMode: .always)` に移しました。詳細列のタイトル下に表示され、そのナビゲーションバーで幅が決まります。[修正と検証（PR #169）](https://github.com/log5r/simple-media-player/pull/169)

同じ iPad Air と2ワーカーで修正後の全104ケースを実行し、グループ検索の3件が成功しました。全体では24件成功、78件スキップ、2件失敗でした。失敗したのは詳細シートの Command+Option+L と compact 表示の Command+I です。詳細シートのケースは同じ端末で単独実行を3回繰り返し、すべて成功しました。 compact 表示のケースも同じ端末の単独実行で成功しました。

続けて報告の5スイートを iPad Air で順次実行し、15件成功、1件スキップ、失敗0件でした。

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

## 端末別の全件実行と失敗の切り分け（#128）

### macOS の複数選択と横スクロール

詳細パネルを表示したときの一覧の表示範囲は x = 1579〜2289 pt でした。アクセシビリティからは、表示範囲の外にある「ジャンル」列の左端（x = 2372 pt）も取得できます。以前の列境界テストはこの位置をクリックし、3行目を選択できませんでした。

同じ横スクロール（−438 pt）を送ると、列見出し上では「ジャンル」が表示範囲に入りましたが、複数選択中の曲の行上では移動しませんでした。クリックとドラッグを処理する `TableBulkSelectionInputView` が行上でスクロールイベントの宛先にもなっていたためです。修正後は AppKit のヒットテストでスクロールを下の表に渡します。列境界のテストでは対象の行上から横にスクロールし、列の左端が一覧に入ったこと、境界をクリックするたびに選択が1件増え、最後に3行すべてが選択されていることを確認します。

毎秒4件の選択を測るテストでは、アプリが 250 ms 間隔で選択を進めている間に、大きな一覧のアクセシビリティ取得を繰り返すと入力処理と競合しました。修正前のホストでは 3.27 件/秒で下限の 3.5 件/秒を下回りました。単調時計で入力間隔と所要時間を測り、入力列が終わってから全8行の選択を確認します。[修正前の GitHub Actions 実行](https://github.com/log5r/simple-media-player/actions/runs/45338366437)

### compact iPad の ⌘I

iPad Pro 13-inch では選択した曲の情報を表示するテストが単独で成功し、compact レイアウトのコマンドを続けて試すと情報シートが開かないことがありました。iPad Air で選択曲のコマンドが有効であることを確認しました。同じ状態で最初の ⌘I はアクションに届かず、2回目で対象曲の情報が表示されました。テストでは起動後に未割り当ての F19 を送ってから、検証対象の ⌘I を1回送ります。選択曲の ID とシートの ID が一致すること、検索で曲が隠れた後は情報が開かないことも確認します。

### macOS の小さい画面での情報シート

GitHub-hosted runner の 1024 × 768 の画面では、高さ 720 pt の情報シートの「Close」を Dock が覆い、クリックがシステム設定に届いていました。macOS の情報シートを 600 pt にし、「Close」を操作できることと、未保存の編集を破棄してシートを閉じられることを確認します。UI テストは GitHub Actions の手動ワークフロー「macOS UI Tests」で順次実行し、`ci-logs-test-results-macos-ui` からログと結果バンドルを確認します。[修正前の GitHub Actions 実行](https://github.com/log5r/simple-media-player/actions/runs/45338366437)

### iPhone Duo の姿勢ごとの検証

- Duo 横向きで `XCUIApplication.frame` が縦向きの 669 × 951 pt を返し、x = 884 pt にあるフィルタボタンを画面外と判定しました。画面内にあるか、折り目の上下どちらにあるかを判定するときは `app.windows.firstMatch.frame` を基準にします。
- Open 縦向きでは、浮いた検索ツールバーの当たり判定が検索欄の表示枠よりも上まで及び、末尾の曲が見えていてもタップできませんでした。一覧の下側のセーフエリアに 32 pt を足し、スクロールが止まった後に末尾の行をタップして届くことを確認します。検索キーボードの表示・非表示と Open／Book 縦向きの再生画面も確認しました。
- Closed で共有シートを初めて開いた直後は、閉じる操作をシステムが受け付けないことがありました。共有シート自身の閉じるボタンを使い、シートが残っていて同じボタンを操作できる場合に再試行します。シートが消え、アプリの書き出し操作が再び有効になることを確認します。
- 大規模ライブラリの検索では、iOS の入力は Return で確定し、iPhone では曲行の中にある曲名で一致を調べます。検索欄の文字列を曲として数えずに、並べ替え・検索・選択を確認できます。
- compact の検索から戻るときは、検索語を消して全曲の表示を確認した後に検索を閉じます。タブを再取得し、操作可能な「Playlists」を押して、タブの切り替えと曲順 1 → 3 → 2 を確認します。本番のレイアウトは水平サイズクラス（値がない場合のみ幅 600 pt 未満）で決まり、通常の Open 縦向きは expanded です。DEBUG の `--ui-testing-compact-layout` で Open 縦向きを強制した追加試行では、検索を閉じた後のタブ切り替えが完了しませんでした。

### 実行結果

2026-11-24 に実行しました。UI テストの iOS Simulator は Xcode 27.2（27B52）、iOS 27.2 を使いました。件数は `xcresulttool` で確認したテスト ID の数です。

| 端末と実行範囲 | 成功 | スキップ | 失敗 | 条件 |
| --- | ---: | ---: | ---: | --- |
| macOS 全件 | 23 | 0 | 0 | macOS 27.0.1（26A434）、Xcode 27.1（27A9275）、GitHub-hosted arm64 runner。[実行結果](https://github.com/log5r/simple-media-player/actions/runs/45340964314) |
| iPhone 18 Pro 全件 | 45 | 50 | 0 | iPad・expanded・Duo 専用と、ショートカットの2件をスキップ |
| iPhone Duo の Closed 全件 | 46 | 49 | 0 | iPad・expanded・内側画面・通常の iPhone 専用と、ショートカットの2件をスキップ |
| iPad Pro 13-inch（M5）全件 | 26 | 69 | 0 | iPhone・Duo 専用の画面構成や Device Hub の実操作が前提のケースをスキップ |
| iPhone Duo の内側画面と姿勢切替、対象8スイート | 27 | 0 | 0 | 姿勢の前提に合わせて分割。Open 縦・横、Book 縦・横、Closed から Open の展開を含む。成功したテスト ID を重複なしで集計 |

iPhone 2端末でスキップしたショートカットの2件は、Simulator が既定の Import と Mute のキー入力をアプリに届けないためです。対応するショートカット操作は iPad のスイートで確認しました。姿勢切替や Device Hub でのキー操作が必要なケースは、Duo の分割実行で確認しました。

iPad では設定・シーク時刻の3件と、大規模ライブラリの並べ替え・検索・選択の1件も個別に再実行し、すべて成功しました。

Duo の分割実行では、Device Hub で姿勢を変える操作を含むケースと、その姿勢で起動するケースをそれぞれ実行します。表の Duo の件数には、各テストの成功結果を1回ずつ含めています。Open 横向きで compact を強制した検索テストは、検索を閉じてからタブを探し直す修正後に成功しました。強制 compact の Open 縦向きでの追加試行は上記のとおりです。
