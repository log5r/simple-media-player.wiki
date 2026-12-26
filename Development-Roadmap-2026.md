# SimpleMediaPlayer 開発ロードマップ

作成日　2026年12月26日　｜　[技術調査・製品比較・性能の測定条件](https://github.com/log5r/simple-media-player/wiki/Media-Player-Technology-2026)　｜　[未完了のIssueを見る](https://github.com/log5r/simple-media-player/issues?q=is%3Aissue%20is%3Aopen%20created%3A2026-12-26T07%3A11%3A35Z..2026-12-26T07%3A17%3A11Z%20sort%3Acreated-asc)

全36件の開発候補を、利用頻度、既存の実装を生かせる範囲、前提となる作業、検証の負担から5段階に分けた。Phaseは着手順の提案で、リリース時期は未定。機能名を選ぶと、詳細な完了条件、検証方法、調査時点のコードを記載したIssueが開く。進捗は各Issueで管理する。「未完了」のリンクは今回登録した分を作成日時で絞り込む。

| 段階 | 目的 | Issue数 | 進捗 |
| --- | --- | ---: | --- |
| [Phase 1](#phase-1) | 日常の再生操作を整える | 7 | [未完了を表示](https://github.com/log5r/simple-media-player/issues?q=is%3Aissue%20is%3Aopen%20created%3A2026-12-26T07%3A11%3A35Z..2026-12-26T07%3A12%3A13Z%20sort%3Acreated-asc) |
| [Phase 2](#phase-2) | 再生とライブラリを高速化する | 7 | [未完了を表示](https://github.com/log5r/simple-media-player/issues?q=is%3Aissue%20is%3Aopen%20created%3A2026-12-26T07%3A12%3A18Z..2026-12-26T07%3A12%3A46Z%20sort%3Acreated-asc) |
| [Phase 3](#phase-3) | Appleの再生機能と連携する | 7 | [未完了を表示](https://github.com/log5r/simple-media-player/issues?q=is%3Aissue%20is%3Aopen%20created%3A2026-12-26T07%3A13%3A44Z..2026-12-26T07%3A14%3A14Z%20sort%3Acreated-asc) |
| [Phase 4](#phase-4) | 楽曲解析を練習と選曲に活用する | 8 | [未完了を表示](https://github.com/log5r/simple-media-player/issues?q=is%3Aissue%20is%3Aopen%20created%3A2026-12-26T07%3A16%3A03Z..2026-12-26T07%3A16%3A38Z%20sort%3Acreated-asc) |
| [Phase 5](#phase-5) | 高度な音声処理とAIを試す | 7 | [未完了を表示](https://github.com/log5r/simple-media-player/issues?q=is%3Aissue%20is%3Aopen%20created%3A2026-12-26T07%3A16%3A43Z..2026-12-26T07%3A17%3A11Z%20sort%3Acreated-asc) |

## 最初に着手する作業

- **再生順を決める**　[キュー管理 #218](https://github.com/log5r/simple-media-player/issues/218)を先に整える。次の曲が確定すれば、リピート・シャッフルの操作、次曲表示、先読みを同じ順番で動かせる。
- **変更前の性能を残す**　[大規模ライブラリの計測 #228](https://github.com/log5r/simple-media-player/issues/228)はPhase 1と並行して開始できる。[差分更新 #229](https://github.com/log5r/simple-media-player/issues/229)と[並べ替えの再利用 #230](https://github.com/log5r/simple-media-player/issues/230)の前に、同じデータで比較できる状態を作る。
- **独立して進める改善**　[歌詞同期 #221](https://github.com/log5r/simple-media-player/issues/221)と[動画の再生開始 #224](https://github.com/log5r/simple-media-player/issues/224)はキューの変更を待たずに検証できる。

## Phase 1

**日常の再生操作を整える**　｜　[この段階の未完了Issue](https://github.com/log5r/simple-media-player/issues?q=is%3Aissue%20is%3Aopen%20created%3A2026-12-26T07%3A11%3A35Z..2026-12-26T07%3A12%3A13Z%20sort%3Acreated-asc)

まずキューの各項目を識別できるようにし、その順番を使ってリピートとシャッフルを実装する。歌詞同期から行の選択へ進める作業と、動画の続き再生・開始時間の改善は並行して進められる。

| 機能とIssue | 主な確認点 |
| --- | --- |
| [#218 「次に再生」で曲の追加・並べ替え・取り除きを行えるようにする](https://github.com/log5r/simple-media-player/issues/218) | 同じ曲が複数回あるキューでも、再生中の位置と保存済みプレイリストを保つ。 |
| [#219 1曲リピートと全曲リピートを切り替えられるようにする](https://github.com/log5r/simple-media-player/issues/219) | 自然終了と手動の曲送りを区別し、先頭・末尾・1曲だけのキューを試す。 |
| [#220 再生キューをシャッフルし、元の曲順に戻せるようにする](https://github.com/log5r/simple-media-player/issues/220) | 切り替え時に再生位置を維持し、オフで元の順に戻す。 |
| [#221 詳細パネルとシートでも時刻付き歌詞を現在行まで自動スクロールする](https://github.com/log5r/simple-media-player/issues/221) | デッキ、詳細パネル、シートで同じ行が強調される。 |
| [#222 時刻付き歌詞の行をクリック・タップして再生位置を移動する](https://github.com/log5r/simple-media-player/issues/222) | キーボードやVoiceOverでも行を選べて、時刻のない歌詞は誤操作しない。 |
| [#223 動画ごとに前回の再生位置を保存し、続きから再生できるようにする](https://github.com/log5r/simple-media-player/issues/223) | 再起動後の復元、最後まで見た場合、削除・差し替えを確認する。 |
| [#224 動画の再生開始をフレームレートやビットレートの取得から切り離す](https://github.com/log5r/simple-media-player/issues/224) | 詳細情報が遅れたり取得に失敗したりしても再生できる。 |

## Phase 2

**再生とライブラリを高速化する**　｜　[この段階の未完了Issue](https://github.com/log5r/simple-media-player/issues?q=is%3Aissue%20is%3Aopen%20created%3A2026-12-26T07%3A12%3A18Z..2026-12-26T07%3A12%3A46Z%20sort%3Acreated-asc)

次曲の予測はPhase 1のキューを使う。通常の先読みを整えてから追加形式のデコードと音量補正を検証する。ライブラリでは先に基準値を取り、各改善の寄与を分けて測る。

| 機能とIssue | 主な確認点 |
| --- | --- |
| [#225 再生キューの次の1曲を先読みして曲の切り替えを速くする](https://github.com/log5r/simple-media-player/issues/225) | 候補を1件に絞り、曲順変更や停止の後に前の準備結果で再生しない。 |
| [#226 次の曲がWMA・WavPack・APE・Musepackなら事前にデコードする](https://github.com/log5r/simple-media-player/issues/226) | 再生・解析と変換を共有し、失敗や中断で不完全なCAFを残さない。 |
| [#227 音量の自動調整が有効なときに次の曲の補正値を事前に取得する](https://github.com/log5r/simple-media-player/issues/227) | 補正のオン・オフと保存済み・未計測を分けて冒頭の音量を比べる。 |
| [#228 大規模ライブラリの表示・検索・取り込み性能を繰り返し測れるようにする](https://github.com/log5r/simple-media-player/issues/228) | 1万・5万・10万曲で、操作ごとの待ち時間とCPU・メモリの基準値を取る。 |
| [#229 大量取り込み中のライブラリ一覧を追加分だけ更新する](https://github.com/log5r/simple-media-player/issues/229) | 純粋な追加の処理量を減らし、削除・追加が混在しても一覧を正しく保つ。 |
| [#230 ライブラリの検索中に並べ替え済みの曲順を再利用する](https://github.com/log5r/simple-media-player/issues/230) | 連続検索で並べ替えの回数を減らし、編集後にも表示順を保つ。 |
| [#231 動画の音声解析が不要な間はタイマーを止めて消費電力を抑える](https://github.com/log5r/simple-media-player/issues/231) | 非表示・一時停止・バックグラウンドでの起動回数と復帰後の表示を測る。 |

## Phase 3

**Appleの再生機能と連携する**　｜　[この段階の未完了Issue](https://github.com/log5r/simple-media-player/issues?q=is%3Aissue%20is%3Aopen%20created%3A2026-12-26T07%3A13%3A44Z..2026-12-26T07%3A14%3A14Z%20sort%3Acreated-asc)

システムに再生情報を公開してから、外部操作と中断・復帰を確認する。動画のプレビュー生成と代表画像の表示では、縮小画像の取得・キャンセル・キャッシュを共有できる。

| 機能とIssue | 主な確認点 |
| --- | --- |
| [#232 システムの「再生中」（Now Playing）に曲や動画の情報を表示する](https://github.com/log5r/simple-media-player/issues/232) | 曲と動画を切り替え、画像や経過時間が古い状態に戻らないことを確認する。 |
| [#233 ロック画面やイヤホンから再生・一時停止・曲送りを操作できるようにする](https://github.com/log5r/simple-media-player/issues/233) | 外部の操作1回でアプリ内と同じ動作が1回だけ発生する。 |
| [#234 iPhone・iPadで画面ロック後も音声を再生し、通話などの中断に対応する](https://github.com/log5r/simple-media-player/issues/234) | 実機で画面ロック、次曲移行、通話からの復帰と利用者による停止を試す。 |
| [#235 動画をピクチャ・イン・ピクチャ（PiP）で再生できるようにする](https://github.com/log5r/simple-media-player/issues/235) | 開始できる条件を表示し、終了時に同じ動画と再生位置へ戻る。 |
| [#236 動画の埋め込み字幕と複数の音声トラックを選択できるようにする](https://github.com/log5r/simple-media-player/issues/236) | 言語変更後も字幕、聞こえる音、EQ、スペクトラムが選択に追従する。 |
| [#237 動画のシークバーをドラッグ中に移動先の場面をプレビューする](https://github.com/log5r/simple-media-player/issues/237) | ドラッグ中は画像だけを更新し、操作確定時に一度だけ移動する。 |
| [#238 Media Intelligence で動画の代表画像を選び、ライブラリに表示する](https://github.com/log5r/simple-media-player/issues/238) | 黒い先頭や縦動画で試し、埋め込み画像や利用者の意図的な削除を尊重する。 |

## Phase 4

**楽曲解析を練習と選曲に活用する**　｜　[この段階の未完了Issue](https://github.com/log5r/simple-media-player/issues?q=is%3Aissue%20is%3Aopen%20created%3A2026-12-26T07%3A16%3A03Z..2026-12-26T07%3A16%3A38Z%20sort%3Acreated-asc)

練習機能は手動のA–B指定から始める。選曲機能は検索条件を保存できるようにし、原曲の解析値を加える。シャッフルは現在のキューを並べ替え、類似曲検索はライブラリから候補を追加する。

| 機能とIssue | 主な確認点 |
| --- | --- |
| [#239 曲中にA点とB点を指定して区間を繰り返し再生する](https://github.com/log5r/simple-media-player/issues/239) | 解析なしでも区間を指定・解除でき、繰り返しても境界がずれない。 |
| [#240 拍・小節・セクションに合わせてリピート区間を指定する](https://github.com/log5r/simple-media-player/issues/240) | テンポ変化や拍子の誤判定があっても手動で端点を調整できる。 |
| [#241 曲ごとに名前付きのキューポイントを保存して移動する](https://github.com/log5r/simple-media-player/issues/241) | 曲ごとの位置と名前が、再起動後も残る。 |
| [#242 ボーカルや楽器が鳴っている区間をLEDパネルに表示する](https://github.com/log5r/simple-media-player/issues/242) | パートが鳴っている区間を原曲の時間軸に重ね、未解析と無音を区別する。 |
| [#243 検索条件をスマートプレイリストとして保存し自動更新する](https://github.com/log5r/simple-media-player/issues/243) | 条件を保存して再起動し、追加・編集・削除後の対象曲を照合する。 |
| [#244 原曲のBPMとキーでライブラリを絞り込む](https://github.com/log5r/simple-media-player/issues/244) | 速度・ピッチを変更しても原曲の検索結果は変わらない。 |
| [#245 最近聴いた曲を後ろに回すスマートシャッフルを追加する](https://github.com/log5r/simple-media-player/issues/245) | 履歴が少ない場合や重複のあるキューでも項目の数を保つ。 |
| [#246 再生中の曲に似た曲をライブラリから探して次に再生する](https://github.com/log5r/simple-media-player/issues/246) | 候補と根拠を表示し、利用者が選んだ曲だけをキューへ加える。 |

## Phase 5

**高度な音声処理とAIを試す**　｜　[この段階の未完了Issue](https://github.com/log5r/simple-media-player/issues?q=is%3Aissue%20is%3Aopen%20created%3A2026-12-26T07%3A16%3A43Z..2026-12-26T07%3A17%3A11Z%20sort%3Acreated-asc)

曲間の連続性を確かめてから、2曲を重ねる処理へ進む。音量補正は曲単位の測定を検証してからアルバムへ広げる。AIによる音源分離は試験結果から本採用を判断する。

| 機能とIssue | 主な確認点 |
| --- | --- |
| [#247 ギャップレス再生でライブ盤の曲間を途切れずにつなぐ](https://github.com/log5r/simple-media-player/issues/247) | 1本のPCMを分割してつなぎ、無音の挿入、欠落、重複を波形で調べる。 |
| [#248 曲ごとの音量をLUFSに基づいて正規化する](https://github.com/log5r/simple-media-player/issues/248) | 独立した基準測定と照合し、過大な増幅や旧キャッシュの混入を防ぐ。 |
| [#249 アルバム全曲に共通の音量補正を適用して曲間の強弱を保つ](https://github.com/log5r/simple-media-player/issues/249) | 同名の別作品を区別し、作品内の強弱を保ったまま音割れを防ぐ。 |
| [#250 クロスフェードで前の曲の終わりと次の曲の始まりを重ねる](https://github.com/log5r/simple-media-player/issues/250) | 重ねる長さ、ピーク、曲送り、ギャップレスとの優先関係を確かめる。 |
| [#251 自然言語で入力した条件からライブラリを検索する](https://github.com/log5r/simple-media-player/issues/251) | 解釈した条件を表示し、モデルが使えない場合も手動検索を続けられる。 |
| [#252 BPMとキーの相性からプレイリストの曲順を自動で提案する](https://github.com/log5r/simple-media-player/issues/252) | リスト内の項目を保ち、試聴後に利用者が承認した順だけを保存する。 |
| [#253 AI音源分離を試験導入し、ボーカルと伴奏を別々に試聴する](https://github.com/log5r/simple-media-player/issues/253) | 短い区間で品質・処理時間・発熱・メモリを測り、本採用の可否を記録する。 |

## 関連する既存の検証

| 既存のIssue | 結果を使う機能 |
| --- | --- |
| [#125 iPhone実機と出力経路の切り替え](https://github.com/log5r/simple-media-player/issues/125) | [次曲の先読み](https://github.com/log5r/simple-media-player/issues/225)、[バックグラウンド再生](https://github.com/log5r/simple-media-player/issues/234) |
| [#126 冒頭のノイズと音量変化の聴き比べ](https://github.com/log5r/simple-media-player/issues/126) | [補正値の事前取得](https://github.com/log5r/simple-media-player/issues/227)、[LUFSによる補正](https://github.com/log5r/simple-media-player/issues/248) |
| [#182 6/8拍子の認識](https://github.com/log5r/simple-media-player/issues/182) | [拍・小節への位置合わせ](https://github.com/log5r/simple-media-player/issues/240)、[BPMとキーの検索](https://github.com/log5r/simple-media-player/issues/244) |

## 共通の完了確認

- macOS・iOS・iPadOSでの対応範囲と利用できない条件を明記する。UIを含む変更では日本語・英語の表示、VoiceOver、キーボードやタップによる操作を確認する。
- 非同期処理では選曲、停止、一時停止、クリア、削除、同じ曲の再選択を区別する。古い結果が遅れて届いても、再生や表示が前の状態へ戻らないことを確かめる。
- 保存を伴う変更では再起動と再読み込みを試し、原本、利用者の編集、解析結果、キャッシュを区別する。性能改善では比較条件・測定区間・結果・未検証の条件をWikiに残す。

[技術調査へ戻る](https://github.com/log5r/simple-media-player/wiki/Media-Player-Technology-2026)　｜　[Wikiホーム](https://github.com/log5r/simple-media-player/wiki)
