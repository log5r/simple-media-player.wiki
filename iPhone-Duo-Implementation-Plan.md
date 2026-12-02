# iPhone Duo 対応の実装計画

iPhone Duo を開いた全画面では、macOS 版と同じ「サイドバー、一覧、歌詞／情報、シークバー、LED と再生操作」の構成を目標にする。閉じた画面では既存のタブ、再生ドック、デッキを使う。表示の切り替え中も、再生、ライブラリの選択、編集、書き出しを継続できるようにする。

以下の仕様・工程は 2026 年 10 月 3 日の調査に基づく実装前の計画。アプリの調査対象は [3a8d74d](https://github.com/log5r/simple-media-player/tree/3a8d74d7778fc2dd5440b095763a9f3313133b96)。配置と工程は本アプリ向けの設計案であり、Apple が指定するアプリ構成ではない。実装後の実測値、検証結果と未検証条件は、末尾の「実装記録（2026 年 10 月 4 日）」に追記した。

## Apple の仕様と設計への影響

| 確認した仕様 | 本アプリへの影響 | 根拠 |
| --- | --- | --- |
| 内側は 7.6 インチ・1878×2670 pixels、外側は 5.4 インチ・1398×2034 pixels | 物理解像度から SwiftUI の幅を計算しない。実際のビューの pt 寸法を使う | [Apple 技術仕様](https://www.apple.com/iphone-duo/specs/) |
| Duo の端末種別は開いても `.phone` | 現在の端末種別による大画面／小画面の分岐を改める | [Apple Frameworks Engineer の回答](https://developer.apple.com/forums/thread/848023) |
| 内側の全画面は縦横 regular。外側の縦表示は横 compact・縦 regular、横表示は両方 compact | size class と局所的な利用可能寸法を併用する | [Prepare your app for iPhone Duo、2:46](https://developer.apple.com/videos/play/tech-talks/111461/?time=166) |
| iOS 27.1 SDK でビルドすると全面表示と縦方向の標準バーが有効になる。内側では対応方向の指定に依存できず、safe area は左右非対称になり得る | Xcode 27.1 を使用し、回転の名前よりビューの寸法を参照する。前景は各辺の safe area に従う | [Prepare your app for iPhone Duo、0:30、3:57、6:06](https://developer.apple.com/videos/play/tech-talks/111461/) |
| 内側／外側の画面を直接判別する API は意図的に提供されない | 機種名、画面 ID、特定の inset 数値から内外を推定しない | [Apple Frameworks Engineer の回答](https://developer.apple.com/forums/thread/847995) |
| 半折りのヒンジは division region、カメラは occlusion region。ArrangementView と reserved regions は iOS 27.1 のレイアウト手段 | 独自デッキの重要な表示・操作を折り目やカメラから避ける | [Strike a pose with adaptive layouts on iPhone Duo](https://developer.apple.com/videos/play/tech-talks/111463/) |
| 標準バーは縦方向に適応する。独自 toolbar item は縦配置への適合を確認する必要がある | iOS の toolbar、TabView、ドックを標準コンテナに任せ、独自アイテムを点検する | [Raise the bar with iPhone Duo](https://developer.apple.com/videos/play/tech-talks/111462/) |
| Split View、動画とアプリを上下に置く表示、複数 scene を利用できる | 開いた画面でも狭い／低い表示を扱い、scene ごとの選択と既存の再生モデルの所有を区別する | [Leverage multiple displays and scenes on iPhone Duo](https://developer.apple.com/videos/play/tech-talks/111464/) |
| 単一の全画面 scene では開閉だけで scenePhase が変わらない。複数窓では閉じると副 scene が background へ移る場合がある | scenePhase を開閉の検出に使わない。通常の lifecycle とレイアウト変更を別々に扱う | [Apple DTS Engineer の回答](https://developer.apple.com/forums/thread/847838) |

新 API の採用候補は `GeometryProxy.reservedRegions`、`ArrangementView`、`toolbarVerticalEdge`。ヒンジ角を操作や効果に用いる `onHingeChange` は、今回のレイアウト判定には使わない。Apple もレイアウトには arrangement と region API を案内している。[Leverage multiple displays and scenes、2:35](https://developer.apple.com/videos/play/tech-talks/111464/?time=155)

`ArrangementView`、`GeometryProxy.reservedRegions`、`toolbarVerticalEdge` は iOS 27.1 以降である。iOS 側に使用箇所を限定し、実行時の availability を確認する。macOS の既存構成と iOS／iPadOS 27.0 の fallback を保つ。Xcode 27.1 beta は iOS 27.1 SDK を含むが、macOS／iPadOS SDK の版は同一とは限らないため、他 OS に新 API を無条件で導入しない。[ArrangementView](https://developer.apple.com/documentation/swiftui/arrangementview)、[reservedRegions](https://developer.apple.com/documentation/swiftui/geometryproxy/reservedregions(kind:options:layoutdirectionbehavior:))、[toolbarVerticalEdge](https://developer.apple.com/documentation/swiftui/environmentvalues/toolbarverticaledge)、[Xcode 27.1 Beta Release Notes](https://developer.apple.com/documentation/xcode-release-notes/xcode-27_1-release-notes)

## 現行実装で変更が必要な箇所

| 箇所 | 現状 | 変更する理由 |
| --- | --- | --- |
| [PlayerLibraryView.swift、48・169 行](https://github.com/log5r/simple-media-player/blob/3a8d74d7778fc2dd5440b095763a9f3313133b96/SimpleMediaPlayer/Views/Top/PlayerLibraryView.swift#L48) | `.phone` なら常に専用 UI。iPad と macOS は `desktopView` を共有 | Duo 内側でも小画面 UI になる |
| [desktopView、178 行](https://github.com/log5r/simple-media-player/blob/3a8d74d7778fc2dd5440b095763a9f3313133b96/SimpleMediaPlayer/Views/Top/PlayerLibraryView.swift#L178) | NavigationSplitView と DetailAreaView、下に SeekBarView と BottomPanelView | 開いた時の構成として再利用できる |
| [IPhoneLibraryView.swift、4・54 行](https://github.com/log5r/simple-media-player/blob/3a8d74d7778fc2dd5440b095763a9f3313133b96/SimpleMediaPlayer/Views/Top/IPhoneLibraryView.swift#L4) | `usesPhoneLayout` が小画面、操作領域、シート寸法、設定表示を兼用。タブ・検索・経路は子ビューの State | 大画面の iPhone でもタッチと iOS の操作を保ち、切り替えで検索等を失わないようにする |
| [DetailAreaView.swift、97 行](https://github.com/log5r/simple-media-player/blob/3a8d74d7778fc2dd5440b095763a9f3313133b96/SimpleMediaPlayer/Views/Top/DetailAreaView.swift#L97) | 歌詞／情報は幅 280–320 pt。EQ は別ビューで高さ 200 pt | 一覧が狭くなる場合や高さ不足を扱う |
| [LEDHalfBottomPanelView.swift、23 行](https://github.com/log5r/simple-media-player/blob/3a8d74d7778fc2dd5440b095763a9f3313133b96/SimpleMediaPlayer/Views/Bottom/LEDHalfBottomPanelView.swift#L23) | 左右 50:50、高さ 170 pt 固定。再生列幅が全幅に比例 | 操作部と LED の必要幅に応じて配分する |
| [BottomPanelView.swift](https://github.com/log5r/simple-media-player/blob/3a8d74d7778fc2dd5440b095763a9f3313133b96/SimpleMediaPlayer/Views/Bottom/BottomPanelView.swift#L164)、PitchSpeedControlsView、SeekBarView | 音量増減の幅 24 pt、調整列の高さ 34 pt、シークバーの高さ 30 pt | 表示の見た目を保ちながらタッチ領域を確保する |
| [DetailAreaView.swift、166 行](https://github.com/log5r/simple-media-player/blob/3a8d74d7778fc2dd5440b095763a9f3313133b96/SimpleMediaPlayer/Views/Top/DetailAreaView.swift#L166) | 書き出しボタンは macOS 限定 | 広い iOS の UI に共有シートへの入口が必要 |
| [IPhoneTrackListView](https://github.com/log5r/simple-media-player/blob/3a8d74d7778fc2dd5440b095763a9f3313133b96/SimpleMediaPlayer/Views/Top/IPhoneTrackListView.swift#L19)、[IPhoneDeckView](https://github.com/log5r/simple-media-player/blob/3a8d74d7778fc2dd5440b095763a9f3313133b96/SimpleMediaPlayer/Views/Bottom/IPhoneDeckView.swift#L25) | 選択、ソート、編集提示、デッキのページ等を子ビューが所有 | 構成の交換で操作途中の状態を破棄しない |

広い iOS の曲一覧は、既存の横・縦スクロール対応の一覧を使う。macOS の SwiftUI Table と AppKit の入力ブリッジや、Finder の保存画面を iOS に移植する必要はない。LED、VU、ビジュアライザー、配色、歌詞／情報、EQ、編集・書き出しサービスを共有し、OS 固有の入出力と表示だけを分ける。

## 画面構成の設計案

開いた全画面の横長配置を最優先とする。macOS 版のパネルの関係と LED の意匠を再現し、タッチ領域と文字の可読性は iOS に合わせる。

```text
┌──────────┬──────────────────────────┬────────────┐
│ ライブラリ │ 曲一覧／アルバム／動画       │ 歌詞・情報   │
│ プレイリスト│ EQ（表示する場合）          │            │
├──────────┴──────────────────────────┴────────────┤
│ シークバー                                        │
├───────────────────────┬──────────────────────────┤
│ 再生・調整・音量・VU     │ LED・曲名・時刻・解析・可視化 │
└───────────────────────┴──────────────────────────┘
```

LED の左右、classic／LED half は既存の設定に従う。図は LED を右に置いた場合の構成であり、固定寸法や最終デザインを示すものではない。

| 利用可能な領域 | 配置 |
| --- | --- |
| 十分な幅と高さの全画面 | 上の構成。サイドバー、曲一覧、右パネル、下部デッキを同時表示 |
| 縦長、文字拡大、幅がやや不足 | 右パネルを呼び出し式にし、さらに不足する場合はサイドバーを overlay／折りたたみ表示へ。下部操作は段組を変更 |
| compact 幅、狭い Split View | 既存の 4 タブ＋再生ドック＋デッキ。情報、EQ、編集はシートやデッキから到達 |
| 高さ不足、動画との上下分割 | 一覧／動画の領域を優先し、EQ と補助情報を呼び出し式に。再生操作とシークは維持 |
| 半折りの横向き設置 | 上の領域に動画や LED、下の領域に操作。重要な文字、時刻、シーク、ボタンが division region を跨がないよう配置 |
| 本のような半折り | 標準ナビゲーションの適応を使い、独自デッキの操作群を利用可能な領域内に配置 |

一時的なパネルの非表示は、ユーザーの保存済み表示設定を書き換えない。領域が広がれば元の設定に従って戻す。regular 幅を大画面 UI の候補とし、各パネルの必要寸法と Dynamic Type を照合する。分割表示の閾値とデッキの配分は、工程 1 の計測後に決める。

## 実装の順序と各工程の完了条件

### 1 Xcode 27.1 で寸法と標準コンテナを確認する

Xcode 27.1 と Duo Simulator を用意し、現行アプリを iOS 27.1 SDK でビルドする。Debug の計測で局所ビューの pt 寸法、両 size class、各辺の safe area、縦バーの edge、division／occlusion region と active 状態を取得する。開閉、回転、Split View の左右、動画との上下分割、半折り、キーボード表示を記録する。内部モデルやライブラリは変更しない。

生成 Info.plist の `UILaunchScreen`、方向指定、scene 設定、`UIRequiresFullScreen` 等と実表示を確認する。全面表示のために未確認の独自キーを追加しない。`UIRequiresFullScreen` で開閉時のサイズ変更を防げるとは想定しない。

完了条件は、各表示でアプリが全面を使い、実測値とスクリーンショットからパネル配置の最小幅・高さを決められること。iPad の 27.0 と macOS のビルドも確認し、新 API を使う範囲と fallback を確定する。

### 2 開閉で保持する操作状態と提示元をそろえる

MainView の分岐の外に、ライブラリ区分／プレイリスト ID、分類内のアルバム／アーティスト／ジャンル、検索、フィルター、ソート、選択曲 ID、複数選択、一覧位置、デッキページを保持する表示状態を置く。電話のタブ・分類内へのナビゲーション経路と、広い画面のサイドバー・アルバム等の選択を同じ意味の状態へ対応付ける。必要な State だけを共有化し、既存のモデル所有を保つ。

情報・歌詞・一括編集、設定、調整コピー、共有書き出し等の提示状態を、交換されない上位ビューへ移す。Deck の fullScreenCover 上の編集シート、調整シートを閉じてからの保存シート、名前入力後の共有シートという提示階層と順序は保つ。すべてのシートを単純に同じ提示元へ集めず、各提示元の identity を安定させる。シートを同じ identity のまま維持できる場合は、草稿をエディター内に残す。エディター自体を交換する場合に限り草稿を安定した編集セッションへ移す。`SaveTransformedCopyView.onDisappear` によるキャンセルが開閉で発生しないことを確認する。

共有シートの `dismantleUIViewController` と completion は現在どちらも一時出力を削除する。開閉による controller の再生成と共有の終了を区別し、必要なら共有セッションが一時ファイルを所有する構成へ改める。システムが Files／共有画面を終了する場合も要求と生成済み出力を保持し、重複実行せず再開できるようにする。名前入力から共有への `onDismiss` が二重実行されないことも確認する。[IPhoneShareSheet.swift、43 行](https://github.com/log5r/simple-media-player/blob/3a8d74d7778fc2dd5440b095763a9f3313133b96/SimpleMediaPlayer/Views/Top/IPhoneShareSheet.swift#L43)

デッキを閉じた後に開く保存処理や AAC 結果についても、提示状態と要求元の項目 ID を保持する。`isPhoneDeckPresented` によるアラート抑止が、広い画面への移行後も残らないようにする。開閉と、ユーザーによる停止・一時停止・キャンセル・削除は別の操作として扱う。

完了条件は、遅延処理中に compact と expanded を往復しても、編集草稿、対象 ID、検索、選択、保留操作が保たれること。完了後の結果が開始した項目へ一度だけ適用され、削除済み項目や新しい読み込み世代へ適用されないことを確認する。

### 3 レイアウトとタッチと OS の条件を分ける

`.phone` の構成分岐を、size class と局所的な利用可能寸法に基づく判定へ置き換える。既存の `usesPhoneLayout` の利用箇所を、小画面の構成、タッチ操作、シートの利用可能寸法、表示している機能、OS 固有の入出力へ整理する。`AppMenuCommands` の端末種別による制限も、iOS でのキーボード操作を含めて確認する。

広い画面では既存の NavigationSplitView と共有パネルを使用する。曲一覧のタップ再生、グループ行の操作、複数選択をタッチで使えるようそろえる。広い iOS に「書き出す…」を設け、既存の共有シート処理へ接続する。一覧の列や LED 配置の設定は、それを使用する画面で操作できるようにする。

完了条件は、同じ iPhone の compact／regular で意図した構成が選ばれ、全機能への導線が存在すること。端末種別が `.phone` のままでも、expanded 表示の操作領域と iOS の書き出しが使えること。

### 4 下部デッキと補助パネルを利用可能寸法に合わせる

BottomPanelMetrics に iOS 用の必要寸法を集約する。LED、再生、調整、音量、VU の最小寸法から幅を配分し、50:50 の固定配分と全幅比例の再生列幅を iOS の adaptive 表示で置き換える。macOS の既存寸法は既定値として保つ。単純な scaleEffect による全体縮小は採用せず、段組、余白、情報の呼び出し式表示で調整する。

再生・調整・音量・シーク等の操作領域は本アプリの目標として 44×44 pt 以上を確保し、隣の操作と重ならないようにする。シーク中に画面や曲が変わった場合は、ドラッグ開始時の項目と世代を照合して終了処理を適用する。画面変更だけで再生エンジンや解析を再初期化しない。

右の歌詞／情報と EQ は、利用可能な幅・高さに応じて常設から呼び出し式へ移す。列の省略やパネルの縮退は表示上の判断にとどめ、設定を上書きしない。日英のアクセシビリティ文言をそろえ、LED の EQ／KEY／SPEED／VOLUME／BPM 等は README の表記方針を維持する。

完了条件は、工程 1 で計測した横長の全画面・通常文字サイズ・十分な利用可能幅と高さで、macOS と同じパネル関係が成立すること。縦長、小さい領域、最大文字では前述の縮退を適用し、再生・シーク・音量等に到達でき、重なり、文字切れ、画面外の操作がないこと。

### 5 半折りと縦方向の標準バーに適応する

iOS 27.1 の reserved regions を局所座標で参照し、独自デッキの操作群や動画／LEDを予約領域を避けた場所へ配置する。必要な箇所だけ ArrangementView を採用する。NavigationSplitView 全体を ArrangementView に包まず、ナビゲーションの詳細領域内の表示部と操作部などに用いる。連続スクロールの一覧や歌詞を不用意に別領域へ移動させない。[Apple の配置とコンテナの説明](https://developer.apple.com/videos/play/tech-talks/111463/?time=969)

標準 toolbar、TabView、sheet はシステムの適応に任せる。`toolbarVerticalEdge` は実際のバーの表示状態ではなく、その context でシステムが選ぶ edge を示す。独自 toolbar item は適合するものだけ `.axisBehavior(.verticalPreferred)` を候補とし、横配置が必要なものは保持する。compact ドックは既存の標準アクセサリーを使い、バーが縦になる場合の寸法とキーボードとの関係を点検する。[toolbarVerticalEdge の契約](https://developer.apple.com/documentation/swiftui/environmentvalues/toolbarverticaledge)、[縦方向に適応する toolbar item](https://developer.apple.com/videos/play/tech-talks/111462/)

完了条件は、半折り・左右の Split View・内側カメラによる occlusion の各条件で、重要な表示と操作が妨げられないこと。API の未提供 OS や region のない表示でも通常の adaptive 構成が使えること。

### 6 検証と文書を仕上げる

新規のレイアウト判定・状態対応・シークの対象判定に単体テストを設ける。既存 iPhone UI テストの `.phone` だけによる対象判定を見直し、compact の起動状態を明示する。Duo の expanded と開閉移行の UI テストを別に追加する。

macOS／汎用 iOS Simulator をビルドし、`PlayerPlaybackStateTests`、`LazyLyricsLoadingTests`、`EditableMetadataDraftCancellationTests`、`TransformedExportCancellationTests`、`MusicAnalysisTests` と新規テスト、`./scripts/lint.sh` を実行する。UI テストは下表の重要な操作と移行に絞る。現在の CI は macOS のビルド・単体テスト、iOS のビルド、lint を実行しているため、Duo 用のジョブは工程 1 で runtime と開閉の自動化手段が確認できてから Xcode 27.1 を明示して追加する。自動化できない条件は対象を絞った実操作と記録で補い、geometry の模擬テストだけで実際の開閉を検証済みとしない。

日英の docs/iphone-layout と README に対応範囲・配置・必要 SDK を反映し、この Wiki に実測値、判断した閾値、検証結果と未検証条件を追記する。SwiftLint の新しい違反を baseline へ追加しない。

## 操作別の完了条件と確認方法

| 操作・状態 | 完了条件 | 確認方法 |
| --- | --- | --- |
| macOS に近い表示 | 開いた横長の全画面でサイドバー・一覧・右情報・シーク・下部 LED／操作が使える | macOS と Duo の同じ曲・設定の画像を比較。パネル矩形、文字とタップ領域も確認 |
| 音声／動画の再生 | 開閉で曲、キュー、再生／一時停止／停止状態、EQ、音量が保たれ、再生中は時刻と出力が継続する | 再生中・一時停止中・停止中に往復。エンジン出力と時刻の進行を検査し、可聴音源で実機の音切れを確認。動画、調整再生、AirPlay も確認 |
| シーク | 開閉後のドラッグ完了が別の曲を動かさない | ドラッグ→開閉→曲切替→終了の順序を制御し、対象 ID と位置を検査 |
| 取り込み | 開閉・分割表示で fileImporter と進捗・エラーが維持され、重複処理されない | ファイル選択中とコピー中に開閉。複数音声／動画、エラーを含む fixture と Files provider を使う |
| 解析・情報 | 開閉で同じ項目の結果を表示し、前の項目の遅延結果を表示しない | 遅延解析／情報読み込み中に開閉・項目切替・削除を挟み、完了順を入れ替える |
| 単体／一括メタデータ・歌詞編集 | 草稿と対象が保たれ、保存後の再読み込みで変更と意図した空値が残る | シートとキーボード表示中に開閉、保存／キャンセル／対象削除、再表示を検査 |
| 調整コピー・AAC・共有書き出し | 開閉で処理をキャンセルせず、結果を一度だけ提示する。共有画面が終了した場合も生成済み出力を失わず再開できる | 既存の遅延 AAC fixture を再利用。名前入力、変換、共有中に開閉し、controller の解体／再提示と出力の寿命を検査 |
| プレイリスト・削除 | 選択、並べ替え、複数選択が維持され、削除後の保留操作が項目を復元しない | プレイリスト内で往復、選択中／再生中／処理中の項目を削除し、遅延完了も確認 |
| 分類内の閲覧 | 同じアルバム／アーティスト／ジャンルと一覧位置を開閉後も表示する | 各分類からグループ内部へ移動して開閉し、同じ対象と経路を往復で検査 |
| 設定・アクセシビリティ | wide の設定が使え、compact へ戻っても保存値を保持。重要操作は 44 pt 以上 | 日英、明暗、LED スタイル、通常／最大文字、VoiceOver、Reduce Motion／Transparency を確認 |
| 半折り・分割表示 | 左右非対称 safe area、division／occlusion、キーボードで前景が切れない | Device Hub で各 pose と左右分割を操作し、画像と操作領域を保存。実機でも操作 |
| 既存プラットフォーム | 通常 iPhone、iPad の全画面／狭い窓、macOS の最小窓で主要操作が使える | 既存 IPhoneLayout／LibraryWorkflow／InformationAccessibility、IPadLayout、関連 macOS UI テストを対象指定で実行 |

既存 PhoneLayoutUITestFixture には無音の音声 3 曲、歌詞、プレイリスト、遅延 AAC がある。可聴音源、動画、fileImporter、実ファイル保存後の再読み込み、ヒンジ／カメラ region の確認は追加データまたは実操作を用意する。大量ライブラリでの開閉中には、リストの再構築や同期 I/O を MainActor で追加していないことを確認し、Instruments の hitches／main-thread 計測で応答性を確認する。既存の解析・デコーダーはレイアウト変更で作り直さない。

## 調査時点で残っていた確認

今回の環境は macOS 27.0.1、Xcode 27.0（27A266a）。Duo の Xcode 27.1 Simulator による pt 寸法、バーの配置、reserved regions はまだ計測していない。sandbox 内の simctl は CoreSimulatorService に接続できなかった。今回ビルド・単体テスト・UI テスト・lint は実行していない。

reservedRegions の公開 API 文書と Tech Talk には、既定で返る region の active／inactive の説明に差がある。実装では API の引数・返る active 状態を明示して扱い、工程 1 で平ら／半折り／カメラ使用時の入力例を確認する。物理解像度、App Store のスクリーンショット寸法、ビューの pt 寸法は区別し、未確認の scale や inset を固定値として使わない。

`tabViewBottomAccessory` が Duo の縦バーにどう対応するかは、調査した公式資料では明示を確認できていない。既存ドックの位置・placement・キーボードとの関係を工程 1 で実測し、適応方法を決める。

複数 scene は既存の対応範囲を先に確認する。表示状態は scene ごとに所有し、App が所有する再生モデルの共有関係は維持する。新規の複数プレイヤー、ヒンジ角による再生操作、外側画面への追加 UI は今回の計画に含めない。

## 実装記録（2026 年 10 月 4 日）

この節は、上記の計画に沿って行った実装と検証を記録する。調査時点の基準は `3a8d74d7778fc2dd5440b095763a9f3313133b96`。アプリの変更は作業ツリーに反映し、公開リリースや実機での検証は行っていない。

### 実装した表示と状態管理

`MainView` の構成を端末の `.phone` 判定から horizontal size class と局所寸法による判定へ変更した。compact は既存のタブ・再生ドック・デッキ、regular はサイドバー・一覧・歌詞／情報・シークバー・下部パネルを使う。iOS のサイドバーは基準 200 pt。一覧と詳細の領域に幅 620 pt・高さ 300 pt 以上があるときは幅 240 pt の詳細を横に置く。最大文字サイズや狭い領域では詳細をシートに移し、高さ 430 pt 未満では EQ も呼び出し式にする。保存済みの表示設定は書き換えない。

下部の iOS パネルは、LED と操作群の必要幅から配分と段組を決める。再生・調整・音量・シークの操作領域を 44 pt 以上にし、空間が足りない場合はスクロールで操作を残す。iOS 27.1 の active な division／occlusion と margins を局所座標で避ける。デッキの Display ページに置く `ArrangementView` は NavigationStack の内側、各 ScrollView の外側に限定した。標準バーには適合する toolbar group の縦配置優先を指定した。iOS 27.0 の fallback と macOS の従来の寸法・ネイティブ操作を保つ。

レイアウト分岐の上に `LibraryBrowsingState` を保持し、分類、分類内のグループ、プレイリストの経路、検索・フィルター・ソート、選択、複数編集、可視項目のスクロール位置を共有する。情報・歌詞・複数編集・設定・書き出し名・inline アートワーク拡大は安定した親から提示する。アートワークや編集の対象がライブラリから削除された場合は保留対象も解除する。アルバム内の再生順を compact／expanded で共通化し、分類内の書き出しも現在表示しているグループだけを対象にした。

二軸スクロールの一覧は初期位置と項目復元を `.topLeading` にした。`.top` で幅の広い行の横中央まで合わせると、先頭の曲名列が表示領域の左へ隠れるためである。

`PlayerViewModel` は開閉で作り直さない。シークは開始時の項目 ID と再生世代を照合し、停止・項目切り替え・同じ曲の再読み込み・失敗後の古い完了を拒否する。動画の読み込み完了にも世代を照合する。音声エンジンのリセットは動画の読み込みを無効にしない。後者は修正前の失敗と修正後の成功を単体テストで確認した。

共有の一時ファイルは `SharedExportSession` が所有する。activity controller の解体と共有完了を分け、解体時にはファイルを保持する。再提示後の古い completion は提示 ID で拒否する。共有画面がシステムによって閉じられた場合は、もう一度 Export を選ぶと既存の出力を共有できる。名前入力は iOS の標準 NavigationStack とツールバーへ移し、キーボード表示中も Cancel／Export に到達できるようにした。

README と iPhone の説明を日英で更新し、`docs/iphone-duo.md` と `docs/iphone-duo.ja.md` に配置・状態所有・再現手順をまとめた。CI は各コマンドの `DEVELOPER_DIR` を使って iOS 27.1 以降の SDK を持つ Xcode を選ぶ。端末名や未確認の Info.plist キーは追加していない。SwiftLint の baseline は変更していない。

### 実測した Duo の表示

Xcode 27.1 Beta（27A9269）、iOS 27.1 Simulator、macOS 27.0.1 を使用した。下表は物理解像度ではなく `MainView` の content 領域の pt 寸法である。標準バーと safe area によって、シーン全体の寸法より小さくなる。

| 実際の姿勢・表示 | content 領域 | size class | 観測 |
| --- | --- | --- | --- |
| Open・横長 | 867 × 635 pt | regular／regular | サイドバー・一覧・右詳細を同時表示。下にシークと LED／操作。bottom inset 34 pt、trailing inset 84 pt |
| Open・縦長 | 669 × 835 pt | regular／regular | 詳細は呼び出し式。補助パネルを縮退。top inset 82 pt、bottom inset 34 pt |
| Closed・縦長 | 382 × 644 pt | compact／regular | タブ・再生ドックへ切り替え。division は空。縦バーによる trailing inset 84 pt |
| Closed・横長 | 594 × 432 pt | compact／compact | compact を維持。標準タブバーは縦配置 |
| Book・横長 | 867 × 635 pt | regular／regular | active division は x 455.5 pt・幅 40 pt・高さ 669 pt、左右 margins 各 20 pt |

これらの値は観測例であり、レイアウト条件に埋め込んでいない。active 状態は `.includeInactive` で取得した region から明示的に絞る。

### 検証結果

| 検証 | 結果と範囲 |
| --- | --- |
| iOS 27.1 SDK／macOS ビルド | 成功。Duo Simulator 向けと通常 iPhone／iPad の iOS 27.0 runtime 向けもコンパイル可能。macOS は Xcode 27.1 Beta と 27.0 の両方でビルド・リンク成功 |
| 最終の関連単体テスト | 48 test definitions・parameter を含む 60 実行が成功。LibraryLayoutPolicy、LibraryBrowsingState、AdaptiveBottomPanel、PlayerPlaybackGeneration、SharedExportSession、PlayerPlaybackState、Localization |
| 既存の関連回帰テスト | PlayerViewModel、ライブラリ projection／検索・ソート、遅延歌詞、設定、列表示などの対象試験が成功。MusicAnalysis と EditableMetadataDraftCancellation も成功 |
| 変換・キャンセル | `TransformedExportCancellationTests` は `-parallel-testing-enabled NO` で 10 definitions・14 実行が成功。既定の並列では renderer の 5 秒 gate が期限切れになる。無変更の基準 HEAD でも同じ並列失敗を再現し、基準と現行の逐次実行は両方成功した。今回の UI 差分を必要原因としない既存の試験条件の問題 |
| 通常 iPhone・iOS 27.0 | UI 7 件成功。日英のデッキ、キーボード表示中の日英の書き出し名、共有、設定と複数編集、デッキを閉じた後の遅延 AAC 結果 |
| iPad・iPadOS 27.0 | 標準レイアウト・設定と最大アクセシビリティ文字での UI 2 件、実際の UIActivityViewController 解体／再生成による出力保持の単体 1 件が成功 |
| Duo の通常操作 | expanded 設定と、検索で絞った compact プレイリスト内の曲移動の UI 試験が成功。実画面で 3 列と先頭の曲名列・再生 LED を確認 |
| Duo の実開閉・音声再生 | Open→Closed→Book→Open を Device Hub で操作。DEBUG の可聴 fixture を一度だけ再生し、毎秒の状態を記録。同一項目 ID、3 曲の queue、generation 1、pitch 0、rate 1、volume 0.75、playing true を保持。Closed 61.4 秒→Book 90.2 秒→Open 114.2 秒へ進行し、左右 RMS は各姿勢で約 0.574〜0.575。実際の compact／regular と division の active 状態の変化も同じログで確認。Track 1 の 174 サンプルでは同一対象・設定を保持し、時刻は単調増加した |
| Duo の実回転・音声再生 | Device Hub の実回転で 669 × 835 pt→867 × 635 pt の変化を確認。同一 Track 2・generation 2 と正の左右 RMS を保持。Track 1→2 の自然曲送りは 180 秒の終端で回転前に発生したもので、回転による再読み込みではない |
| lint・差分 | `scripts/lint.sh --quiet` と `git diff --check` 成功。既存 warning は残るが、新しい UI ファイルの違反や baseline 追加はない |

開閉の音声確認は、自動 UI runner の入力制約を避けるため、DEBUG 専用の `--ui-testing-duo-autoplay-probe` を使った。`--ui-testing-phone-layout` と併用した場合だけ fixture の先頭曲を一度再生し、毎秒 JSON を stdout に出す。`--ui-testing-audible-layout` と `--ui-testing-duo-long-playback` で可聴音声 180 秒を生成する。通常の起動と Release ビルドには影響しない。これは実際の開閉による再生状態と出力の確認であり、UI からの再生開始操作を確認する試験とは区別する。

### 残る検証条件とテスト環境の制約

Xcode 27.1 Beta の Duo Simulator は、`XCUIDevice.orientation` が成功を通知しても実表示が回転しない場合があった。実表示と accessibility 座標の不一致を避け、interactive モードではこの代入を行わず Device Hub の実回転を待つ。標準 toolbar の overflow menu は元の accessibility identifier を保持しないため、UI 試験では native menu の label も使う。

Device Hub の CUA 操作は UI runner の待機中に `noWindowsAvailable` や古い element ID のエラーになる場合があり、折り姿勢の UI 試験は成功としていない。Duo の実キーボード入力中の歌詞・書き出し名草稿の開閉、分類内の開閉と閲覧位置、動画・全画面表示、Files provider 選択中、変換中、一時停止中・停止中の実開閉は、追加の実操作確認が必要である。状態対応・対象削除・共有 controller の再生成・古いシーク対象の拒否は単体試験で確認した範囲とする。

macOS の対象 UI 2 件は、Xcode 27.1 Beta と 27.0 の両方で runner が接続前に約 332〜336 秒で終了し、TestCase 自体を開始できなかった。OS 権限や署名設定の変更は行っていない。macOS のビルド・単体テスト成功を UI 操作の成功とは扱わない。

Duo 実機での可聴音切れ、AirPlay、左右の Split View・動画との上下分割、内側カメラ使用中の occlusion、VoiceOver／Reduce Motion／Transparency、Instruments の MainActor・hitches 計測は未実施。予約領域の矩形計算は単体試験を通したが、これらの実表示条件の代わりにはならない。

最終の Open 横長画像は作業環境の `.build/DuoValidation/iphone-duo-open-landscape.png`、実姿勢と再生の診断ログは `duo-probe-closed.log`／`duo-probe-book.log`／`duo-probe-open-restored.log` に保存した。再現のコマンドと追加の確認方法は日英の Duo ドキュメントを参照する。

## 展開した再生画面のデザイン変更（2026 年 10 月 4 日）

この節は `8baed34`（iPhone duo 対応）を基準にした追加変更の記録である。上の初期実装の結果とは分けて記録する。アプリの変更は作業ツリーに反映した。

### 配置と適用範囲

横向きの再生パネルは、安全な領域の右 50% を LED、左 50% を操作部に割り当てる。左側の音量を幅 188 pt 以下・高さ 44 pt の横一列にし、再生・調整ボタンとメーターの余白を詰めた。幅が不足する場合は操作列を増やし、スクロールで操作を残す。

縦向きは再生中心の画面にする。画面上半分を幅いっぱいの上下 2 段に等分し、上段に LED、下段にメーターとランプを配置する。画面下半分はシーク・再生・音量・調整・画面移動の操作部である。これは Open と Book の両方に適用する。Book では active な横方向の division と margins を境界にし、表示部をヒンジより上、操作部を下に収める。Library ボタンで同じ View 内の一覧へ切り替え、Close で再生画面へ戻る。

機種名や物理ピクセル数は条件に使わない。regular size class と、inactive も含めた division の有無で展開した Duo の機能を判定する。展開した Duo の表示では保存済みの Classic／LED 左配置よりこの配置を優先するが、保存値は上書きしない。iPad と macOS の設定選択は維持する。

Closed で Now Playing を開いたまま展開する経路も調べ、全画面デッキの Display ページに同じ縦・横の構成を適用した。ページ・編集シート・全画面表示の所有者を維持し、ミュート／ミュート解除と出力先（AirPlay）選択も残した。レイアウト変更で PlayerViewModel を再生成したり再読み込みしたりしない。

最終の手動確認で、Portrait 起動→Landscape の実回転後に、再生は続いているのに一覧が空になるケースを再現した。縦横それぞれの枝に付けた LibraryListUpdates が同じ listProjection を所有し、古い枝の onDisappear が新しい枝の更新を cancel し得る構成だった。cancel は入力・スナップショット・表示項目を消すため、次の入力変更まで空の一覧が残る。更新 modifier を縦横の分岐より上の共通親に 1 つだけ置き、同じ原因が各枝で起きる配置を除いた。キャンセルと再計算の所有者は View の切り替えより長く保つ必要がある。

### 今回の確認結果

Xcode 27.1 Beta（27A9269）、Duo の iOS 27.1 Simulator を使用した。UI テストは Device Hub で実際の向き・姿勢を選んでから実行し、XCTest の向きの通知では代用していない。以下の Duo 3 実行は skip ではなく成功である。

| 確認 | 結果 |
| --- | --- |
| Open・Landscape | `testLandscapeLEDConsumesRightHalf` 成功。root の content 幅 867 pt に対し LED と操作部は各 433.5 pt。右配置、隣接、高さの一致、音量幅、44 pt の再生・調整・音量・ミュートボタンを確認 |
| Open・Portrait | `testPortraitVisualsStayAboveControlsAndLibraryReturns` 成功。content は 669 × 835 pt。上半分の LED とメーターを各 208.75 pt、下半分を操作部に割り当てることを確認 |
| Book・Portrait | 同じ Portrait ケースが成功。division は y 373.5 pt・高さ 40 pt、上下 margins 各 20 pt。表示部は y 353.5 pt まで、操作部は y 433.5 pt から配置。LED とメーターは表示部を等分 |
| 一覧・設定と再生 | Open／Book の両方で Library→Close、Settings→Close を UI 操作。同じ項目 ID・queue・generation・volume・pitch・rate、playing true、時刻の進行と正の左右 RMS を確認 |
| 実回転後の一覧 | `testLibrarySurvivesRealRotationFromPortrait` 成功。Portrait→Landscape→Portrait を Device Hub で操作し、横向きの一覧と縦向きから開いた Library の両方に同じ fixture の曲があること、同じ項目・queue・generation と再生状態を確認 |
| 共通デッキの展開経路 | Closed の Now Playing→Open を手動操作し、全画面デッキの横向き表示を確認。そのまま Portrait／Book へ変えた画面も確認。一覧更新の修正後は Closed の Now Playing→Open Portrait→Library→Close も操作し、3 曲の一覧と再生画面への復帰を確認 |
| 関連単体テスト | AdaptiveBottomPanel、DuoPortraitPlayerLayout、LibraryBrowsingState、LibraryLayoutPolicy の 33 test definitions・4 suites が成功。幅の境界、追加の出力操作列、ヒンジとカメラの矩形、既存の状態対応を確認 |
| 既存プラットフォーム | macOS ビルド・上記単体テストが成功。iPhone 17e の iOS 27.0 で `testEnglishDarkDeck`、iPad Pro 11-inch の iPadOS 27.0 で `testMainScreenAndSettingsKeepTabletLayout` が成功。一覧更新の所有者を移した後も macOS ビルド・33 単体テストと iPad の UI を再実行し成功 |
| lint・差分 | `scripts/lint.sh --quiet`、`git diff --check` 成功。既存 warning 42 件、新しい違反や baseline 追加なし |

Portrait の Close は、Button の外側だけに高さを付ける実装ではアクセシビリティの操作領域が約 20.3 pt だった。テストの失敗を確認後、ラベルの内側で 44 pt の高さと contentShape を確保し、実際の操作とフレームの再検証が成功した。

パネルの配分は、割り当てた frame に付けた GeometryReader のグローバル座標を使って検証する。SwiftUI のアクセシビリティグループの矩形は、clipped な子要素の範囲まで含むことがあり、領域の幅を測る根拠にはできなかった。DEBUG かつ `--ui-testing-duo-layout` の起動に限って、`<regionID>Metrics` に `x/y/width/height` を返す。通常表示と Release には診断要素を出さない。ボタンのタッチ領域は個々のアクセシビリティフレームで確認する。

最終結果は `/private/tmp/DuoRedesignLandscapeMeasuredUITests.xcresult`、`DuoRedesignPortraitMeasuredOpenUITests.xcresult`、`DuoRedesignPortraitMeasuredBookUITests.xcresult`、`DuoRedesignLibraryRotationUIComplete.xcresult`、`DuoRedesignRotationFixUnitTests.xcresult`、`DuoRedesignIPhoneRegression.xcresult`、`DuoRedesignIPadRotationFixRegression.xcresult` に保存した。画面画像とテスト添付資料は `.build/DuoDesignValidation/` に保存する。展開画面を simctl で撮影するときは `io <device> enumerate` で表示先を確認する。この環境では `screenshot --display=LCD-1` を指定する。既定の LCD は外側画面であり、展開中は黒い画像になる。再現方法は日英の `docs/iphone-duo` を参照する。

実回転の最初の試行では、Landscape の一覧保持まで成功したが、Device Hub の一時的な `noWindowsAvailable` と再取得の遅延により Portrait に戻す操作が 45 秒の待機期限を超えた。往復ケースだけ操作者の待機を 120 秒にして再実行し、両方向と一覧操作の最後まで成功した。ほかの回転ケースの待機時間は変更していない。

今回の集中 UI テストは、root の安全領域と画面座標が一致する Open／Book を対象にした。領域内に active な occlusion がある場合、複数または横方向以外の active division がある場合は別ケースが必要であり、skip する。これらの矩形処理は単体テストの確認範囲にとどめる。実機での音切れ、実際の AirPlay 接続、VoiceOver と最大文字での全操作は今回の確認には含めない。毎秒の再生診断と正の RMS だけで実機の可聴品質を確認済みとはしない。

## 音量行と出力ボタンの外観修正（2026 年 10 月 4 日）

この節は `9a92622`（デザインアップデート）を基準にした追加変更の記録である。前節の幅 188 pt 以下という音量行の制約を撤去し、展開した Duo の縦横で音量バーが残りの幅を使うようにした。ミュートと出力先のボタンは 44 × 44 pt を維持し、音量行の右端に固定する。ボタン群の幅を固定し、音量側に `.frame(maxWidth: .infinity)` を付けることで、左右に余った空間をバーへ配分する。ボタン同士の間隔とパネルの内側余白は残す。

展開した操作部は通常 iPhone の丸いミュートボタンを共用せず、音量の増減と同じ四角い部品を使う。背景は既存の `normalButtonFill`、角丸 3 pt、輪郭線 1 pt、影は半径 2 pt・下方向 1 pt とし、出力先にも同じ装飾を付けた。音量増減の長押し反復は維持し、ミュートには反復を付けない。既存の Mute／Unmute と音量値のアクセシビリティ文言を使い、日英の Duo ドキュメントも更新した。

出力先は既存の `IPhoneRoutePicker`／`AVRoutePickerView` を使い続ける。Apple の仕様では、このビュー自体がボタンであり、タップでシステムの受信機選択を提示する。そのため新たな Button や独自ジェスチャーで囲まず、SwiftUI の背景・輪郭・影だけを足す。輪郭 overlay は `.allowsHitTesting(false)`、アクセシビリティは `.contain` とし、内部の標準操作を残した。[AVRoutePickerView の仕様](https://developer.apple.com/documentation/avkit/avroutepickerview)

適用先は `AdaptiveBottomControlsView` を使う root の展開画面と全画面デッキである。通常 iPhone／Closed の円形コントロールと macOS の操作部は変更していない。iPad の `.ledHalf` 表示も同じ部品を使うため、音量幅と音量増減の影が反映される。

### 修正後の確認

Xcode 27.1 Beta（27A9269）を使用した。Duo の UI テストは Device Hub で実際の向き・姿勢を選んでから実行した。

| 確認 | 結果と範囲 |
| --- | --- |
| Duo Open・Landscape | `testLandscapeLEDConsumesRightHalf` 成功（24.434 秒）。LED の右半分配置、音量行の左右端、音量→ミュート→出力先の間隔、44 pt のボタンとスライダーを確認 |
| Duo Book・Portrait | `testPortraitVisualsStayAboveControlsAndLibraryReturns` 成功（31.212 秒）。上半分の LED／メーターと下半分の操作部、音量行の左右端と間隔、44 pt の操作領域、Library／Settings からの復帰と再生状態を確認 |
| 関連単体テスト | `AdaptiveBottomPanelTests` の 13 tests・1 suite が成功。幅の境界と操作行の配分を確認 |
| macOS | ビルド成功 |
| lint・差分 | `scripts/lint.sh --quiet` と `git diff --check` 成功。既存 warning 42 件。baseline 変更なし |

Book の小数座標では 44 pt のフレームが `43.99999999999999` と返ることがあった。UI テストの最小寸法判定に 0.001 pt の浮動小数点誤差許容を加えた。実装のフレームと 44 pt の目標寸法は変更していない。音量行の幅は従来の上限検証から、パネルの内側左端・右端と各操作の間隔を検証する方式へ変えた。

手動操作では Book・Portrait のミュート／解除と、伸ばした音量バーの左端 0・右端 1 を再生状態ログで確認した。Open・Landscape／Portrait の画面も確認し、終了時には確認用再生を一時停止した。標準の AirPlay ボタンがアクセシビリティ階層内に残ることも確認した。ただしシミュレーターでボタンを押しても受信機選択画面は表示されず、装飾を変更していない Closed の同じ標準ボタンでも同様だった。この比較だけでは原因は確定できず、受信機選択画面の提示と実機の AirPlay 接続は未確認である。

結果は `/private/tmp/DuoControlsPolishLandscapeUITests.xcresult`、`DuoControlsPolishPortraitUIComplete.xcresult`、`DuoControlsPolishUnitTestsComplete.xcresult` に保存した。出力先の 44 pt フレームやアクセシビリティ階層の検証は、受信機選択画面の提示や実際の AirPlay 接続の確認とは区別する。

## PR #21 の検索・閲覧状態・一括編集のレビュー対応（2026-10-04）

比較元は [PR #21](https://github.com/log5r/simple-media-player/pull/21) の `8e693a537e888d1c80bd283313f9caab469f92df`、修正は [`8803ace`](https://github.com/log5r/simple-media-player/commit/8803ace)。追加された3件の指摘はいずれもコードと再現条件に合致していた。

### Search タブの条件の適用範囲

[検索条件の指摘](https://github.com/log5r/simple-media-player/pull/21#discussion_r4175589760)では、Search に入力した検索語や詳細フィルタが、Library・分類・Videos・Playlists の一覧にも適用されていた。これらのタブには検索条件の入力欄や有効な条件の表示がないため、タブを切り替えると曲が理由なく消えたように見える。

共通の一覧生成処理に `isSearch` を戻し、Search の呼び出しだけで保存した検索語とフィルタを渡す。その他の一覧には空条件を渡す。検索条件自体は閲覧状態に保持するため、Search に戻ると以前の検索結果を再表示できる。iPad・macOS の検索欄を持つ詳細一覧の処理は変更していない。

### プレイリストのルートと共有選択

[選択状態の指摘](https://github.com/log5r/simple-media-player/pull/21#discussion_r4175589765)では、プレイリストから戻ってナビゲーション経路が空になっても、共有選択が前のプレイリストを指したままだった。コンパクト表示ではルート一覧が見える一方、展開表示では共有選択から前のプレイリストを再表示する。

プレイリスト経路から選択を設定する処理を共通化し、空経路の場合は既存の削除時と同じ `.library(.allSongs)` に戻す。この処理を「戻る」操作と保存経路のない Playlists タブの選択に適用する。Library 側の保存経路は維持し、そのタブに戻った際に以前の分類とグループを復元する。

### 一部削除された一括編集の対象

[一括編集の指摘](https://github.com/log5r/simple-media-player/pull/21#discussion_r4175589771)では、対象が全件削除された場合にだけ編集セッションを閉じていた。別の scene から一部を削除した場合、セッションに削除済みモデルが残り、選択件数と保存対象も古いままになる。

対象が1件でもライブラリから消えたら編集セッションを閉じる。macOS と iOS の編集シートは対象配列を値として受け取るため、セッションを終了することで画面内に保持した対象も破棄する。削除の判断には全ライブラリの Query を使い、検索やレイアウト変更によって一覧の射影が一時的に空になっても編集セッションを終了しない。シート終了時には既存の処理で複数選択をリセットする。

### 回帰確認と確認範囲

Xcode 27.1 Beta（27A9269）を使用した。macOS の関連単体テスト33件が成功し、選択状態・検索とソート・一覧の非同期更新を確認した。追加した3件の状態テストは、比較元の実装に戻すと共有選択の残留2件と一括編集セッションの残留1件で失敗し、修正後は成功した。

検索語の UI 回帰テストも比較元で実行した。Search で1曲に絞ってから All Songs に切り替えると Track 1 が存在せず失敗し、修正後は全3曲を確認できた。詳細フィルタでも、All Songs・Albums のグループ・Playlist で全3曲を表示し、Search に戻った際の条件と結果の保持を確認した。

共通状態の単体テスト15件は、iPhone Duo（iOS 27.1）と iPad Pro 11-inch（M5、iOS 27.0）の双方で成功した。Duo の対象 UI テスト4件もすべて成功し、検索語・詳細フィルタの適用範囲と条件保持、検索後のプレイリスト並べ替え、プレイリストから実際に戻った後の共有選択・空経路・タブの維持を確認した。macOS・iOS のアプリ本体とテストターゲットのビルドも成功した。

再確認では、macOS に `LibraryBrowsingStateTests`・`LibrarySearchAndSortTests`・`LibraryListProjectionTests`、iPhone／iPad に `LibraryBrowsingStateTests` を指定する。Duo の UI は `IPhoneSearchScopeUITests` と `DuoBrowsingUITests/testCompactPlaylistMovesTheDisplayedTrackAfterSearching`・`testCompactPlaylistBackClearsTheExpandedDestination` を指定する。テストを含む修正コミットから `xcodebuild test` を実行し、`-parallel-testing-enabled NO -collect-test-diagnostics never` を使用した。

SwiftLint 0.65.1 は変更した5ファイルで指摘0件。全体ではエラー0件・変更していないファイルの既存警告42件で、baseline は変更していない。差分と関連呼び出し元の独立レビュー、および `git diff --check` も行った。

初回の既存プレイリスト並べ替えテストは、実際の一覧操作に入る前のシミュレータ回転確認で失敗した。コンパクト表示を強制するケースでは回転が検証条件に不要なため、このケースだけ回転の前提を外した。展開表示の回転検証は維持している。初回のテスト終了後に Xcode が診断収集で待機したため、その実行を中断し、以後は `-collect-test-diagnostics never` で実行した。

動画を含む検索スコープの UI 試験、別 scene での実削除によるシート終了、実機での開閉は未検証。Videos は空条件を渡す共通処理の呼び出し元として確認した。一括編集の Apply 開始後に削除が競合する場合は今回の修正範囲に含めていない。保存 Task はシートを閉じた後も継続する既存の処理であり、今回のセッション終了を保存処理のキャンセル確認として扱わない。

## PR #21 の追加点検と回帰修正（2026-10-04）

レビュー対応後の `8803ace` と PR の比較元 `main` を使い、共有閲覧状態、レイアウトの切り替え、再生・シーク、編集・インポート・書き出しの呼び出し元を追加点検した。iOS 27.1 の新 API は採用 SDK の Swift interface と可用性ガードを照合した。追加で確認した4件の原因と修正を記録する。修正は [`94e3f44`](https://github.com/log5r/simple-media-player/commit/94e3f44)。

### タブが変わる際の一覧操作状態

Search と空の Playlists ルートは、共有選択として `.library(.allSongs)` を使う。そこから展開表示のサイドバーで All Songs を選ぶと、選択値が同じという理由で操作状態をリセットせず、前の画面の選択・スクロール位置・複数編集モードが残っていた。`select` は選択値とグループに加え、変更前後の `phoneTab` も比較する。Search と Playlists の2ケースで、選択値を維持したまま表示先が変わる条件をテストした。

### プレイリスト削除と独立した Library 経路

Library に Artist のグループを保存してから Playlists に移り、現在のプレイリストを削除すると、削除処理の `select(.library(.allSongs))` が無関係な `libraryPath` まで上書きしていた。削除対象の選択・プレイリスト経路・操作状態だけを更新し、Library の保存経路を維持する。直接削除と全 Query の ID から検出する削除の両方で、Library に戻った際に以前のグループを復元できることを確認した。

### 全項目が消えた分類グループ

保存したアルバム・アーティスト・ジャンルの全曲を削除した場合、コンパクト表示のナビゲーション経路と共有グループが残っていた。子画面が消えてから展開表示の AlbumBrowser が初めて表示される経路では、子の非初期 `onChange` では失効処理に到達できず、保存したタイトル・再生キューと表示内容が食い違う。

安定した親の MainView で、保存グループが全ライブラリに存在するかを初期表示から監視する。分類一覧は音声だけを含むため、同名の動画が残ってもグループの生存と見なさない。現在のグループが消えたら分類へ戻して操作状態をリセットし、別タブを表示中なら Library の保存経路だけを修正する。除去を適用する時点でも同じグループが経路に存在するかを確認し、新しく開いたグループを古い判定で閉じない。検索の一時的な射影を全削除の根拠に使わない。AlbumBrowser の既存の検索結果変更による選択解除とは別の検証である。

専用テストは3分類を対象とし、全ライブラリが空・別グループが残存・同名の動画だけが残存する削除、Playlist／Search 表示中の削除、検索条件下での生存、最後の項目の分類名変更、古い除去判定の適用を確認する。ID が変わらない名称変更でも消失を検出する。

### 遅れた音声エラーと現在の動画読み込み

音声から動画に切り替えた後、以前の音声エンジンのエラーが MainActor へ届くことがある。今回の PR が加えた `playbackGeneration` をそのエラーが進めると、現在の動画読み込みの完了が世代不一致で破棄され、再生を開始できない。音声エラーの適用は音声モードに限定し、現在の動画の世代と再生状態を変更しない。現在の音声のエラー処理は維持する。

テストでは動画の読み込みを continuation で保留し、読み込み開始後に古い音声エラーを渡してから完了させる。完了前後の世代、対象 ID、エラー表示、再生開始回数を確認し、動画再生開始後の音声エラーも無視することを確認した。実際の音声エラー発生と通知の遅延をシミュレータで偶然起こす試験ではない。

### 検証結果と再確認方法

Xcode 27.1 Beta を使用した。タブ変更・プレイリスト削除・遅れた音声エラーの追加テストは、該当箇所だけを修正前に戻すとそれぞれ失敗し、修正後は成功した。タブ変更は2例で8個、プレイリスト削除は2例で6個、動画読み込みは8個の期待値が修正前に失敗した。

グループ削除は UI でも修正前の失敗を確認した。MainView の新しい監視処理だけを外し、コンパクト表示で Albums→Layout Album と開いて、確認ダイアログを通して全3曲を削除した。全行が消えた後も共有 `groupName` が残り、分類への復帰を待つテストが失敗した。このケースは同じ scene の Query 更新を使うため、別 scene からの実削除・レイアウト変更との競合の実行確認とは区別する。

| 環境 | 確認結果 |
| --- | --- |
| macOS | 関連112 tests・15 suites 成功。閲覧状態、グループ失効、再生状態と世代、一覧の射影・検索・ソート・削除、レイアウト判定、アルバム・プレイリスト、共有書き出し、歌詞と編集キャンセルを対象 |
| iPhone Duo／iOS 27.1 | 関連98 tests・13 suites 成功。macOS と共通の閲覧・再生・レイアウト・共有書き出し等を対象 |
| iPad Pro 11-inch（M5）／iOS 27.0 | 閲覧状態、グループ失効、再生状態と世代の36 tests・4 suites 成功 |
| Duo の対象 UI | 4ケース成功。アルバム全曲削除後の Albums 復帰、プレイリストから戻る共有状態、検索語・詳細フィルタのスコープと条件保持を確認 |
| lint・差分 | 全体42警告・エラー0。追加点検前と警告のファイル・ルールの組は同じで、新しい違反と baseline 追加はない。`git diff --check` 成功 |

lint で追加テストの型が長さの上限を超えたため、同じファイルの extension に分けて解消した。整理後も macOS の閲覧状態17 tests と iPad の上記36 tests で、追加のテストが検出・実行されることを確認した。

再確認には `LibraryBrowsingStateTests`・`LibraryBrowsingGroupInvalidationTests`・`PlayerPlaybackGenerationTests`・`PlayerPlaybackStateTests` を指定する。広い回帰確認では上表の関連 suites を追加し、`xcodebuild test -parallel-testing-enabled NO -collect-test-diagnostics never` を使う。今回の結果は `.build/pr21-extra-mac.xcresult`・`pr21-extra-duo.xcresult`・`pr21-extra-ipad.xcresult`、修正前の比較は `.build/pr21-extra-before-state.xcresult`・`pr21-extra-before-playlist.xcresult`・`pr21-extra-before-player.xcresult` に保存した。

削除 UI は修正後に成功し、共有グループの解除・保存経路・選択・タブと Albums のナビゲーションタイトルを確認した。対象は `DuoBrowsingUITests/testCompactDeletingTheLastAlbumTrackReturnsToAlbums`・`testCompactPlaylistBackClearsTheExpandedDestination` と `IPhoneSearchScopeUITests` である。結果は `.build/pr21-extra-duo-ui.xcresult` と `pr21-extra-query-ui-final.xcresult`、削除の修正前比較は `pr21-extra-before-group-ui.xcresult` に保存した。

最初の4ケースの実行では3ケースが成功したが、検索語のケースは検索結果の検証に入る前にキーボードの Search ボタンを操作できず失敗した。Simulator がボタンを画面外の座標として返し、アクセシビリティの scroll-to-visible に失敗したためである。検索欄へ Return を入力して同じ検索確定操作を行うようテストの helper を変更し、そのケースを再実行して成功した。アプリの検索処理には追加変更していない。

別 scene での実削除からレイアウトを切り替える操作、実機の開閉、ライブラリが非常に大きい場合の応答性は、この追加点検では実測していない。グループの生存判定は保存経路がある場合のメタデータ比較であり、同期ファイル I/O・メディア解析・明示ロックは呼び出していない。世代テストの成功を実機での音切れや通知遅延の検証として扱わない。

## PR #21 の Details ページ選択のレビュー対応（2026-10-04）

比較元は `94e3f44`。[Details シートの指摘](https://github.com/log5r/simple-media-player/pull/21#discussion_r4175991499)は妥当だった。iOS の inline Details は共有 `panelContent` を使う一方、`IOSLibraryPresentations` のシートは `LyricsPanelView` のローカルな `.lyrics` を使っていた。そのため inline の Information 選択をシートに引き継がず、シートで選んだページも共有状態へ反映しない。修正は [`36b2910`](https://github.com/log5r/simple-media-player/commit/36b2910)。

Details の `LyricsPanelView` にページ選択の Binding を渡し、Picker と本文の表示条件を同じ Binding から取得する。`browsingState` 全体は渡さない。全体を渡すと、シート内からの情報・歌詞編集、画像拡大も root の別シートへ要求する経路に変わるためである。Details 自身は安定した親のシートであり、内部の編集シートと popover の提示元を維持したまま、ページ選択だけを共有できる。情報編集から戻った後の再読み込みも既存のローカル `onDismiss` を使う。

全3箇所の `LyricsPanelView` 呼び出し元を点検した。iOS の inline は従来どおり共有閲覧状態を使い、macOS はローカル選択を維持する。全画面デッキは親が `.lyrics`／`.information` を固定して渡し、独立したページ選択を所有する。同種の未伝達は見つからなかった。シート・全画面の提示元、情報と歌詞の編集、画像プレビュー、読み込みの項目・世代検証も独立して点検し、追加の確定した新規不具合は見つからなかった。

### 回帰確認

`DetailsSheetUITests` を追加し、アクセシビリティ文字サイズで inline Details を使わずシート表示にする。自動再生する長いローカル音声 fixture を使い、再生を一時停止して対象を固定する。Info を選択し、情報読み込みが完了した後にシートを閉じ、共有状態の `panelContent` が Information に更新されたことと、再表示時の Picker と本文が Info のままであることを確認する。別ケースでは情報編集を開いて Close、歌詞編集を開いて Cancel を操作し、いずれも Details に戻ることを確認する。

修正前の比較では `contentSelection` の受け渡しだけを外した。Info 選択・情報表示・シート終了までは成功したが、root の `panelContent` が Lyrics のままで、Information を期待する UI テストが失敗した。比較結果は `.build/pr21-details-before-selection-ui-5.xcresult` に保存した。macOS は閲覧状態、レイアウト判定、歌詞の読み込み、メタデータ下書きのキャンセルに関する34 tests・4 suites が成功。iPad Pro 11-inch（M5、iOS 27.0）は関連20 tests・2 suites と上記 UI 2ケースが成功し、結果は `.build/pr21-details-ipad-final.xcresult` に保存した。

Details のアクセシビリティ識別子は `children: .contain` を指定したグループに付け、子の Picker の識別子を上書きしないようにする。iPad のシートは中央のポップアップとして表示され、Picker 上のドラッグでは閉じなかった。`PopoverDismissRegion` を確認して、十分な余白がある場合はシート外側をタップする。Duo ではほぼ画面全幅となり、手動座標による背景タップで閉じる操作を再現できなかった。終了要素の `isHittable` を確認し、`PopoverDismissRegion.tap()` でシステムの hit point を使うと、終了・共有状態確認・再表示が成功した。元のドラッグは Picker 上から始まっており、シート自体が操作で閉じられないことの根拠にはしない。

Duo の Simulator は XCTest の landscape 要求後も実表示が portrait のままになることがある。このテストは回転を検証しないため、診断値で実際の portrait 表示を確認した場合は XCTest の向きを portrait に合わせる。実機の開閉や回転の成功とは区別する。

Duo／iOS 27.1 でも閲覧状態とレイアウト判定の20 tests・2 suites、および最終の UI 2ケースが成功した。単体テストの結果は `.build/pr21-details-duo-final.xcresult`、終了操作の修正後に UI 2ケースをまとめて再実行した結果は `.build/pr21-details-duo-ui-verified.xcresult` に保存した。最初の UI 実行は編集の往復が成功し、選択保持のケースはシート終了操作で失敗していた。成功した最終実行と区別する。macOS の結果は `.build/pr21-details-mac.xcresult`。

最終の全体 lint は226 files で42警告・エラー0。変更前と警告のファイル・ルールと件数を照合し、新しい違反はなく、変更した4ファイルへの strict lint も0 violations。baseline は変更していない。`git diff --check` も成功した。

今回の UI 試験はアクセシビリティ文字サイズでのシート再表示と入れ子の編集画面の往復である。実機の開閉、inline からシートへ切り替わる実際のリサイズ操作、画像拡大の実操作は含めない。inline が同じ `panelContent` を使うこと、Details の画像プレビューが既存のローカル popover 経路を維持することは呼び出し元とコードで確認した。

## PR #21 の Commands と表示切替のレビュー対応（2026-10-04）

比較元は `36b2910`。[メニューの表示切替の指摘](https://github.com/log5r/simple-media-player/pull/21#discussion_r4176148808)は妥当だった。`AppMenuCommands` は macOS に限定されず、iOS の展開表示でも `DetailAreaView` が提供する `AppMenuActions` を使う。Details／Equalizer のコマンドだけが inline 用の設定値を直接反転していたため、幅・高さ・アクセシビリティ文字サイズによって inline 表示が許可されない場合、ショートカットを押しても何も表示しない。修正は [`6a48030`](https://github.com/log5r/simple-media-player/commit/6a48030)。

Commands をツールバーと同じ `toggleDetails()`／`toggleEqualizer()` に接続する。Commands の Show／Hide 判定にはシートの提示状態も含め、切替関数は提示中のシートを先に閉じる。シートの提示中に inline の可否が変わっても、Hide が背後の設定変更にならないようにする。macOS は従来どおり inline の設定値を切り替える。

### コンパクト表示の iPad のメニュー提供元

追加点検で、コンパクトになった iPad に `AppMenuActions`・情報表示・AAC 変換の提供元がないことを確認した。PR の `MainView` は端末種別ではなく size class で `IPhoneLibraryView` を使う一方、再生 Commands の代替処理は phone に限定されていた。現在曲があっても iPad の Space／Command+左右キーが無効になり、選択項目の情報表示やライブラリ操作も無効になる。

コンパクトの根と表示中の一覧に、既存の操作先を使う Commands の提供元を置く。一覧では既存の非同期 projection とグループの再生キューを再利用し、新しい同期ソートや I/O を加えない。情報表示・AAC 変換は表示中の projection に選択 ID が存在するか、動画・編集・提示状態の条件を確認し、操作を適用する時点でも確認する。

TabView が保持する別タブ、NavigationStack が保持する親カテゴリは提供元にしない。現在のタブと経路の末尾から操作対象の画面を判定し、その画面だけが scene value を提供する。操作の提供元は別のゼロサイズの view に置き、一覧・ナビゲーション・projection 自身の identity を変更しない。取得済みの callback にも現在の経路を確認する guard を置き、切替後の画面を古い操作で変更しない。

### 全画面動画から一覧へ戻る操作

全画面動画の提示元を安定した親に移したため、`player.showVideoArea` だけを false にしても `browsingState.showsVideoFullScreen` が残る。Commands の Back to List は inline・全画面のいずれも動画表示として判定し、両表示フラグを閉じる。項目・キュー・再生状態を変更する停止操作にはしない。

コンパクトへ移行した後も親の全画面フラグが残る場合は、Compact の Commands から同じ親の表示を閉じる。Deck の提示状態だけで判定しない。Deck／親の全画面表示中は、背後のライブラリから別のシートを提示する操作を無効にする。再生・曲送り・Back to List は有効に保つ。提示前に取得した callback についても、適用時の表示状態を確認する。

### 検索キーボードで Duo の Library が閉じる問題

Duo の縦向き Library で検索欄を選ぶと、キーボードを避ける root の `GeometryReader` が高さ558・幅669の横長となる。`DuoPortraitPlayerLayout.isPreferred` が false に変わり、別の desktop 分岐へ切り替わる。`onChange(of: portraitPlayer)` は `showsPortraitLibrary` を false にするため、キーボードが閉じて縦向き分岐に戻っても再生画面を表示し、開いていた Library が消える。最初のショートカット試験で Search をフォーカスした際に見つかったが、通常の検索操作でも再現する不具合である。

[`06f95c2`](https://github.com/log5r/simple-media-player/commit/06f95c2) は、背景の測定用 GeometryReader だけに `ignoresSafeArea(.keyboard)` を指定する。向きの判定にはその寸法を使い、本文は元の GeometryReader の提案とキーボード回避を維持する。測定は継続するため、回転や表示領域の変更を固定寸法で判定しない。背景と本文の扱いは Apple の [Adding a background to your view](https://developer.apple.com/documentation/swiftui/adding-a-background-to-your-view) と [ignoresSafeArea](https://developer.apple.com/documentation/swiftui/view/ignoressafearea(_:edges:)) の契約に従う。

修正前の向き判定に戻した UI 比較では、Search を選んだ後にキーボードの存在確認が失敗した。終了時の AX 記録で `duoCloseLibrary` がなく `duoShowLibrary` が現れ、Library が再生画面へ戻っていることを確認した。結果は `.build/pr21-command-duo-keyboard-before.xcresult`。修正後はキーボードの存在、本文の高さが幅より小さいこと、検索欄の hit target、検索の絞り込みを確認し、Library を表示したまま入力できた。iOS 27.1 の Search 終了ボタンは AX のラベルが小文字の `close` であり、これを押してキーボードを終了する。終了後も Library と再生中項目・キュー・読み込み世代・一時停止状態を保持した。

### 修正前との比較

アクセシビリティ文字サイズの展開 iPad で Command+Option+L／E を入力し、Details／Equalizer のシートが現れないことを確認した。比較結果は `.build/pr21-command-before-ipad-ui.xcresult`。コンパクト用の scene value の提供元だけを外した比較では、選択項目の Command+I と、現在曲に対する Space による一時停止が失敗した。比較結果は `.build/pr21-command-before-compact-ui.xcresult`。

全画面動画の比較は UI のキー入力ではなく、実際の `DetailAreaView.appMenuActions` を mock の再生サービスで呼ぶ単体テストである。動画の操作関数と visible 判定だけを修正前へ戻すと、inline 動画の有無と再生／一時停止の4条件で全画面フラグの残存等の10期待値が失敗した。比較結果は `.build/pr21-command-before-video.xcresult`。このテストの成功を、実際の全画面 view へのキー配送や実機の開閉確認として扱わない。

### 最終確認

Xcode 27.1 beta を使用した。macOS は閲覧状態17・レイアウト3・Duo の純粋なレイアウト判定5・再生状態7・再生世代6の計38 tests・5 suites が成功し、結果は `.build/pr21-command-mac-final.xcresult` に保存した。iPad Pro 11-inch（M5、iOS 27.0）と iPhone Duo（iOS 27.1）は、同じ38 tests と表示切替7 tests の計45 tests・7 suites がそれぞれ成功した。表示切替の7 tests は DetailArea の全画面から戻る操作1 test（4条件）と、Compact の画面判定・全画面復帰・提示抑止・古い経路の操作拒否6 tests である。最終の結果は iPad が `.build/pr21-command-ipad-complete.xcresult`、Duo が `.build/pr21-command-duo-complete.xcresult`。

iPad の UI は、アクセシビリティ文字サイズで Command+Option+L／E により Details と Equalizer を各2回開閉する2ケース、コンパクト表示で Space と Command+左右キーを操作する1ケース、Command+I で選択した曲の情報を開き、検索で非表示になった選択曲を開かない1ケース、プレイリストの根とアルバムカテゴリで Command+I を無効にする1ケースの計5ケースが成功した。開閉2ケースの最終結果は `.build/pr21-command-ipad-complete.xcresult`、コンパクトの再生と検索の2ケースは `.build/pr21-command-ipad-compact-final.xcresult`、根とカテゴリは `.build/pr21-command-ipad-roots-final.xcresult` に保存した。

Duo の UI は Open の縦向きで、アクセシビリティ文字サイズのツールバーから Details と Equalizer を各2回開閉する2ケースと、検索キーボードの提示・終了に伴う Library／再生状態の保持1ケースの計3ケースが成功した。3ケースをまとめた最終結果は `.build/pr21-command-duo-ui-complete.xcresult`。最初の EQ 終了操作は Library の同名 Close を選んでいたため、EQ の navigation bar 内に限定した。検索終了操作も、存在しない Cancel から記録済みの `close` に合わせた。いずれも実装側の未修正不具合と扱わず、最終結果と途中の UI ハーネスの失敗を区別する。

Duo のキー入力については、L／E に加えて、FocusedValue に依存しない既存の Command+M、別の CommandGroup に属する Command+O も作用しなかった。診断結果は `.build/pr21-command-duo-dispatch-probe.xcresult` と `.build/pr21-command-duo-group-dispatch-probe.xcresult`。キー送信が成功したという XCTest のログだけでは Commands の実行を確認できない。Apple の [CommandGroup](https://developer.apple.com/documentation/swiftui/commandgroup) は iOS でもショートカットを提供するため、iPhone 自体が未対応とは判断しない。この Simulator 環境でのキー配送は未検証として記録し、ショートカットの UI ケースは iPad に限定する。Duo では同じ表示切替 helper を呼ぶツールバーを実操作で検証した。

過去の xcresult には成功したケースと途中の UI ハーネスの失敗が混在する。最初のコンパクト情報表示ケースは Search タブの検索欄が折りたたまれていたため入力できず、検索を展開する操作を追加した。検索入力中の iPad はタブを隠すため、検索のケースを根・カテゴリのケースと分けた。根のケースが最初に失敗したのは、タブ切替でも項目選択が残ると誤って期待していたためである。既存の `resetListInteraction()` は選択を解除する。最終ケースは解除を確認してから情報表示の無効化を検証する。検索条件の変更では選択 ID が残るため、非表示となった項目に操作しないことを独立して検証した。

XCTest は一部のキー入力・検索・キーボード終了操作でアニメーション完了通知を60秒待った後に続行した。最終の期待値は成功しているが、これらの成功を応答時間の測定結果にはしない。実機の開閉、ウインドウのリサイズ、全画面動画へのキー配送、AAC 変換・書き出しのメニューからの実行は今回の UI 試験に含めない。全画面動画の再生保持と取得済み callback の拒否は mock の単体テスト、AAC・書き出し等の呼び出し先は既存経路とのコード比較で確認した。

最終の全体 lint は232 files で42警告・エラー0。変更前と警告のファイル・ルール・件数を照合し、増減はなかった。変更した11ファイルへの strict lint も0 violations。baseline は変更していない。`git diff --check` とステージ済み差分の検査も成功した。関連する呼び出し元、状態遷移、項目の削除と非同期結果の適用条件を独立して再点検し、今回修正した箇所以外の確実な新規不具合は見つからなかった。

## 2026-10-04: 検索でアルバムが非表示になった場合の共有経路

[追加レビュー 4176380225](https://github.com/log5r/simple-media-player/pull/21#discussion_r4176380225) は妥当と判断した。`AlbumBrowserView` の `items` は検索・詳細フィルター適用後の一覧である。アルバム A を閲覧中に B の曲だけが残る検索をすると、`albums.map(\.id)` の監視が A の選択を解除する。PR でローカル State を共有経路に変更したため、この解除は `closeGroup()` を通じて保存経路、複数選択、編集モード、一覧位置までリセットする。検索の解除後も A に戻れなくなる。

### 前回のセルフレビューで見落とした理由

以前の「全項目が消えた分類グループ」の調査では、未フィルターの Query による削除判定を追加し、既存の AlbumBrowser の検索結果変更による選択解除を別の検証として扱った。その際、ローカルの選択解除から共有状態の破棄へ意味が変わった setter の呼び出し元を最後まで追わなかった。この区別は不適切だった。

既存の削除判定の単体テストは、全ライブラリに残る項目を `missingLibraryGroup(in:)` に渡していた。共有状態の判定自体は正しくても、実画面の `onChange` から別の解除が起きることは検証できない。また、UI fixture の3曲は同じアルバムに属していた。全曲不一致の検索では親の `items.isEmpty` 分岐が AlbumBrowser を取り除くため、「A だけを隠して B を残す」という監視処理の発生条件を試せていなかった。

### 修正と同じ原因の点検

検索結果のアルバム ID を根拠とする解除と、選択 ID の暗黙の setter を除去した。閲覧先がある限りアルバム詳細を表示し、対応する検索結果がない間はアルバム名・戻る操作・既存の「No Media」文言を表示する。検索結果が空の間は再生操作を表示しない。明示的な戻る操作と、安定した親の全ライブラリ Query による実削除・名称変更だけが経路を解除する。

検索条件を保持したまま展開画面を初めて表示する経路も確認した。旧監視は `initial` を指定しないため、その時点では共有経路 A が残っても `selectedAlbum == nil` を理由に B のグリッドを表示していた。今回の閲覧先 ID を優先する分岐は、この初期表示の不整合も防ぐ。

親の `MediaListView` も選択グループを空一覧判定より先に扱う。これによりアルバム・アーティスト・ジャンルの検索結果が全体として空の場合と、別グループの結果だけが残る場合の両方で戻る操作を維持する。

コミット前に、検索結果の更新・投影の cancel・画面の `onDisappear`・シートの setter・項目とプレイリストの retain から共有状態を書き換える経路を点検した。MainView の項目・プレイリスト・グループ失効判定は全 Query、compact の複数選択 retain も親の全項目を入力としており、検索結果を削除と誤認する追加経路は見つからなかった。`MediaListView` の選択項目の同期は既存の操作であり、経路や編集セッションを解除しない。空の詳細画面への変更は既存 API と翻訳キーだけを使い、新たな同期 I/O やメディア解析を追加しない。

共有状態へ移行するセルフレビューでは、移したプロパティの宣言だけでなく、旧ローカル状態の全書き込み元とその入力が原本・全 Query・検索結果のどれかを確認する。回帰テストの fixture には「選択先が消えるが他の表示結果は残る」条件を用意し、状態モデルの判定と実画面の observer を区別して検証する。

### 発生条件に対応する回帰テスト

通常の fixture は維持し、`--ui-testing-multiple-albums` 指定時だけ3曲目を別のアルバム・アーティスト・ジャンルにした。`ExpandedGroupFilteringUITests` は iPad の展開画面で2曲のグループを開く。通常検索では3曲目だけが合致する条件と、全曲不一致の条件を順に適用する。検索解除後の2曲の復帰、保存経路・分類・タブ、空結果中の戻る操作、別グループの表示へ切り替わらないことを確認する。アルバムの通常検索では、先に複数編集モードで1曲を選び、検索と解除を通じた複数選択・編集モードの保持も検査する。アーティスト・ジャンルの通常検索も別のケースにした。詳細タイトルフィルターは、指摘の直接の発生条件である3曲目だけが残る絞り込みと解除を確認する。

production の2ファイルだけを HEAD に戻した修正前比較では、アルバムの通常検索を実行し、選択先の曲が消えた後にグループ内の空表示が維持されず、`No Media` の存在確認が失敗した。結果は `.build/pr21-album-filter-before-ipad.xcresult`。共有経路と複数選択を解除する原因は、旧監視から `closeGroup()`・`resetListInteraction()` までのコードで確認した。修正前のテストは空表示の最初の失敗で停止するため、後続の経路・複数選択 assertion を実行した結果とは区別する。

途中の UI 試行では、空の入力欄への Command+A の後にアニメーション完了通知の60秒待ちが繰り返された。また、検索欄の Return は検索 UI やフォーカスの解除を保証せず、ソフトウエアキーボードで本文が縮むと、アルバム詳細の LazyVStack にある行や空表示がアクセシビリティに現れなかった。検索の解除とフォーカスの解除は Apple の [Managing search interface activation](https://developer.apple.com/documentation/swiftui/managing-search-interface-activation) でも区別されている。途中の UI 操作の失敗は、共有経路が失われる不具合の検証結果と区別する。

通常検索は検索欄の Clear を操作し、キーボード終了後に本文の高さが回復したことを確認する。シミュレーターでは `Keyboard` 要素が取得できなくても、`Hide keyboard` ボタンがアプリ全体のボタン一覧に存在した。最終ハーネスはこのボタンを直接取得し、操作可能状態・終了キーの消失・本文の高さの回復を待つ。座標による終了操作は除いた。

詳細フィルターではキーボード終了後に Done を押す。途中の `.build/pr21-album-filter-ui-semantic.xcresult` では、画面上でシートが閉じて No Media を表示していても、背後のツールバーの AX 値が Visible のままだった。終了判定は実際の Done の消失・操作不能状態を使い、次のフィルター表示と解除、曲の復帰まで検証する。この AX 値の不一致を、共有経路の喪失や Done が実行されない不具合と同一視しない。コードと SDK の toolbar builder も点検したが、共有状態の参照が Observation から外れる確定原因は見つからず、SwiftUI の AX 更新か XCTest の snapshot cache かは特定していない。

### 最終確認

Xcode 27.1 beta を使用した。macOS と iPad Pro 11-inch（M5、iOS 27.0）で、閲覧状態・グループ失効・一覧の非同期投影・アルバム集計の40 tests・4 suites がそれぞれ成功した。結果は `.build/pr21-album-filter-mac-verified.xcresult` と `.build/pr21-album-filter-ipad-clean.xcresult`。UI ハーネスの途中の失敗を含む後者の bundle 全体が成功したという意味ではなく、対象単体テストの成功である。

通常検索と複数選択の保持、およびアーティスト・ジャンルの検索と解除は `.build/pr21-album-filter-ui-semantic.xcresult` の各ケースで成功した。これらの2ケースは A を隠して B を残す条件と全件不一致の条件を含む。詳細フィルターは終了判定を修正したハーネスで、A を隠して B を残す条件と解除が成功した。結果は `.build/pr21-album-filter-advanced-verified.xcresult`。全件不一致の詳細フィルターは、XCTest の60秒の待機が繰り返されたため最終 UI ケースに含めない。途中の `.build/pr21-album-filter-advanced-final.xcresult` は中断結果であり、完了したテストの成功とは扱わない。実機の開閉・ウインドウのリサイズ・フィルター保持中のレイアウト移行も今回の UI 試験に含めず、経路を入力とする表示分岐と既存の状態テストで確認した。UI の成功を応答時間の測定結果にはしない。

全体 lint は233 files で42警告・エラー0。変更前の警告とファイル・ルール・件数を照合し、増減はなかった。変更4ファイルの strict lint は違反0、baseline の変更はない。

## 縦バー向けのツールバー整理と idiom 判定（2026年10月14日、#80）

[#80](https://github.com/log5r/simple-media-player/issues/80) で、Apple の Duo 向け資料（Technology Overviews、prepare ページ、HIG、Tech Talk 111461／111462）と照合して残っていた不足点に対応した。比較元は `f600ed4`。Xcode 27.1 RC（27A9275）を使用した。

### ツールバーの構成

ライブラリのルート、曲一覧、デッキにあった独自の「More」（`ellipsis` の `Menu`）を `ToolbarOverflowMenu` に移した。省略記号のボタンはシステムの overflow ボタンだけになり、項目が収まらない場合に「…」が二重にならない。曲一覧の `HStack` は Add Tracks、Done、overflow の個別の項目に分けた。デッキの Close と Edit Lyrics…、調整シートの Close から `.frame(minWidth: 44, minHeight: 44)` を、デッキの More から `.labelStyle(.iconOnly)` を外し、custom view として扱われないようにした。

`visibilityPriority(.high)` は Filters、Add Tracks、Done、デッキの Close と Edit Lyrics… に付けた。状態を示す項目と、画面を閉じる・モードを抜ける項目である。Import や Play from Music などは従来どおり overflow に置く。macOS と共有する `DetailAreaView+Toolbar.swift` は変更していない。

Close だけのシート（設定、再生の調整、イコライザー2か所）は、iOS 27.1 以降で `toolbarVerticalBehavior(.disabled)` を指定する。修飾子は NavigationStack の内側の内容に付ける。

### idiom 判定の置き換え

`AppMenuCommands` は、`AppMenuActions` がないとき `UIDevice.current.userInterfaceIdiom == .phone` の場合だけ Space／Command+左右キーで player を直接操作していた。調べると、compact の画面（iPhone と compact の iPad）はデッキ表示中も含めて `CompactLibraryCommandValues` が、展開した画面は `DetailAreaView` が操作を提供している。提供元がないのは展開した Duo の縦向き再生画面（`expandedIOSView` の `portraitPlayer`）で、idiom 判定はこの画面の再生操作を補っていた。

新しい FocusedValue `allowsDirectPlaybackCommands` を iOS の `MainView` の root から `focusedSceneValue` で公開し、idiom の代わりに使う。macOS は公開しないため、補助ウインドウでは従来どおり無効になる。compact の iPad でも提供元がない場合は player を操作するようになるが、compact の画面は通常提供元を持つ。

### 確認結果

| 確認 | 結果 |
|---|---|
| ビルド | macOS、Duo（iOS 27.1）、iPhone 18 Pro と iPad Pro 13（iOS 27.0）で成功 |
| 単体テスト | macOS の SimpleMediaPlayerTests 824件成功。iPhone 18 Pro で CompactLibraryCommandDestinationTests、DuoPortraitPlayerLayoutTests、LocalizationTests の20件成功 |
| キーボードコマンド | iPad（27.0）の `CompactLibraryCommandsUITests/testCompactIPadPlaybackCommandsPauseAndChangeTracks` 成功 |
| overflow を使う UI テスト | iPhone 18 Pro（27.0）で変更した25件を実行。初回は `testExportUsesShareSheet` が共有シートの終了前に overflow ボタンを探して失敗し、終了を待つよう直して成功。Duo の Closed では `testSettingsAndBulkEditing`、`testExportUsesShareSheet`、Music の入口のケースが成功 |
| lint | `scripts/lint.sh` は変更前と同じ38件。baseline は変更していない |

Duo の Closed（外側画面 466 × 678 pt）で、一時的な UI テストから各画面を撮影し、要素の座標を記録した。画像は `.build/DuoToolbarScreens/` に保存した。

- ライブラリのルート、曲一覧、プレイリスト、Search、デッキで、overflow ボタンは右端の縦の列（x ≈ 396〜440）に並ぶ。省略記号は各画面に1つだけである。overflow ボタンの大きさは縦の列で 38 × 38 pt、iOS 27.0 のナビゲーションバーで 36 × 36 pt。システムの寸法であり、44 pt には満たない。
- プレイリストでは戻る、Add Tracks、overflow の順に縦に並ぶ。Search の Filters も縦の列に入り、キーボード表示中も残る。
- 文字だけの Done は縦の列ではなく、上端の横のバーに置かれる。#80 の調査で確認した Apple の説明（文字だけの項目は縦に並ばない）どおりの動作であり、このままにした。
- 設定と再生の調整のシートは、修飾子ありでは横のバー（タイトル中央、Close は右端 x = 369）になる。修飾子を一時的に外して撮影すると、ツールバーの右側に列を確保し、Close が x = 309 に移り、フォームの幅が狭くなった。修飾子が効いていることを外した状態との比較で確認した。

### 未検証の条件と見つかった既存の問題

- Device Hub が必要な確認は [#81](https://github.com/log5r/simple-media-player/issues/81) に切り出した。
- Closed の横向き：`XCUIDevice.orientation` を変更しても window が 466 × 678 pt のまま変わらなかった。横向きで overflow に移る項目と、キーボード表示中の overflow は Device Hub での回転が必要である。
- イコライザーのシート：Closed のデッキからは開けず、Command+Option+E でもライブラリのシートは開かなかった。2か所とも未確認。
- Duo 縦向き再生画面の Space：`DuoPlayerDesignUITests/testPortraitPlayerSpaceTogglesPlayback` を追加したが、Device Hub で Open／Book の縦向きにしないと skip する。提供元を外したときに失敗することも未確認。
- Open での左右の Split View、Book のシートとポップオーバー、内側カメラ使用中の occlusion、Reduce Transparency・VoiceOver・Reduce Motion、実機・AirPlay は未実施。
- `ToolbarOverflowMenu` の項目は、iOS 27.0／27.1 とも `accessibilityIdentifier` を保持しない。UI テストは overflow ボタンの識別子の末尾 `OverflowBarButtonItem` と項目の表示名で探す（`ToolbarOverflowUITestSupport.swift`）。
- 既存の問題（[#82](https://github.com/log5r/simple-media-player/issues/82)）：複数選択中の `.safeAreaInset(edge: .bottom)` の Edit Selected バーは、背景の右側約70 pt が縦のタブバーの下に入る。Closed のデッキの Display ページは縦スクロールの構成で、再生ボタンの列が初期表示では下端で切れる。いずれも今回の差分より前からの動作である。
- Duo の Closed では、`app.navigationBars.buttons` で戻るボタンを探す既存の UI テスト（`LibraryArtworkUITests` の iPhone 経路、`testAACResultSurvivesClosingDeck`）が失敗する。変更前の HEAD でも同じように失敗した。


## 展開画面の下端で隠れる検索・フィルター（2026年10月15日）

Duo の Open 横向きで、右側の縦ツールバーの下端がシークバーと再生パネルに覆われた。`desktopView` の VStack では NavigationSplitView の割り当て高が下部パネルの分だけ短くなる。`DetailAreaView` に付けた `.searchable(placement: .toolbar)` の浮動検索ボタンはその下端ではみ出し、重なり順だけを上げても円の枠だけが見えてアイコンが欠けた。

最終的な変更は以下の3点。

- iOS の `libraryNavigation` に `.zIndex(1)` を付け、浮動ツールバーを下部パネルより手前に描く。
- iOS の Filters に `.visibilityPriority(.high)` を付け、使用頻度の高い検索条件の入口を overflow より優先する。
- 展開した iOS の `.searchable` を `DetailAreaView` から `expandedIOSView` の画面全体へ移す。標準の検索欄はサイドバー側に配置され、下端で切れていた右側の検索ボタンを使わずに入力できる。検索文字列は引き続き同じ `LibraryBrowsingState.searchText` に保存する。compact iPhone の検索と macOS の検索の提示元は従来どおり。

Xcode 27.1 RC / iOS 27.1 の Duo を Device Hub の内側画面で直接操作し、フィルター画面の開閉、検索入力で一覧が空になること、検索をクリアすると元の曲が戻ることを確認した。検索欄の移動は、下部パネルの寸法やプレイヤーの所有を変えずに浮動検索のクリップを避けるための設計判断。

`DuoToolbarUITests` に検索・フィルター・再生操作の回帰ケースを追加した。この環境では XCTest のスクリーンショットが非表示のディスプレイを取得して黒い縦向き画像になる。内側画面の AX 要素は取得できても `isHittable` は使用できないため、実際の横向き画面とキャプチャの向きが合わない場合は skip する。UI runner の起動待ちも長くなる場合があるため、この入力テストは `TEST_RUNNER_DUO_TOOLBAR_INPUT_TESTS=1` を指定した場合だけ実行する。操作検証は Device Hub での直接操作と区別して記録する。UI runner の失敗をボタンの回帰と判断する前に、対象ディスプレイを確認すること。

Book・Closed への実際の開閉、回転中の検索、ソフトウェアキーボード、最大アクセシビリティ文字サイズは今回の再検証対象に含めていない。


最終コードの検証では、Duo 向け iOS ビルドと macOS Release ビルドが成功。iPad Pro 13（iOS 27.0）単独の `test-without-building` で `LibraryLayoutPolicyTests`・`AdaptiveBottomPanelTests` の16件と `IPadLayoutUITests/testMainScreenAndSettingsKeepTabletLayout` が成功した。lint は既存の38警告、エラー0で変更ファイルの新規違反はない。Duo の入力 UI テストはキャプチャ／ターゲットの制約により直接操作で代替し、複数 destination のテスト実行は中断後に iPad 単独で再確認した。クリーンビルド前の途中生成物では起動時にクラッシュしたことがあったが、クリーンビルド後の実画面の起動と操作は成功している。ログはアプリの `.build-logs/toolbar-final-ios-*`、`toolbar-final-macos-*`、`toolbar-final-ipad-*`、`toolbar-final-lint.log` に保存した。

最終コードで `DuoPlayerDesignUITests/testLandscapeLEDConsumesRightHalf` が成功し、新しい入力2ケースは opt-in 未指定で意図どおり skip した。Device Hub では曲のタップ再生、一時停止、停止、フィルターの開閉も確認し、元の All Videos / 停止状態へ戻した。修正後の画面は `.build-logs/duo-toolbar-fixed.png` に保存した。

## 縦向きの半折り再生画面で中央の空白を追加しない（2026年10月15日）

ユーザーの指定により、展開したDuoを縦向きで持つ場合は、半折り（Book / Partially Open）でも再生画面の中央にdivision由来の空白を追加しない。Openと同様に、現在のViewの上半分をLEDとメーター、下半分を操作部に割り当てる。横向きの再生パネルとライブラリのNavigationSplitViewによる標準の適応は別の経路であり、今回の変更対象は縦向きの再生画面。

従来は `DuoPortraitPlayerPlacement` が横方向のactive divisionの上下端から表示部・操作部の端を決め、さらに `reservedFrames` からdivisionを差し引いていた。縦向きの配置計算にはocclusionだけを渡すようにし、上下の境界をViewの `midY` に固定した。共通の `SeekBarView` にも独立した予約領域回避があるため、縦向きの再生画面からだけdivision回避を無効にする。カメラなどのactive occlusionは両経路で引き続き避ける。回転・compactへの切り替えでは既存の別Viewと既定の回避方針が適用される。プレイヤー、キュー、再生世代、シートの所有は変更しない。

確認した呼び出し元は、通常の縦向き画面を提示する `MainView.expandedIOSView` と、ClosedからNow Playingを開いて展開した場合の `IPhoneDeckView.expandedDisplay`。両方とも同じ `DuoPortraitPlayerView` を使用する。後者の実際のClosed→Bookの操作は今回再実行していない。

検証結果：

- 既存の80pt幅の横方向division fixtureを使い、HEADの旧配置計算と変更後の配置計算を同じSwiftスクリプトで比較。表示部と操作部の中央の隙間は旧処理80pt、変更後0pt。これは配置計算の比較であり、旧アプリを実画面で再実行した結果ではない。
- Xcode 27.1 RC / Duo iOS 27.1で、`DuoPortraitPlayerLayoutTests` と `AdaptiveBottomPanelTests` の17件が成功。中心の連続性、原点と高さの異なるView、上下両方のカメラ回避、範囲外のocclusion、および既存の横向きdivision回避を確認。
- Device Hubで対象DuoをPartially Openにして縦向きへ実際に回転。診断値は `portrait: true`、`hasActiveDivision: true`、Viewの寸法669×835pt、divisionのframeはx=0、y=373.5、width=669、height=40pt（top/bottom margins各20pt）。この状態で `testPartiallyFoldedPortraitDoesNotReserveACenterGap` と `testPortraitVisualsStayAboveControlsAndLibraryReturns` の2件がskipなしで成功。表示部と操作部がViewの中央で接すること、シークバーの存在とhittability、44ptの再生操作、Library・Settingsの開閉と再生継続を確認。
- SwiftLint 0.65.1をリポジトリの設定で実行。全体は既存の38警告・エラー0、変更したSwiftファイルだけのlintは警告・エラー0。ベースラインは変更していない。`git diff --check` も成功。

全ログはアプリ側の `.build-logs/duo-portrait-ios-20261015-112129-52337.log` と `.build-logs/duo-portrait-ui-20261015-112403-54114.log` に保存した。最大アクセシビリティ文字サイズ、active cameraが画面内を覆う状態の実UI、Open↔Bookの連続操作、Closedからの展開、iPadの実UIは今回再検証していない。occlusionは単体テストで確認した範囲と区別する。

補足：[Appleのframe仕様](https://developer.apple.com/documentation/swiftui/reservedregion/frame)では `ReservedRegion.frame` 自体がmarginsを含む。既存の `DeckReservedRegions.frames` はさらにmarginsを加算するため、非ゼロのmarginsで回避範囲が広がる別の課題がある。今回の変更は縦向きの再生画面でdivisionを除外する範囲に限定し、共通の余白計算や横向きの挙動は変更していない。

macOS Debugビルドも成功（`.build-logs/duo-portrait-mac-20261015-112540-54376.log`）。既存のlint・Info.plist警告は残るがエラー0。最終lintログは `.build-logs/duo-portrait-lint-20261015-112736-56582.log`。ユーザーへの対象確認でも「縦向きの再生画面」が明示され、この範囲で確定した。


## 縦向き・半折りのフルスクリーン動画を上側へ配置（2026年10月15日）

フルスクリーンの `PlayerLayerView` が画面全体を占有し、AVPlayerLayerの `resizeAspect` が画面全体の中央に動画を置いていたため、半折りの縦向きで映像が折り目をまたいでいた。`FullScreenVideoView` 内で現在のローカル座標におけるactive divisionを読み、縦長の画面を横切る分割領域がある場合だけ、その上端までを動画領域にする。Openや横向きでは全画面へ戻す。画面寸法や端末名は固定せず、同じAVPlayerとPlayerLayerViewのサイズを更新する。再読み込みや再生世代の変更は行わない。

調査した提示経路は `VideoAreaView` のフルスクリーンボタン／ダブルタップ、`IOSLibraryPresentations`、`IPhoneDeckView`、macOSの `VideoFullScreenPresenter`。共通のFullScreenVideoViewを修正し、macOSの描画経路は維持した。iOS 27.1 APIはiOS内でavailability guardを通し、27.0では分割領域を空配列として扱う。再生・閉じるボタンの既存の安全領域回避も維持する。

[Appleのframe仕様](https://developer.apple.com/documentation/swiftui/reservedregion/frame)はmarginsを含む矩形を返す。そのため今回の動画配置は `reservedRegions(kind: .division, layoutDirectionBehavior: .fixed)` のactiveなframeを直接使用し、marginsを再加算しない。既存の `DeckReservedRegions.activeDivisionFrames` は追加の余白を含む別の計算であり、呼び出し元全体の変更は今回の修正に含めない。

検証用動画はUIテスト内で320×180、60秒の赤いH.264動画を生成し、base64でDEBUGの電話レイアウトfixtureへ渡す。既存のautoplay probeで動画を開始し、ライブラリのフィルターや行選択と分けてフルスクリーン配置を検証する。UIテストは実際のportrait・active divisionとスクリーン座標の一致を前提にし、不一致ならskipする。XCTestのsynthetic rotationで姿勢を代用しない。動画のGeometryReader診断は `fullScreenVideoMetrics` で読める。

- `FullScreenVideoLayoutTests` は上側領域、原点の異なる矩形、画面幅を超えるdivision、Openへの復帰、横向き、範囲外・画面端・縦方向・部分的・高さゼロのdivision、複数divisionの順序を確認する。
- `DuoFullScreenVideoUITests/testPartiallyFoldedPortraitVideoStaysAboveTheFold` は実際のdivision上端と動画配置の一致、一時停止／再開、Close、再提示後のダブルタップで閉じる操作を確認する。
- Device Hubの直接操作でも半折りの上側表示と、一時停止中にOpenへ切り替えた際の中央表示を目視確認した。動作中のOpen↔Book遷移における時間・item ID・generationの連続性、横向きへの実際の回転、Closedからの展開、VoiceOver実機操作は今回未検証。状態を保つ実装と、連続性の実測は区別する。

最初のUIテストはAll Songs内から動画を探して失敗した。All Videosへの移動後もタップによる再生開始を安定して検証できなかったため、フルスクリーン配置のテストでは既存のautoplay probeで開始条件をそろえた。動画ライブラリのタップ動作をこのテストの成功範囲に含めない。

検証ログ：

- Xcode 27.1 RC、Duo iOS 27.1：`.build-logs/duo-video-verified-20261015-120231-68632.log`で配置6件＋半折りフルスクリーンUI1件の計7件がskipなしで成功。
- iPad（A16）、iOS 27.0：配置6件と `IPadLayoutUITests/testMainScreenAndSettingsKeepTabletLayout` の計7件が成功。27.1 APIのfallbackで起動し、既存のメイン画面・Settings操作を確認。`.build-logs/duo-video-ipad-20261015-120032-68007.log`。
- macOS Debugビルド成功。`.build-logs/duo-video-final-macos-20261015-120029-67988.log`。最終のiOS限定のframe取得変更はmacOS分岐に影響しない。
- `scripts/lint.sh --quiet` はエラー0、既存38警告で終了コード0。変更したSwiftファイルの新規lint警告なし。`.build-logs/duo-video-lint.log`。ベースラインは変更していない。`git diff --check` も成功。

## ReservedRegion のマージンの二重加算を解消（2026年10月15日）

`ReservedRegion.frame` は margins を含む矩形である。[Apple の frame 仕様](https://developer.apple.com/documentation/swiftui/reservedregion/frame)と、iOS 27.1 SDK（Xcode 27.1 RC）の `UIViewReservedRegion.h` の説明（frame は "including the margins"、margins は "included in the frame"）で確認した。2026-10-04 のコミット 8baed34 で導入した `DeckReservedRegions.frames` は frame をさらに margins の分だけ広げていた。そのため、margins が 0 でない division では回避範囲が上下または左右に 20 pt ずつ余分に広がっていた。UI テストの `DuoPlayerDesignUITests.activeRegions` も同じ計算をしており、アプリとテストが同じ誤りを前提に一致していた。

修正では、active な region の frame をそのまま返す。PR #86 で `FullScreenVideoView` に追加した独自の division 取得は、同じ値を返すようになった `DeckReservedRegions.activeDivisionFrames` に戻した。UI テストの helper も margins を加算しない。

### 呼び出し元と配置の変化

| 呼び出し元 | 経路 | 変化 |
| --- | --- | --- |
| `DuoLandscapePlayerView` | 展開した Duo の横向き再生画面 | Book 横向きの実測値（ルート 867 pt、division x 455.5 pt・幅 40 pt）で計算すると、操作部の幅は 435.5→455.5 pt、LED は x 515.5→495.5 pt から始まり幅 351.5→371.5 pt。両方が division の端に接する |
| `AdaptiveBottomPanelView` | 共通のデッキ下部パネル | 同じ `AdaptiveBottomPanelPlacement.make` を使うため、縦方向 division の左右の余分な 20 pt がなくなる。`controlWidthForVerticalDivision` の幅も同じ分広がる |
| `SeekBarView`、`DeckSafeControlsOverlay`、`DeckSafeContentRegion` | シーク、全画面デッキの操作・内容 | division／occlusion の回避範囲が frame と一致する |
| `IPhoneDeckArrangementView.shouldArrange` | 全画面デッキの配置切替 | division と View の交差判定が frame で行われる。View の端から 20 pt 以内に margins 分だけ広げた矩形が掛かる場合にのみ結果が変わる |
| `DuoPortraitPlayerView` | 縦向き再生画面 | PR #86 以降は occlusion だけを渡し、division は使わない。半折り縦向きの配置は変わらない |
| `FullScreenVideoView` | フルスクリーン動画 | 以前から frame を直接使っていたため、値は変わらない |

なお、上記「今回の確認結果」の Book・Portrait の行にある「表示部は y 353.5 pt まで、操作部は y 433.5 pt から」は、二重加算した 80 pt の division による配置だった（frame は y 373.5〜413.5 pt）。この縦向きの配置は PR #86 で division を使わない方式に置き換わっている。

### 検証結果

- 単体テストの division fixture を Duo Simulator の実測値（Book 横向きの幅 40 pt）に合わせた。`verticalDivisionHeightConvergesUsingTheLocalControlWidth` は操作部と LED の幅が各 455.5 pt で、両方が division の端に接することを確認する。旧 fixture の幅 80 pt は二重加算後の値だった。
- macOS：Xcode 27.1 RC で `SimpleMediaPlayerTests` の 827 件・132 suites が成功（`.build-logs/margin-macos-test-20261015-165310-24099.log`）。
- iOS：Duo iOS 27.1 Simulator 向け build-for-testing が成功（`.build-logs/margin-ios-build-20261015-165611-26383.log`）。同じ Simulator で `AdaptiveBottomPanelTests`、`DuoPortraitPlayerLayoutTests`、`FullScreenVideoLayoutTests` の 23 件が成功（`.build-logs/margin-duo-unit-20261015-165642-26654.log`）。
- `scripts/lint.sh --quiet`：既存の 38 警告のみ、エラー 0。変更ファイルの違反なし。ベースラインは変更していない。`git diff --check` も成功。
- 半折り横向きの UI テスト `testPartiallyFoldedLandscapePanelsMeetTheDivisionFrame` を追加した。実際の division frame の端に操作部の右端と LED の左端が接すること、44 pt の再生操作が操作部に収まることを確認する。Device Hub で Partially Open・横向きを選ばない場合は skip する。

### Device Hub での実画面の確認

ユーザーが Device Hub で Duo を Partially Open にし、横向き、続いて縦向きへ実際に回転させてから実行した。XCTest の合成回転は使っていない。

- 横向き：`testPartiallyFoldedLandscapePanelsMeetTheDivisionFrame` が skip なしで成功（`.build-logs/margin-duo-landscape-ui2-20261015-170244-28974.log`、`.build/margin-landscape2-170244.xcresult`）。診断値はルート 867 × 635 pt（global 原点 0, 0）、safe area の trailing 84 pt・bottom 34 pt、active division は x 455.5・y 0・幅 40・高さ 669 pt（左右 margins 各 20 pt）。操作部は x 0〜455.5 pt（幅 455.5 pt）、LED は x 495.5〜867 pt（幅 371.5 pt）で、ともに y 419 pt・高さ 216 pt。両方が division の端に接し、修正前の計算値（操作部 435.5 pt、LED は x 515.5 pt から）にあった左右 20 pt ずつの余分な隙間がなくなった。active な occlusion（x 867・幅 84 pt）はルートの外にある。再生は同じ項目 ID・queue・generation 1 で、playing true、左右 RMS 約 0.575 を保った。
- 当初の横向きケースは縦向き用の `sceneContentFrame`（ルートと画面の座標範囲の一致）を前提にしていたため skip した。xcsift の要約はこの skip も passed として数えるため、ログの `Test Case ... skipped` を確認する必要がある。DEBUG の `duoLayoutMetrics` にルートの `globalX`／`globalY` を加え、division をその原点で画面座標へ変換するよう改めた。
- `testLandscapeLEDConsumesRightHalf` は Open 横向き専用で、active division があるため想定どおり skip した。
- 縦向き：`testPartiallyFoldedPortraitDoesNotReserveACenterGap`、`testPortraitVisualsStayAboveControlsAndLibraryReturns`、`DuoFullScreenVideoUITests/testPartiallyFoldedPortraitVideoStaysAboveTheFold` の 3 件が skip なしで成功（`.build-logs/margin-duo-portrait-ui-20261015-170808-30595.log`、`.build/margin-portrait-170808.xcresult`）。診断値はルート 669 × 835 pt（global 原点 0, 82）、active division は x 0・y 373.5・幅 669・高さ 40 pt（上下 margins 各 20 pt）。再生画面は division を使わずルートの中央で上下に分かれ、フルスクリーン動画は frame の上端（y 373.5 pt）までに収まる。active な occlusion（y −82 pt・高さ 82 pt）はルートの外にある。
- `XCUIApplication.screenshot()` の添付は展開画面では黒い画像だった。配置の確認は診断値に基づき、画像による目視確認は含まない。

### 未検証の条件

- 今回測定した active な occlusion の margins はすべて 0 だった。margins が 0 でない occlusion の実測値はなく、その回避は単体テストの矩形計算の範囲にとどまる。
- 全画面デッキ（Closed から Now Playing を開いて展開）の `DeckSafeControlsOverlay` と `shouldArrange` の実画面での変化は確認していない。

## 半折り縦向きのフルスクリーン動画と操作ボタンの重なり（2026年10月21日）

[Issue #88](https://github.com/log5r/simple-media-player/issues/88)では、動画を折り目より上へ移した後も、再生／一時停止・閉じるボタンが同じ上側領域に残っていた。動画の領域だけを制限し、操作部には画面全体から右上の空き領域を選ぶ `DeckSafeControlsOverlay` を使っていたことが原因だった。従来のUIテストは動画の配置とボタンの操作可否だけを確認し、両者の重なりを検出していなかった。

修正では、縦長の表示を横切るactive divisionがある場合に、動画をdivisionの上端まで、操作部を下端より下へ配置する。動画と操作部で分割領域の選択処理を共有し、frameに含まれるmarginsを重ねて加算しない。操作部の内側では既存の安全領域回避を使い、ローカル座標でカメラなどのactive occlusionを避ける。Open、横向き、通常のiPhoneとiPadでは従来の右上配置に戻り、macOSの表示分岐は変えない。iOS 27.0では既存のavailability guardによりdivisionが空になり、通常配置を使う。

調査した提示元は `VideoAreaView` のボタンとダブルタップ、`IOSLibraryPresentations`、`IPhoneDeckView`、macOSの `VideoFullScreenPresenter`。共通の `FullScreenVideoView` で配置を変えるため、提示元ごとの修正は不要だった。レイアウト変更では同じAVPlayerを使い、再生状態や項目の読み込み世代を変更しない。

### 検証結果

- Xcode 27.1、Swift 6でmacOSとDuo iOS 27.1 Simulator向けにビルドした。macOSの `FullScreenVideoLayoutTests` と `PlayerPlaybackGenerationTests` 計12件が成功（`.build-logs/issue-88-macos-adhoc-tests-20261021-124920-65965.log`）。最初のmacOSテストはアプリとテストバンドルのTeam ID不一致で起動に失敗したため、ローカル検証用の `CODE_SIGN_IDENTITY=-` でそろえて再実行した。プロジェクトの署名設定は変更していない。
- Device HubでDuoをPartially Open・縦向きへ実際に切り替え、英語で配置の単体テスト6件とUIテスト1件がskipなしで成功（`.build-logs/issue-88-duo-tests-20261021-124649-63383.log`、`.build/issue-88-duo-en.xcresult`）。両ボタンが分割領域より下にあり、動画と重ならず、画面内で44pt以上のタッチ領域を持つことを確認した。一時停止・再開、Close、再提示後のダブルタップで閉じる操作も成功した。
- 修正版に戻した後、日本語の同じUIテストと `FullScreenVideoLayoutTests`、`AdaptiveBottomPanelTests` 計20件がskipなしで成功（`.build-logs/issue-88-duo-ja-20261021-125607-69352.log`、`.build/issue-88-duo-ja.xcresult`）。
- 同じUIテストを修正前の画面配置で実行すると、再生ボタンの上端100ptが画面座標でのdivision下端495.5ptを下回り、追加した配置条件で失敗した（`.build-logs/issue-88-before-fix-20261021-125041-66792.log`）。意図した失敗の記録後、Xcodeの失敗時診断が終了待ちになったため、その検証用プロセスを終了した（終了コード143）。修正版のソースは復元済み。後続の修正版テストは `-collect-test-diagnostics never` で実行する。
- 単体テストでは原点の異なる矩形、marginsを含むdivision、動画と操作領域の非交差、Openへの復帰、横向き、範囲外・端・縦方向・部分的・高さゼロの領域、複数divisionの順序を確認する。UIテストは `TEST_RUNNER_DUO_FULL_SCREEN_TEST_LANGUAGE=ja` をxcodebuildの環境に指定すると日本語の再生／一時停止・閉じる・ビデオのラベルでも実行できる。
- `scripts/lint.sh --quiet` はエラー0、既存警告37件で成功。変更したSwift 4ファイルはstrict lintでも違反なし。ベースラインは変更していない。

### 検証範囲

今回のUIテストは生成した60秒のH.264動画と既存のautoplay probeを使い、フルスクリーン表示後の配置と操作を確認する。ライブラリでの動画行の選択や、再生中の実際の開閉・回転遷移はこのテストの成功範囲に含めない。iPadとiOS 27.0上での実操作、marginsが0でないactive occlusionの実表示も未検証。

`XCUIApplication.screenshot()` の添付は今回も黒一色だったため、別途Device Hubの表示を目視確認した。半折り縦向きで赤い検証用動画が上半分、青い「一時停止」「閉じる」ボタンが下半分にあり、一時停止するとラベルが「再生」に変わることを確認した。一時停止したままOpenへ切り替えると動画が中央、操作ボタンが右上へ戻り、Partially Openへ戻すと上下の配置に復帰した。横向きへ回転した場合の全画面配置と、縦向きへ戻した場合の上下配置も確認した。この手動確認は一時停止中の表示とラベルの確認であり、再生中の連続性や項目ID・世代の保持を実測したものではない。

## Closed の選択バー背景とデッキの再生列（2026年10月21日）

[Issue #82](https://github.com/log5r/simple-media-player/issues/82)の2件を[PR #98](https://github.com/log5r/simple-media-player/pull/98)で修正する。Xcode 27.1 / iOS 27.1 SimulatorのDuo Closed（466 × 678pt）で再現した。選択バーの背景は、`.background(.bar)` が既定で左右の安全領域にも広がるため、右端の縦タブバーの下に入っていた。背景の拡張方向を `.bottom` だけに制限し、ボタン、選択状態、編集画面の提示、再生ドックとの既存の配置を維持した。標準の `.bottomBar` も試したが、通常iPhoneではタブバーに隠れることをUIテストで確認したため採用していない。

デッキでは、compactのDisplayページがLEDに300ptを固定で割り当て、その下にシーク・ランプ・再生・音量を並べていた。Closedのデッキ内の有効領域は382 × 498pt、右の安全領域は84ptで、再生列の下端がページ切り替えに隠れた。横の安全領域がある縦向きcompact画面に限り、操作部の実測高と余白を引いた残りをLEDへ割り当てる。初版の通常文字サイズではLEDが186pt、ベゼル込み196ptとなり、既存のphoneStrip表示へ切り替わった。この表示はスペクトラムを省略するため、後述の追加修正で置き換えた。再生列と音量行が初期表示に収まり、一時停止と再開も操作できた。通常の縦向きiPhone、横向き、アクセシビリティ文字サイズでは従来の300ptと縦スクロールを維持する。

Closedでは、inactiveを含めてもdivisionが空だったため、折り目情報を機種判定に使っていない。NavigationStack内にも残る横の安全領域と、現在のViewの縦横寸法で判断する。展開用ArrangementView、プレイヤーの所有、項目の読み込み、再生世代は変更していない。関連する曲一覧・分類・プレイリスト・Videos・Searchは共通のIPhoneTrackListViewを使い、音声と動画のデッキは共通の配置Viewを使う。

### Closed の修正前後（初版）

DEBUGのレイアウト診断を有効にし、Device Hubで表示と操作を確認した。`simctl io <device> enumerate`で画面を列挙し、`screenshot --display=1`で外側LCDを撮影した。既定のdisplay=3は非表示の内側LCDを撮影し、黒い画像になる。

| 対象 | 修正前 | 修正後 |
| --- | --- | --- |
| 選択バー | <img src="https://raw.githubusercontent.com/wiki/log5r/simple-media-player/images/issue-82/before-selection.png" width="280" alt="修正前: 背景が右の縦タブの下に広がる"> | <img src="https://raw.githubusercontent.com/wiki/log5r/simple-media-player/images/issue-82/after-selection.png" width="280" alt="修正後: 背景が右の安全領域の手前で止まる"> |
| デッキ初期表示 | <img src="https://raw.githubusercontent.com/wiki/log5r/simple-media-player/images/issue-82/before-deck.png" width="280" alt="修正前: 再生列の下端が切れる"> | <img src="https://raw.githubusercontent.com/wiki/log5r/simple-media-player/images/issue-82/after-deck.png" width="280" alt="修正後: 再生列と音量行が見える"> |

### 検証結果とテスト上の注意

- macOSのビルドと、IPhoneDeckLayoutTests・LibraryLayoutPolicyTests・AdaptiveBottomPanelTests・DuoPortraitPlayerLayoutTestsの計30件が成功。`.build-logs/issue-82-macos-tests-20261021-164203-71622.log`。
- iPhone 18 Pro / iOS 27.0で、英語通常文字と日本語最大アクセシビリティ文字の選択・編集テスト2件が成功（`.build-logs/issue-82-iphone-selection-verified-20261021-170638-86364.log`）。再生ドック表示中に選択0件の無効化、2件選択、編集画面の対象数、閉じた後の選択クリア、Doneでの終了を確認した。
- Duo Closedで、新しいレイアウト単体テスト5件とデッキUIテスト2件がskipなしで成功。再生・音量がページ切り替えより上に収まること、44ptの操作領域、一時停止・再開、最大アクセシビリティ文字での310pt維持とスクロールを確認した。`.build-logs/issue-82-duo-deck-final-20261021-170649-86249.log`。
- 同じ通常iPhoneで、従来のLED高300pt（ベゼル込み310pt）と、最大アクセシビリティ文字でのスクロール操作が成功。`.build-logs/issue-82-iphone-final-20261021-165111-77312.log`のデッキ2件。前半の選択テストにはAX矩形に関する不適切なassertがあったため、同ログ全体を成功とは扱わない。
- 選択ボタンのAX矩形は、背景が下の安全領域へ広がる分も含み、通常iPhoneでは高さ199ptとなった。ドックとAX矩形が交差することだけで実際の重なりとは判定できない。テストは各操作の到達性と編集フローを確認し、背景の重なりは上記の画像比較で確認する。
- 既存の`--ui-testing-phone-large-text`はContentViewのSwiftUI環境値を上書きするが、全画面デッキには伝わらなかった。デッキの新テストでは、既存の情報表示Accessibilityテストと同じ `-UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityXXXL` を指定し、ページ切り替えがメニューになることを確認してから表示高とスクロールを検証する。
- iPad Pro 13 / iOS 27.0の `IPadLayoutUITests/testMainScreenAndSettingsKeepTabletLayout` が成功。`.build-logs/issue-82-ipad-final-20261021-170535-85593.log`。
- SwiftLintは既存37警告・エラー0。変更ファイルのstrict lintは違反0で、ベースラインは変更していない。`git diff --check`も成功。

### 検証範囲

Duo Closedの選択から編集画面を開く操作はDevice Hubで成功した。初期のXCTest実行はシステムのoverflowメニュー表示後に応答待ちになり、中断した。その後Duoを再起動し、最終コードの英語の選択・編集テストがskipなしで成功した（`.build-logs/issue-82-duo-selection-capture-20261021-170956-88239.log`）。キャプチャとアプリの縦横比が合わない場合のskipも追加したが、この最終実行では発生していない。日本語最大アクセシビリティ文字の選択・編集は通常iPhoneで確認した範囲であり、Duoでは再実行していない。

Openへの実際の切り替えと展開した画面への復帰は確認した。Openの左右Split Viewでは、Device Hubの操作から対象の分割配置まで到達できず、選択バーの実表示は未検証。実機、VoiceOver、Reduce Motion、動画デッキの短縮表示も今回の確認には含めない。

## スペクトラムの維持と四角い操作ボタン（2026年10月21日）

PR #98の初版は、ClosedでLEDを186ptに縮めた結果、既存のphoneStrip表示へ切り替わり、スペクトラムが省略されていた。ユーザーの指定により、LEDの情報とステレオスペクトラムを残し、ボタンの寸法と間隔を調整する方式へ変更した。再生・停止・曲送り・ミュートの円形ボタンも、macOSと同じ角丸3ptの四角い形へ揃えた。

Closedのように、横の安全領域がある縦に短いcompactのDisplayページでは、再生ボタンを76→52pt、EQ／KEY／SPEEDを54→44pt、操作行同士の間隔を18→6pt、LEDと操作部の間隔を18→8pt、下の余白を12→8ptにする。操作領域はすべて44pt以上を維持する。通常iPhone、アクセシビリティ文字サイズ、展開したDuoの配置は従来の寸法を使い、iPhoneのデッキのボタン形状だけは全ページで四角へ統一する。

通常文字サイズのClosedでは、操作部202pt、LED270pt、ベゼル10pt、間隔と下余白各8ptとなり、有効な高さ498ptに収まる。スペクトラムは60ptを確保する。Device Hubの診断でも、表示枠はベゼル込み350×280pt、LED内容は316×252pt、スペクトラムは316×60ptだった。LEDの文字・時刻・解析情報などに必要な高さを見込み、compact専用のスペクトラム高はLED高から210ptを引いて求める。LEDの最小高は254pt、スペクトラムは44ptとし、さらに狭い領域ではスクロールする。単にLEDを200pt以上へ戻すだけでは、既存のスペクトラム高の計算によって内容が見切れるため、高さの配分も変えている。

小さいボタンを選ぶ条件には、測定後の操作部の高さを使わない。標準配置に必要な612ptとViewの寸法・安全領域・文字サイズで判断し、測定値の変化で標準と小さい配置を往復しないようにする。LEDの高さは実際の操作部の測定値から求める。

### 最終表示

音のあるfixtureで左右の正のRMSとスペクトラムのバーを確認し、ClosedのDisplayページを撮影した。曲名・アーティスト／アルバム・時刻・解析情報・ステレオスペクトラムと、四角い再生列・音量行を同時に表示する。

<img src="https://raw.githubusercontent.com/wiki/log5r/simple-media-player/images/issue-82/after-spectrum-square-deck.png" width="360" alt="Closedでステレオスペクトラムと四角い再生ボタンを同時表示">

### 検証

- 旧PRの配置に新しいUIテストを適用すると、スペクトラムの計測要素が存在しないため失敗した。修正版を保存し、配置関連の3ファイルと単体テストを変更前へ戻して確認した後、修正版へ復帰した。`.build-logs/issue-82-spectrum-regression-before-20261021-180906-16291.log`。
- Xcode 27.1 / Swift 6でmacOSとiOSのビルドが成功。macOSのIPhoneDeckLayoutTestsとPlaybackClockObservationTests計18件が成功（`.build-logs/issue-82-spectrum-square-macos-20261021-181221-18212.log`）。
- Duo Closed / iOS 27.1では同じ単体18件とUI2件がskipなしで成功（`.build-logs/issue-82-spectrum-square-duo-20261021-181216-18068.log`）。スペクトラム高44pt以上、LED内容全体とスペクトラムの矩形が表示枠内に収まること、再生列と音量がページ切り替えより上にあること、52ptの再生ボタン・44ptの調整ボタンを確認した。再生ボタンの左上隅をタップして一時停止し、中央のタップで再開できることも確認した。
- 最大アクセシビリティ文字サイズは既存の300ptのLEDとスクロールを維持する。Duoの上記UIテストと、iPhone 18 Pro / iOS 27.0のUI2件（`.build-logs/issue-82-spectrum-square-iphone-20261021-181410-19398.log`）が成功。通常iPhoneではLED300pt・再生76pt・調整54ptが維持されることも確認した。
- SwiftLintは既存37警告・エラー0、変更ファイルのstrict lintは違反0。ベースラインは変更せず、`git diff --check`も成功。

スペクトラムのViewは現在1種類しかないため通常のAXツリーでは隠れている。DEBUGの`phoneDeckSpectrumMetrics`と`phoneDeckLEDContentMetrics`で描画領域を測り、単なる存在確認に加えて親枠によるクリップも検出する。実機とOpenの左右Split Viewは今回も未確認である。

## Open のライブラリの詳細列と検索フィールドの重なり（2026年10月21日、#100）

[#100](https://github.com/log5r/simple-media-player/issues/100) の対応（PR [#101](https://github.com/log5r/simple-media-player/pull/101)）。比較元は `a7da2c0`。Xcode 27.1 RC の iPhone Duo Simulator（iOS 27.1）を Device Hub で Open の縦向き・横向きに切り替え、一時的な UI テストで要素の座標と画面を記録した。DPLA 9.1 に従い、画像はリポジトリの `tmp/issue-100/`（gitignore 対象）にだけ置いた。

### 実測した寸法

| 状態 | 修正前 | 修正後 |
|---|---|---|
| Open 縦向き（669 × 951 pt）の詳細列 | 一覧の横に 240 pt の列を置き、一覧は 429 pt。Artist 以降の列と列ヘッダーが詳細列の下に隠れる | 一覧を全幅（669 pt）で表示。Details はシートで開く |
| Open 縦向きの検索フィールド | 詳細列の `.toolbar`。y = 795〜823 pt に浮き、Close は y = 865 pt | 変更なし |
| Open 縦向きの一覧の安全領域 | 上 134 pt、下 82 pt。33 曲を末尾までスクロールすると最下行は y = 731〜775 pt で、検索フィールドより上で止まる | 変更なし |
| Open 横向き（951 × 669 pt）の検索フィールド | 画面全体の `.toolbar`。サイドバーの下部（x = 20〜180、y = 313〜341 pt）に浮き、Artists の行（y = 282〜334 pt）を隠す | 詳細列の `.navigationBarDrawer(displayMode: .always)`。タイトルの下（x = 220〜867、y = 82〜126 pt）に置き、一覧は y = 136 pt から |
| Open 横向きの一覧の右端 | 縦ツールバー（x = 884〜922 pt）が一覧の右側の安全領域 84 pt になる。右端まで横スクロールすると Time 列の右端は x = 861 pt | 変更なし（drawer でも同じ） |

issue の「一覧は横にスクロールしない」は再現しなかった。一覧は横スクロールでき、末尾では最後の列がツールバーの手前で止まる。初期表示で Genre 列の一部がツールバーの下に入るのは、浮いたバーの下にスクロール内容が入る標準の表示である。

### 変更

- `LibraryLayoutPolicy.showsInlineDetails` の条件を「幅 620 pt 以上」から「幅から詳細列 240 pt を引いて 480 pt 以上」に変えた。iPad の全画面表示でいちばん狭い iPad mini の縦向き（744 pt、一覧 504 pt）は従来どおり横に置く。幅 620〜719 pt の領域（iPad の分割表示など）はシートに変わる。
- phone の idiom の広いレイアウトの横向きでは、検索を詳細列の drawer に置く。10月15日の変更で画面全体の `.toolbar` に移した検索欄は、縦のツールバーに入らずサイドバーの下部に浮いていた。drawer は詳細列のナビゲーションバーの中にあるため、10月15日に避けた「縦ツールバーの下端で検索ボタンが切れる」状態にも戻らない。iPad は画面全体の `.toolbar` のまま。size class は Duo の Open 横向きも iPad も regular／regular なので、判定には使えない。
- 縦向きは詳細列の `.toolbar` を維持した。drawer にすると、縦向きではツールバーが横一列に並ぶため、大きいタイトル（All Songs）が表示されなくなった。

### 検証と UI テストの注意

- `DuoLibraryOverlapUITests` を追加した。`--ui-testing-multiple-selection --ui-testing-media-count=30` を併用して 33 曲にし、一覧をライブラリより長くする。縦向き・横向きとも、修正前のビルドでは失敗し（縦は詳細列の検査、横は `sidebarLibraryRow.artists` と検索フィールドの交差）、修正後は成功した。
- Duo の横向きでは、`XCUIElement.tap()` が対象の行より4行上（約 176 pt 上）を叩くことがあった。`app.coordinate` を基点にしたドラッグも効かない。`app.windows.firstMatch.coordinate` を基点にすると、タップもドラッグも意図した位置に届く。
- スクロール直後のタップは慣性を止めるだけで行を選ばない。1秒待ってから叩く。
- 追加 fixture の曲には再生できるファイルがないため、タップの到達は `duoPlaybackMetrics` の `itemID` で確かめる。
- `XCUIScreen.main.screenshot()` は外側の画面（黒）を撮る。内側の画面は `app.windows.firstMatch.screenshot()` で撮れる（画像は 90°／180° 回転して保存される）。
- main のビルドでも失敗する既存の UI テスト：`DuoBrowsingUITests/testCompactPlaylistBackClearsTheExpandedDestination`（戻るボタンが見つからない）、`DuoToolbarUITests/testLandscapeFiltersButtonOpensAbovePlaybackPanel`、iPad mini（iOS 27.0）の `IPadLayoutUITests/testLEDGlassPickerAtLargestAccessibilitySize`。`DuoBrowsingUITests/testAlbumArtistAndGenreGroupsPlayAndReturnToTheirCategory` は `XCUIDevice` の回転で実画面が回らず失敗する。

### 未検証の条件と気づいた点

- iPhone（Duo 以外）の広いレイアウトの横向き、Book 姿勢、Closed 横向き、実機は確認していない。
- 33 曲の一覧を開いた直後、1行目が固定の列ヘッダー（44 pt）の下に入っていた（縦向きは y = 134 pt でヘッダーと同じ位置、横向きは y = 82 pt）。3 曲では起きない。今回の差分はスクロール位置の処理を変えていない。

## Closed のイコライザーのシートと Command+Option+E（2026年11月21日、#123）

[#123](https://github.com/log5r/simple-media-player/issues/123) の対応（PR [#147](https://github.com/log5r/simple-media-player/pull/147)）。比較元は `c4a9c0e`。Xcode 27.2、iPhone Duo Simulator（iOS 27.1）の Closed（466 × 678 pt）で、一時的な UI テストを使って確かめた。

### 確認した結果

| 操作 | 修正前 | 修正後 |
|---|---|---|
| ライブラリで Command+Option+E | `IOSLibraryPresentations` のイコライザーのシートが開く。Close はナビゲーションバーの中にあり、ツールバーは横のバー | 同じ |
| デッキの EQ ランプ | 「Playback Adjustments」のシート（`IPhoneAdjustmentView`、`.medium`）が開き、イコライザーはスクロールした先にある。ツールバーは横のバー | 同じ |
| デッキで Command+Option+E | 何も起きない | デッキのイコライザーのシートを開閉する。ツールバーは横のバー |

10月14日に記録した「Closed のデッキからイコライザーのシートを開けない」は再現しなかった。デッキの EQ ランプは、イコライザー専用のシートではなく再生の調整のシートを開く作りである。

### 原因と変更

- `CompactLibraryCommandContext` は、デッキ（`fullScreenCover`）の表示中に Command+Option+E を無効にしていた。ライブラリのシートはデッキの上に提示できないためである。デッキ専用のイコライザーのシート（`IPhoneDeckView`）は、Open の再生画面のボタンからしか開けなかった。
- デッキのイコライザーのシートの表示状態を `LibraryBrowsingState.showsDeckEqualizer` に移し、デッキの表示中は Command+Option+E がこれを切り替えるようにした。デッキを閉じると（`fullScreenCover` の `onDismiss`）false に戻す。
- デッキでほかの表示が出ている間に開く要求が来たら、`onChange` で false に戻して破棄する。破棄しないと、表示中のシートを閉じた後でイコライザーが勝手に開く（UI テストで確認）。
- 子のビューが自分で開く表示（情報ページのアートワークの拡大表示、キーとスピードのポップオーバー）は、`NestedPresentationPreferenceKey`（Bool を OR で集約する PreferenceKey）でデッキへ伝える。`onPreferenceChange` は `NavigationStack` の内側で読む。

### UI テストの注意

- シミュレーターは、アプリを起動するたびに最初のキー入力を 1 回捨てる。起動後に 5 秒待っても、先に画面をタップしても、最初の Command+Option+E は届かなかった（各条件 2 回）。割り当てのない F19 や Escape を先に送ると、次のコマンドは届いた。`ClosedDuoEqualizerUITests` は起動後に F19 を 1 回送る。実機で同じことが起きるかは確かめていない。
- `--ui-testing-artwork` を付けると、ライブラリの行にも `Artwork` というラベルの画像（22 pt）が並ぶ。拡大表示の画像は `app.images["Artwork"]` では区別できないため、`artworkPreviewImage` の識別子を付けた。
- Closed のデッキでは、Space キーで再生と一時停止は切り替わらなかった（デッキの再生ボタンの表示が変わらない。2 回押して確認）。#112 と関係するかは調べていない。

### 未検証の条件

- デッキの表示中に Open へ開く条件は、[#146](https://github.com/log5r/simple-media-player/issues/146) の修正と検証状況を末尾の「展開中のデッキのイコライザーコマンド」に記録した。実際の3姿勢の遷移確認は未完了である。
- AirPlay の出力先の選択とツールバーのオーバーフローメニューは、SwiftUI の状態から見えないため、その表示中の要求は破棄できない。
- イコライザーのシートでプリセット名の入力ダイアログを表示中に Command+Option+E を押すと、シートごと閉じる可能性がある。ライブラリ側のシートも同じ動作である。

## 2026-11-24　縦向きの再生画面に Space を送る

[Issue #112](https://github.com/log5r/simple-media-player/issues/112) で報告された失敗を、Xcode 27.2（27B52）、iOS 27.2 の Duo Simulator の Open 縦向きで再現した。XCTest の `app.typeKey(.space, modifierFlags: [])` を送っても、再生中の曲は一時停止しなかった。起動後に割り当てのない F19 を先に送っても同じだった。新規作成した同じランタイムの Duo でも再現した。

テスト用に `UIApplication.sendEvent(_:)` へ渡る `UIPressesEvent` を記録すると、XCTest からの Command＋M と Command＋右矢印はアプリに届き、ミュートと曲送りができた。XCTest からの Space に対応する押下は記録されなかった。Device Hub に縦向きの再生画面を表示して「Capture Keyboard」を有効にし、Space を送ると、キーコード 44、文字 U+0020、修飾キーなしの押下と解放が記録された。1回目で一時停止し、2回目で同じ曲が再開した。iPad Pro 13-inch (M5) の compact 表示では、既存の XCTest からの Space で一時停止と再開ができた。

| Duo 縦向きでの確認 | 結果 |
| --- | --- |
| Open・シーンの再生コマンド有効 | 同じ曲の一時停止・再開を確認、UI テスト成功 |
| Book・シーンの再生コマンド有効 | 折り目が active の状態で同じ曲の一時停止・再開を確認、UI テスト成功 |
| Open・`focusedSceneValue(\.allowsDirectPlaybackCommands, true)` を一時的に削除 | Device Hub から Space を送っても再生が続き、テストが一時停止の待機で失敗。提供元を戻すと成功 |

[PR #153](https://github.com/log5r/simple-media-player/pull/153) の Space テストは、Device Hub の Open または Book 縦向きで実行する。`TEST_RUNNER_DUO_INTERACTIVE_KEYBOARD_TESTS=1` を xcodebuild の環境に指定し、`-parallel-testing-enabled NO` で姿勢を選んだ端末を使う。縦向きの再生画面が見えていることを確かめて「Capture Keyboard」を有効にし、ログの `DuoKeyboardStep Press Space for paused` と `DuoKeyboardStep Press Space for playing` でそれぞれ Space を1回押す。対話入力を指定しない Simulator 実行では、この手入力のケースを理由付きでスキップする。

切り分けに使った XCTest からの Command＋右矢印は、Open では曲送りが成功したが、Book で繰り返すと次の曲に移らなかった。Book の Space の検証には Device Hub からの入力を用いた。

この記録の対象は Simulator の内側画面である。Closed のデッキで報告された症状と、実機のハードウェアキーボードは今回検証していない。

## Closed 横向きのツールバーとデッキ（2026年11月28日、#121）

[#121](https://github.com/log5r/simple-media-player/issues/121) の検証で、プレイリストの通常表示では Add Tracks が overflow に隠れることを再現した。Select で編集を始めると、Done と Add Tracks が同時に表示された。`visibilityPriority(.high)` は表示の優先順位を指定するため、表示を保つには不足していた。

そこで、`IPhoneTrackListView` の Add Tracks の配置を `.topBarTrailing` から `.topBarPinnedTrailing` に変更した。Apple の [配置の仕様](https://developer.apple.com/documentation/swiftui/toolbaritemplacement/topbarpinnedtrailing)では、検索中に領域が足りない場合を除いて、固定した項目は overflow に移らない。API は iOS 27.0 以降で使え、本アプリの最低対応バージョンと一致する。変更先は compact のライブラリであり、展開した iPad と macOS は別のツールバーを使う。

検証には Xcode 27.2（27B52）と iPhone Duo の iOS 27.1 Simulator を使い、Device Hub で Closed の横向きへ実際に回転させた。画面は 678 × 466 pt、コンテンツは 594 × 432 pt、右の安全領域は 84 pt、下は 34 pt だった。size class は compact／compact で、division は空だった。レイアウトの強制や XCTest の向き通知で姿勢を代用していない。

### ツールバーの表示と操作

| 画面 | 表示を確認した主要操作 | overflow の内容（実操作とコード照合） |
| --- | --- | --- |
| All Songs | Select の後の Done | Select、並べ替え項目、Export |
| Layout Playlist | 修正後の Add Tracks、Select の後の Done と Add Tracks | Select、Export。修正前は Add Tracks も入っていた |
| Search | Filters。ソフトウェアキーボード表示中も Filters から設定を開き、Done で閉じられた | Select、並べ替え項目、Export |
| デッキの Display | Close | Save adjusted copy、Create AAC Version、Edit Information |
| デッキの Lyrics | Close、Edit Lyrics | このページは歌詞編集のボタンに切り替わる |

Add Tracks を固定した横向きのプレイリストでは、戻る・追加・overflow が並び、標準のタブバーが現在の Playlists アイコンにまとまる。このアイコンを押すとタブの選択メニューが開き、Search へ移動できた。非表示になったタブを直接タップする XCTest の操作では移動できなかったため、回帰テストも表示中のアイコンからメニューを開く。

### スクロールなしのデッキ配置

通常文字サイズの Display ページでは、操作部が左、LED が右に並んだ。シークの割り当ては x 16・y 156・幅 316・高さ 44 pt、LED の割り当て枠は x 348・y 82・幅 230・高さ 282 pt、ページ切り替えは x 16・y 380・幅 562・高さ 44 pt だった。割り当て上は、操作部と LED の間、LED とページ切り替えの間にそれぞれ 16 pt ある。

ただし、添付画像を確認すると、描画した LED の板は幅 267.67 pt・x 329.17 pt まで広がり、隣の Next と AirPlay に少し重なっていた。`PhoneLEDContent` の時刻と補助情報の行には 233.67 pt（時刻 112 × 1.5、補助情報 57.67、間隔 8）が必要で、内側の余白 24 pt とベゼル 10 pt を加えると板の幅は 267.67 pt になる。背景を描画した後の `.frame(width: 230)` は、広がった板を中央に置いたまま外側の測定値だけを 230 pt にするため、割り当て枠の確認だけでは重なりを検出できなかった。情報の実測値も x 346.17・幅 233.67 pt で、割り当て枠からはみ出していた。

修正では、デッキの時刻行に横方向の `ViewThatFits` を使い、1.5 倍の時刻が補助情報と一緒に収まらない場合に 1 倍を選ぶ。補助情報の大きさを保ったまま行に必要な幅を 177.67 pt にし、230 pt の板の内側（196 pt）へ収める。幅があるデッキの 1.5 倍と、小さい帯状の表示の 0.7 倍は維持する。

回帰テストでは、外側の幅を指定する前の `phoneDeckRenderedDisplayMetrics` も測定する。最終コードでは、描画した板が割り当てと同じ x 348・y 82・幅 230・高さ 282 pt になった。情報は x 365・y 96・幅 196・高さ 254 pt、スペクトラムは x 365・y 288・幅 196・高さ 62 pt で、板の内側に収まる。板と操作部が重ならず、ミュート・音量スロット・AirPlay までスクロールなしで操作できることをテストと保存画像で確認した。

### 検証結果

[PR #163](https://github.com/log5r/simple-media-player/pull/163) の最終コミット `1633626` で確認した。

- 修正前：Add Tracks が見つからず操作テストが失敗した（`.build-logs/issue-121-before.xcresult`）。描画した板を測る検証も、x 329.17 と割り当て x 348 の不一致で失敗した（`.build-logs/issue-121-led-overflow-before.xcresult`）。
- Duo Closed 横向き／iOS 27.1：`ClosedDuoLandscapeUITests` の4件が skip なしで成功した。描画と配置、英語・日本語の主要操作とタブ選択メニュー、ソフトウェアキーボード表示中の Filters を確認した（`.build-logs/issue-121-duo-complete.xcresult`、全ログ `.build-logs/issue-121-duo-complete-20261128-013426-25466.log`）。
- `./scripts/test-ios-simulator.sh`：同じ Duo で全982件が skip なしで成功した（`.build-logs/test-results/iOSUnitTests-20261128-013226-23361.xcresult`）。
- iPhone 18 Pro／iOS 27.0：プレイリストの追加・変更・削除と横向きデッキの2件が成功した（`.build-logs/issue-121-iphone.xcresult`）。LED 修正後にも横向きデッキを再実行し、skip なしで成功した（`.build-logs/issue-121-iphone-led-final.xcresult`）。
- macOS 向けビルド成功。既存の `NSAppleMusicUsageDescription` の警告が1件ある。`./scripts/lint.sh --quiet` と `git diff --check` も成功し、lint のベースラインは変更していない。
- 最終画像と各領域の JSON は `.build-logs/issue-121-complete-evidence/` に保存した。割り当て枠だけを測った初期テストで成功と判断せず、実描画の測定と画像の確認を加えている。

今回の対象は Closed 横向きの通常文字サイズである。Open／Book、アクセシビリティ文字サイズ、実機の AirPlay 接続は、この確認の対象に含めていない。

## 展開中のデッキのイコライザーコマンド（2026年11月28日、#146）

Closed でデッキを開いたまま Duo を展開すると、Command+Option+E の提供元が背後のレイアウトに応じて替わる。コード上、Open 横向きの `DetailAreaView` はライブラリのシートとインラインパネルの設定を操作し、縦向きの再生画面には提供元がない場合がある。デッキのシートは別の `showsDeckEqualizer` で管理しているため、表示中のシートと操作先が一致しない。

修正では、レイアウトの分岐より上の `MainView` から、デッキ専用のコマンドをシーンへ提供する。メニューはデッキのコマンドを優先し、操作・有効状態・Show／Hide の文言を同じ値から決める。デッキのコマンドが無効な場合も、背後のライブラリへ操作を適用しない。実行時にもデッキ表示・複数編集・全画面動画を確認し、デッキを閉じる前に取得した操作を破棄する。ほかのデッキのシートが表示中の要求は、従来の提示側のガードで破棄する。macOS は従来のライブラリ用コマンドを使う。

### 回帰の確認方法

`PhoneDeckEqualizerCommandTests` は、ライブラリ用の提供元がある場合とない場合、両シートの表示状態が異なる場合、デッキを閉じた後の古い操作、複数編集と全画面動画への切り替えを確認する。パネル設定の保存値が変わらないことも確認する。

`DuoDeckEqualizerTransitionUITests` の3件は、Closed で開いたシートを表示したまま Open 横向き・Open 縦向き・Book 縦向きへ実際に切り替え、シートの維持、キーボードでの開閉、ライブラリ側の状態維持を確認する。姿勢は3回連続で一致するまで待ち、シート維持後・各開閉後・デッキ終了後にも確認する。実行コマンドと Device Hub の操作手順はリポジトリの `docs/iphone-duo.ja.md` に記載した。

保存値の確認では、起動引数の `-showEqualizerPanel YES` を使わない。起動引数は書き込みより優先され、誤った設定変更を隠すおそれがあるため、`--ui-testing-inline-equalizer` で変更可能な保存値を初期化する。メニューの診断値も期待値から作らず、実際の `FocusedValue` を読み、メニューと同じ解決処理から取得する。

### 検証結果

[コミット `7fb2690`](https://github.com/log5r/simple-media-player/commit/7fb2690)、Xcode 27.2（27B52）で確認した。iOS 27.1 の Duo Simulator を正立した Closed 縦向きに戻すと、`./scripts/test-ios-simulator.sh` の単体テスト987件が skip なしで成功した（`.build-logs/test-results/iOSUnitTests-20261128-024939-56622.xcresult`）。macOS の988件と両プラットフォームのビルド、SwiftLint も成功した。新しい単体テストは5件・11パラメーターケースである。lint のベースラインは変更していない。

同じ Closed 縦向きで `ClosedDuoEqualizerUITests` の3件も skip なしで成功した（`.build-logs/issue-146-closed-regression.xcresult`）。ライブラリとデッキのキーボード開閉、再生の調整とアートワークの拡大表示中に要求を破棄すること、その表示を閉じた後にも保留中の要求が現れないことを確認した。

姿勢テストの直後の全件実行では、既存の `SeekBarLayoutTests.testLongSeekTimesUseTwoRowsOnlyWhenTheyCannotShareTheColumn` が1件・2アサーションで失敗した。同テストのビューは有効な折り目領域を差し引くため、指定幅だけでは実際の表示幅が決まらない。Closed に戻した同じコミットでは成功したが、失敗時のローカルな折り目の寸法は記録していない。xcsift はこの実行で最後の Swift Testing のケースも未完了と表示したが、xcresult の全987件中の失敗は上記1件だけで、最後のケースは成功していた。失敗数は保存した xcresult と照合する。

同日11時台に、[テスト追補 `f526fe5`](https://github.com/log5r/simple-media-player/commit/f526fe5813fc8ba2ee4f12bc1de59df7de88a97e) の手順で Device Hub から実際に姿勢を切り替え、次の3件すべてが成功した。アプリの修正コードは上記 `7fb2690` から変えていない。どのケースも Closed で開いた EQ シートの維持、Command+Option+E による非表示→再表示→非表示、デッキ終了を確認した。各段階で項目 ID・キュー・再生世代・一時停止状態が変わらず、ライブラリの EQ シートは非表示、変更可能な保存済みパネル設定は有効のままだった。

| 実遷移 | 成功したケース | 最終姿勢の診断 | 結果バンドル |
| --- | --- | --- | --- |
| Closed → Open 横向き | `testDeckEqualizerSurvivesOpeningToLandscape`（148.651秒） | expanded・portrait=false・active division=false | `.build-logs/issue-146-three-postures-unlocked.xcresult` |
| Closed → Open 縦向き | `testDeckEqualizerSurvivesOpeningToPortrait`（233.227秒） | expanded・portrait=true・active division=false | 同上 |
| Closed → Book 縦向き | `testDeckEqualizerSurvivesOpeningToBook`（148.033秒） | expanded・portrait=true・active division=true | `.build-logs/issue-146-book-verified.xcresult` |

最初のバンドル全体は2件成功・1件失敗・skip 0であり、Book は展開前のキー入力待機で失敗した。その時点のショートカット転送は OFF だった。設定と回転後のホスト側フォーカスを整えた Book の再実行は1件成功・失敗0・skip 0だった。合計の成功ケースを、単一の実行ですべて成功した結果と混同しない。最終診断の JSON と一覧は `.build-logs/issue-146-unlocked-evidence/completed-postures.json` に保存した。

シートと内側画面は CUA の Device Hub 画像で目視確認し、姿勢は XCTest の寸法・折り目領域でも確認した。XCTest の標準画像は非表示の外側画面を取得して黒くなるため、目視の証拠には使わなかった。初期の弱い横向きテストも最終診断が Book だったため成功数には含めず、姿勢の3回連続一致と各操作後の再確認を加えたテストで上表の結果を得た。

Show／Hide は、実際の `FocusedValue` をメニューと同じ解決処理に渡した値が、シートの表示と一致することを全姿勢で確認した。これはシステムが描画したメニューそのものの目視確認とは区別する。この Duo 環境では Command を保持してもショートカット一覧が表示されず、その一覧の描画は確認していない。

検証後は Duo を Closed 縦向きへ戻し、General のショートカット転送 ON、ハードウェアキーボードの既定 ON、Secure keyboard entry OFF と、Capture Keyboard OFF を実画面で再確認した。端末個別のハードウェアキーボードも下記ログのとおり ON に復元済みである。

復元後に最終ソースで `./scripts/test-ios-simulator.sh` を再実行し、987件成功・失敗0・skip 0を xcresult で確認した（`.build-logs/test-results/iOSUnitTests-20261128-111930-10084.xcresult`）。追補中の macOS arm64 ビルドも成功し（`.build-logs/issue-146-followup-macos-build-20261128-033606-76716.log`）、最終の `./scripts/lint.sh --quiet` と `git diff --check` も成功した。

### Device Hub の AX 応答停止の調査

03:05:31 に Device Hub を3秒間サンプリングすると、主スレッドの2055サンプルはすべて AX 階層の取得中だった。`_XCopyHierarchy` から `AXPMacPlatformElement`、`AXPTranslator`、SimulatorKit を経由し、2053サンプルでセマフォの期限付き待機に入っていた。`SimDevice.sendAccessibilityRequestAsync` も記録されている。証跡は `.build-logs/issue-146-devicehub-hang-sample-immediate.txt` に保存した。確認できたのは、埋め込み Simulator の AX 問い合わせが Device Hub の主スレッドを占有する状態である。

この状態は、XCTest の AX 取得をファイルゲートで止めていても発生した。OS ログには、表示情報の更新に続いて SimulatorKit の `failed to get accessibility response for request` が記録された試行もある。折り操作後にテスト側の向きは変化していたため、CUA の `noWindowsAvailable` だけでは操作が未実行だったとは判断できない。ゲートだけでは Device Hub の AX 応答停止を避けられなかった。

操作を再開できた手順では、Device Hub の General にある `Send keyboard shortcuts to device` を元の ON に保ち、姿勢変更中は Capture Keyboard を OFF、デバイスへのキー入力時は ON にした。回転にはツールバーの Rotate Right または Device → Orientation メニューを使った。回転後にキーが反応しなくなった場合は、前面のイコライザーシートの空白部分をクリックし、F19 を送ってから Command+Option+E を実行した。姿勢・キー・メニューの操作は確認ファイルのゲートで区切り、操作完了後に XCTest の検査を再開して、項目・キュー・再生世代と実際の姿勢を照合する。

切り分け中の Simulate Hardware Keyboard の変更は元に戻した。Device Hub の HIDManager は03:18:11に `changed to false`、03:19:47に `changed to true` を記録しており、最後の状態は変更前と同じ ON である。ゲストの `HardwareKeyboardLastSeen` は過去の認識履歴なので、現在の接続状態の根拠には使わない。Secure keyboard entry は変更していない。

## Closed のアクセシビリティ（2026年11月28日、#113）

[修正前のコミット `309b4ab`](https://github.com/log5r/simple-media-player/commit/309b4ab0ba6f75da7715c8b5ddb84364b60327a3) と [修正後のコミット `2a20ac4`](https://github.com/log5r/simple-media-player/commit/2a20ac4) を Xcode 27.2（27B52）でビルドし、iOS 27.1（24A94401）の iPhone Duo Simulator で確認した。Device Hub で Closed の外側画面を縦向きにした。外側画面は 466 × 678 pt、画像は 1398 × 2034 px だった。英語のアプリをダークモード、標準文字サイズで表示し、検証用の曲で操作した。

設定のオン・オフは Xcode の `devicectl` で切り替え、各起動の前に読み返した。下記の `device` には起動中の Duo Simulator の UDID を指定する。2つの設定はそれぞれ単独で有効にした。検証後に初期値を復元した。

```sh
xcrun devicectl device info appearance --device "$device"
xcrun devicectl device settings appearance --device "$device" \
  --reduce-transparency on --reduce-motion off
xcrun devicectl device settings appearance --device "$device" \
  --reduce-transparency off --reduce-motion on
```

「透明度を下げる」を有効にしたライブラリでは、右側の More とタブに背景があり、ライブラリ・プレイリスト・ビデオ・検索のアイコンを判別できた。有効時と無効時の画像を同じ画面で比較した。デッキでも右側の Close、More、歌詞ページの編集ボタンを判別でき、Display と Lyrics を切り替えられた。ライブラリの比較画像は `.build-logs/issue113-transparency-compare.png`、デッキは `.build-logs/issue113-manual-evidence/Transparency-deck.png` に保存した。

### 視差効果を減らす

修正前は、この設定を有効にしても、デッキの `fullScreenCover` が下からせり上がった。再生中の長い曲名は設定に従って停止していた。約3秒おきに撮った3枚から同じ曲名領域を切り出すと、オンでは画素が一致し、オフでは文字が左へ移動した。時計は両方で進んだ。比較画像は `.build-logs/issue113-manual-evidence/marquee-comparison.png` に保存した。

修正では、再生ドック、閉じるボタン、コンパクト表示のビデオコマンドなどが共通の `Binding` を通じてデッキの表示状態を更新する。設定が有効なときは、この Binding の `Transaction` でアニメーションを無効にする。[SwiftUI の Transaction](https://developer.apple.com/documentation/swiftui/transaction)

修正後の開閉を外側画面の録画で比較した。30 fps にそろえた画像でデッキ上端を追うと、設定オンでは開くときも閉じるときも途中位置のフレームがなかった。設定オフでは開くときに11枚、閉じるときに10枚の途中フレームがあった。オフでデッキを開いてからアプリを再起動せず設定をオンにすると、閉じるときの途中フレームもなくなった。歌詞への切り替えとデッキを閉じた後の再生継続も確認した。修正後の録画は `.build-logs/issue113-fixed-deck-motion.mp4` に保存した。

### VoiceOver

`XCUIDevice.shared.voiceOverService` を有効にし、実際の読み上げ文字列を結果バンドルに保存した。ライブラリでは右側の More、曲名とアーティスト、再生ドックの Now Playing と曲名を確認した。「All Songs → Albums → All Songs」は次と前への移動で確認した。デッキでは「Stop → Previous Track → Pause」の順序と、Lyrics、Edit Lyrics、Close の読み上げを確認した。[Apple の XCTest VoiceOver API](https://developer.apple.com/documentation/xcuiautomation/xcuivoiceoverservice)

読み上げを確認したコントロールをその位置でダブルタップし、曲一覧を開く、曲を再生する、デッキを開く、一時停止する、歌詞を表示する、デッキを閉じる、の各操作を確認した。試行中、XCTest から画面中央へ送ったダブルタップは、その座標にあった Genres を開いた。XCTest からの Control＋Option＋Space では曲一覧が開かなかった。対象コントロールの位置で操作した試験は1件成功、失敗とスキップは0件だった。`.build-logs/issue113-voiceover-focused.xcresult` に読み上げと操作を保存した。XCTest の実行時警告が1件あった。

修正後は「視差効果を減らす」も有効にして `ClosedDuoAccessibilityUITests` を再実行した。1件成功、失敗とスキップは0件。結果は `.build-logs/issue113-final-voiceover.xcresult` に保存した。再実行する場合は Device Hub で Closed 縦向きを選び、`TEST_RUNNER_DUO_VOICEOVER_TESTS=1` を指定して `-only-testing:SimpleMediaPlayerUITests/ClosedDuoAccessibilityUITests` を実行する。

修正版で `./scripts/test-ios-simulator.sh` を実行し、987件成功、失敗とスキップは0件だった。結果は `.build-logs/test-results/iOSUnitTests-20261128-123239-46786.xcresult` に保存した。macOS arm64 ビルド、SwiftLint の strict モード、`git diff --check` も成功した。検証後は `devicectl` で「透明度を下げる」、「視差効果を減らす」、VoiceOver がいずれも初期値のオフに戻ったことを確認した。

## Open 横向きのライブラリにあるシークバーと音量行（2026年11月29日、#114）

Duo を Open 横向きにしたときのライブラリ下部パネルを対象とする。従来のシークバーはライブラリ全幅を使うため、残り時間の右端がパネル内の LED 板の右端とずれる。音量行は、Duo のデッキで使っている既存のミュート、音量スロット、AirPlay の順にそろえる。[Issue #114](https://github.com/log5r/simple-media-player/issues/114)

適用条件は、ライブラリが広い画面の表示を使い、画面分割領域が報告され、その分割領域が非アクティブで、画面が横向きであること。画面の向きはソフトウェアキーボードの影響を除いた寸法で判定する。検索時に表示領域の高さが減っても、シークバーや音量行が切り替わらないようにするためである。

シークバーは下部パネルに配置する。左右端は `AdaptiveBottomPanelPlacement` が求めた領域から算出し、左端を操作領域の左端から 8 pt、右端を LED 領域の右端から 7 pt 内側とする。8 pt は操作部の余白、7 pt は LED 板の外側の余白に当たる。シーク行の高さは文字サイズに応じて測定し、その下に操作部と LED 板を置く。音量行は既存のデッキと同じ部品を使い、操作領域の 8 pt の余白内に配置する。

### 確認方法

残り時間と LED 板の右端がそろうという記述は #114 時点のもの。現在の右端の検証方法は [#175 の記録](#open-横向きのスペクトラムとセーフエリア2026年11月30日175) を参照する。

- `AdaptiveBottomPanelTests` で、操作部と LED を左右に並べる幅、上下に並べる幅の双方について、予約領域を避けた配置からシークバーの左右端を求めることを確かめる。
- Device Hub で Duo を Open 横向きにし、`DuoPlayerDesignUITests/testLandscapeLEDConsumesRightHalf` を実行する。経過時間の左端を操作領域の左端＋8 pt、残り時間の右端を LED 板の右端と照合する。音量行の並びとタッチ領域、シークスライダーに触れられることも確認する。
- `IPadLayoutUITests` と macOS の `SimpleMediaPlayerUITests/testMainPlayerScreenExposesEveryAppOwnedButton` で、ライブラリに音量の増減ボタンがあることを確認する。

### 検証結果

Xcode 27.2（27B52）と iOS 27.1 の iPhone Duo Simulator で、修正前の `0cf7615` と修正後の `e0fd1cd` を同じ Open 横向きで起動した。画面は 951 × 669 pt、ライブラリのコンテンツ領域は 867 × 635 pt だった。3 倍解像度の画像で文字の明るい画素を比較すると、経過時間の左端は約 29 pt から約 9 pt、残り時間の右端は約 837 pt から約 858 pt に移った。UI テストでは文字のアクセシビリティフレームを使い、経過時間の左端と操作部、残り時間の右端と LED 板が 2 pt 以内でそろうことを確認した。最大アクセシビリティ文字サイズでも、経過時間・残り時間の全文がスライダーの下に表示された。[PR #166](https://github.com/log5r/simple-media-player/pull/166)

- Duo の Open 横向きと半折り横向きで UI テストが各 1 件、iPad Pro 13-inch (M5)（iPadOS 27.0）で音量ボタンと最大文字サイズのシーク時刻の UI テストが 2 件成功した。失敗とスキップは 0 件だった。
- `./scripts/test-ios-simulator.sh` は 988 件成功した。macOS arm64 の `AdaptiveBottomPanelTests`、SwiftLint strict、`git diff --check` も成功した。
- GitHub ホスト上の Xcode 27.1（27A9275）で macOS UI テストが 26 件成功した。PR の Swift CI も macOS と iOS Simulator の両方が成功した。 [macOS UI Tests](https://github.com/log5r/simple-media-player/actions/runs/46237522470) · [Swift CI](https://github.com/log5r/simple-media-player/actions/runs/46237491935)

## Open の Split View と Book のシート（2026年11月29日、#124）

Xcode 27.2（27B52）と iOS 27.1 の iPhone Duo Simulator を用いた。Device Hub で Open 横向きにし、ホーム画面で SimpleMediaPlayer のアイコンを長押しして「Split View で開く」を選び、Safari を開く。左右の入れ替えには、SimpleMediaPlayer のホームインジケータから上へドラッグし、いったん止めてから反対側へ移す操作を使った。撮影には `simctl io <UDID> screenshot --display=LCD-1 <path>` を使い、`--ui-testing-duo-layout` の診断値も記録した。[Issue #124](https://github.com/log5r/simple-media-player/issues/124) · [Apple の Split View の操作手順](https://support.apple.com/en-ie/guide/iphone/iphrj13y9uxz/ios)

左右とも横のサイズクラスは compact だった。左側では縦ツールバーとタブバーが左外側、右側では右外側へ移った。右側のコンテンツ幅は385 pt、右の安全領域は84 ptだった。どちら側でも「Select」で曲を選ぶと「Edit Selected」が再生ドックの上に出て、縦タブバーと重ならなかった。分割ペアを解除した Open 横向きでは横のサイズクラスは regular、コンテンツ幅は867 ptで、右側の縦ツールバーと下部パネルの操作部に重なりはなかった。この環境の Split View では左右とも広い画面用の下部パネルは表示されなかった。

右側の「Edit Selected」から編集シートを開くと、アートワークの「Add Image…」と「Remove」が数文字ずつ改行された。トグルと固定幅の見出しに加え、プレビューが同じ行の幅を使うためである。プレビューの横に操作を置ける場合は横に並べ、入りきらない場合はプレビューの下にボタンを並べる。iPhone 18 Pro（iOS 27.0）の `CompactSelectionToolbarUITests` でも修正前の「Add Image…」が幅35 pt、高さ約86 ptになり、回帰チェックが失敗した。

Book 横向きでは、診断値で折り目の `division` が active、領域の中央が画面の x=475.5 pt と確認できた。Settings、Filters（Advanced Search）、曲のコンテキストメニューから開いた Get Info、再生パネルの Key ポップオーバーは、いずれも折り目の中央を越えなかった。設定、フィルター、曲情報は SwiftUI の標準シート、Key は標準ポップオーバーで表示している。[Apple の予約領域と標準コンテナの解説](https://developer.apple.com/videos/play/tech-talks/111463/)

Simulator では内側カメラに対応する `occlusion` は inactive だった。右端のシステム表示に対応する active 領域は観測した。内側カメラ使用中の操作部との重なりは実機で未確認である。

修正後は Split View の左右で編集シートを開き、アートワークのプレビューの下に画像追加と削除が各1行で表示されることを確認した。比較画像はローカルの `.build-logs/issue-124/` に保存した。iPhone 18 Pro の英語・日本語の画面テストは2件、iPad Pro 13-inch（M5、iPadOS 27.0）の一括編集テストは1件成功した。iOS Simulator 単体テスト988件、macOS の配置単体テスト25件、SwiftLint strict も成功した。[PR #167](https://github.com/log5r/simple-media-player/pull/167)

## Closed から Open 横向きに切り替えたデッキ（2026年11月29日、#122）

Xcode 27.2（27B52）と iOS 27.1 の iPhone Duo Simulator を用いた。Closed 縦向きで再生ドックを押してデッキを開き、そのまま Device Hub で Open 横向きに切り替えた。英語・標準文字サイズの音声再生画面で、操作列とページ切り替えの位置を計測した。 [Issue #122](https://github.com/log5r/simple-media-player/issues/122) · [PR #168](https://github.com/log5r/simple-media-player/pull/168)

| 測定箇所 | 画面上の x 座標（pt） |
| --- | ---: |
| 左の操作領域の左端 | 0 |
| シークの左端 | 16.08 |
| 再生操作行の左端 | 16.67 |
| 音量行の左端 | 15.50 |
| 画面移動ボタン列の左端 | 16 |
| ページ切り替えの左端・右端 | 16、851 |
| LED 板の右端 | 851 |

Library・Equalizer・Details・Settings の4個は、幅約96 pt、高さ44 ptのセルで横一列に並んだ。内側画面の撮影画像で再生・音量の操作部と同じ輪郭・影を確認した。ビューでは共通の `iPhoneDeckControlFrame` が角丸3 pt、輪郭、影を描く。実測値は左の余白16 ptおよび右端の一致を満たしたため、デッキの表示実装には測定用の DEBUG 診断を加えた。

### 再実行

Device Hub で Closed 縦向きを選ぶ。次のコマンドで診断付きの UI テストを起動し、ログに `DuoPostureStep Open landscape` が出たら Open を選んで横向きに回す。画面が縦向きに戻る場合は、回転ボタンを押して実画面が横向きになることを確かめる。テストはデッキを閉じた後に、展開レイアウト、横向き、折り目による分割が無効であることも確認する。

```sh
TEST_RUNNER_DUO_INTERACTIVE_POSE_TESTS=1 \
  ./scripts/ci-xcodebuild.sh duo-deck-alignment \
  -project SimpleMediaPlayer.xcodeproj -scheme SimpleMediaPlayer \
  -destination 'platform=iOS Simulator,id=<Duo UDID>' \
  -only-testing:SimpleMediaPlayerUITests/DuoPlayerDesignUITests/testOpenLandscapeDeckAlignsControlsAndPageSwitcher \
  -parallel-testing-enabled NO test
```

姿勢変更中に XCTest のアクセシビリティ問い合わせを止めるには、`TEST_RUNNER_DUO_INTERACTIVE_GATE_TOKEN=issue122` も指定する。切り替えを終えてから、ログの `DuoInteractiveGate` に出たパスに `touch` でファイルを作るとテストが再開する。検証時はこの待機中に `xcrun simctl io <Duo UDID> screenshot --display=LCD-1 <path>` で内側画面を撮影した。

配置の UI テストと、同じ姿勢切り替えを共用する最大アクセシビリティ文字サイズのシーク時刻テストが各1件成功した。後者の初回は横向きで起動して skip したため、Device Hub で Closed のまま Device → Orientation → Portrait を選び直して再実行した。iOS Simulator の単体テストは988件成功し、失敗・skip は0件だった。

## Open 横向きのスペクトラムとセーフエリア（2026年11月30日、#175）

Duo を完全に開いて横向きにしたとき、ライブラリの下部パネルはセーフエリア内の寸法から LED を配置していた。縦ツールバーの下でも右側の余白が残り、スペクトラムは画面下側の余白にも届かなかった。 [Issue #175](https://github.com/log5r/simple-media-player/issues/175)

シークバーと操作部はセーフエリア内のパネル寸法で配置する。LED の描画領域を測る `GeometryReader` では、コンテナの右端と下端のセーフエリアまで提案サイズを広げる。表示領域がパネルの境界に接していて、追加分がシステムの予約領域に重ならない辺だけを広げる。狭いウィンドウで LED と操作部が上下に並ぶ場合は、LED の下端を操作部の上端に合わせる。ソフトウェアキーボードは引き続き SwiftUI のレイアウトに反映する。 [SwiftUI の ignoresSafeArea](https://developer.apple.com/documentation/swiftui/view/ignoressafearea(_:edges:)) · [PR #176](https://github.com/log5r/simple-media-player/pull/176)

Xcode 27.2（27B52）と iOS 27.1（24A94401）の iPhone Duo Simulator を用いた。Open 横向きで `DuoPlayerDesignUITests/testLandscapeLEDConsumesRightHalf` を実行すると、修正前の LED 領域の右端は 867 pt で、期待値 951 pt に 84 pt 届かなかった。修正後は LED 領域とスペクトラムが右側・下側のセーフエリアに広がり、シークの残り時間はセーフエリアの右端から 7 pt 内側に収まった。44 pt の再生操作とシークスライダーにも触れられることをテストで確認した。内側画面の比較画像はローカルの `.build-logs/issue-175-duo-open-before.jpg` と `.build-logs/issue-175-duo-open-after.jpg` に保存した。

半折り横向きでは `testPartiallyFoldedLandscapePanelsMeetTheDivisionFrame` が成功した。iPadOS 27.0 の再生パネルと最大文字サイズのシーク時刻の UI テストは 2 件、macOS arm64 の配置テストは 15 件、iOS Simulator の単体テストは 990 件成功した。SwiftLint の strict モードでも違反は 0 件だった。iPhone Duo 実機と Open 横向きのソフトウェアキーボード表示中の動作は未確認。

## 再生中の画面回転とシーン更新の応答停止（2026年12月2日）

iOS 27.2.1 の iPhone Duo で、音楽は続くのに回転後の画面描画とタップが止まる報告があった。12月2日のアプリの診断レポート4件はすべて watchdog による終了だった。3件はシーン更新の10秒超過、1件は終了処理の5秒超過だった。メインスレッドには画面レイアウトのスタックがあり、1件ではナビゲーションバー内の検索欄の配置、2件ではシーンのスナップショット作成中の SwiftUI 更新が記録されていた。11月30日のレポートにもスナップショット作成中の同じタイムアウトがある。終了時のスタックだけでは、更新を繰り返した最初のビューまでは特定できない。

以前はキーボードを無視する背景ビューが測った寸法を `@State` に保存し、ルートが次の描画で縦横を選んでいた。このため回転中は、現在の分割領域と回転前の寸法からナビゲーションを組み立てることがあった。展開表示では、現在の `GeometryProxy` が返す division の長辺から向きを選べる。縦に延びる division なら横向きのライブラリ、横に延びる division なら縦向きのプレーヤーを使う。Open でも `.includeInactive` で長辺を取得できる。キーボードで短くなった表示領域は従来どおり本文の配置に使う。Closed から開いた全画面デッキでも同じ判定を使う。

`DuoLayoutUITests/testExpandedPlaybackControlsAndRotationPreservePlayback` は、Device Hub の Open で横から縦へ実画面を回し、シークバーの経過秒の更新、一時停止と再開、同じ曲・キュー・再生世代の維持を確かめる。回転は表示寸法の変化で確認する。修正前の iOS 27.1 Simulator でも2往復は成功し、実機の停止は再現しなかった。

修正後は Xcode 27.2 の iOS 27.1 Duo Simulator で、有音のテスト曲を再生しながら横→縦→横を2往復した。各回転後に経過秒が進み、左右の音声レベルが正で、曲・キュー・再生世代が同じだった。縦向きでホーム画面へ移ってからアプリに戻り、一時停止し、横向きで再開できた。別の UI テストでは、ソフトウェアキーボードを実際に表示し、縦向きの Library で検索、絞り込み、検索終了まで確認した。iPadOS 27.0 と macOS の関連単体テストは各26件成功した。

iOS 27.1 Simulator の単体テスト一式は993件成功した。SwiftLint（strict）と差分の空白検査も通過した。iOS 27.2.1 の実機では、署名済み Release 版のインストールと通常起動を確認した。

その後、報告者が同じ iPhone Duo 実機で修正版を試し、再生中に画面を回転しても問題が起きなかったことを確認した。
