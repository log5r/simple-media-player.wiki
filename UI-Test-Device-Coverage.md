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

## 残っていること

- Open が必要なケースの、回転を待つ前のスキップ：#118
- ソフトウェアキーボードがタブバーを覆う件と、`Duo*UITests` を通常の iPhone で実行するか：#119
- iPad で続けて実行したときのタイムアウト：#120
- 全端末での全件実行：#128
