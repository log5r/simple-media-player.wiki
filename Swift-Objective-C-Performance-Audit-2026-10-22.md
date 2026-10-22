# Swift と Objective-C の性能調査（2026-10-22）

このページは初回の静的調査を記録する。同日の[Objective-C++ / C++ の追加調査](Swift-Objective-Cpp-Performance-Audit-2026-10-22)では、候補の再評価と動画EQの数値ループの比較実験を行った。

Git 管理下の Swift **360 ファイル**を調査した。現在のコードから、**Objective-C へ全面移植すれば性能を維持・向上できる可能性が高い、と判断できるファイルはない**。限定的に比較するなら、動画の音声コールバックと EQ を、C/C++ の小さな処理部として分離する案が候補になる。これは同じ処理を Objective-C のオブジェクトへ書き換える案とは区別する。

対象コミットは `269937a56e0045681806f3da5ce6fd5f857012ec`。アプリ本体202、単体テスト121、UIテスト35、開発スクリプト2。ビルド生成物、依存パッケージのチェックアウト、Git 管理外の `tmp/` は対象外とし、通常の `rg --files -g '*.swift'` と Git の一覧に差がないことを確認した。

アプリ本体とスクリプトは実装を確認し、通常テストは宣言・アサーション・処理内容の横断確認、音声・並行処理・描画・応答性に関するテストは本文を詳しく確認した。候補については呼び出し元、処理を実行するキュー、データの寿命、既存対策も照合した。今回の調査は静的評価であり、性能比較、Instruments 記録、実機計測は実行していない。アプリのソース変更、ビルド、lint、テストの再実行も行っていない。

| 判定 | ファイル数 | 意味 |
| --- | ---: | --- |
| 限定した C/C++ コアの比較候補 | 2 | 動画の音声処理。速度優位は未確認 |
| Swift のまま先に計測・改善 | 39 | コピー、確保、I/O、ロック範囲、検索・描画の再計算が対象 |
| Swift を維持 | 161 | 移植の根拠なし。設定・テスト用支援コードも含む |
| テスト | 156 | 製品の通常実行経路に含まれない |
| 開発スクリプト | 2 | 開発用の計測・fixture生成 |

## 限定的に C/C++ 化を比較する部分

| 優先度 | ファイル・範囲 | コード上の根拠 | 判断 |
| --- | --- | --- | --- |
| 1 | [VideoEqualizerProcessor.swift](https://github.com/log5r/simple-media-player/blob/269937a56e0045681806f3da5ce6fd5f857012ec/SimpleMediaPlayer/Services/VideoEqualizerProcessor.swift#L156) | `MTAudioProcessingTap` の処理中に、チャンネル×フレーム×10バンドの biquad 計算を実行する。 | `process` と `processChannel` を小さな DSP コアにまとめる比較価値がある。ただし内側ループは既に raw pointer を使用し、C の方が速いと予測できる根拠はまだない。 |
| 1、上記と一体 | [VideoPlayerService.swift](https://github.com/log5r/simple-media-player/blob/269937a56e0045681806f3da5ce6fd5f857012ec/SimpleMediaPlayer/Services/VideoPlayerService.swift#L280) | `VideoAudioTapProcessor.process` が Swift オブジェクトを取り出し、EQ と ring にアクセスする。 | コールバックの状態・所有権を C struct / C++ object に閉じ込め、生成コードと寿命を点検しやすくする案。AVPlayer 制御や UI 通知を含むサービス全体は Swift 維持。 |
| 付随範囲 | [VideoAudioSampleRing.swift](https://github.com/log5r/simple-media-player/blob/269937a56e0045681806f3da5ce6fd5f857012ec/SimpleMediaPlayer/Services/VideoAudioSampleRing.swift#L113) | `enqueue` は事前確保領域へ PCM をコピーし、atomic index で公開する。 | 単独移植の優先度は低い。コールバック全体の Swift runtime 依存を除く場合は、この呼び出し先も含めて確認する。 |

動画 EQ は、設定の atomic 公開、hazard pointer による寿命管理、設定変更側での古い設定の解放を既に実装している。PCM は pointer で扱い、ring は満杯なら可視化用の入力を破棄して待たない。現状は「コールバック経路から明示的な確保・ロック待ちを除外する設計」であり、コンパイラ生成コードまで含めて allocation・ARC・待機がゼロであると実証したものではない。

内側の数値ループだけを C に移しても、外側の Swift オブジェクト参照や配列借用が残る。逆に入口だけを C にして Swift の EQ・ring を呼べば、コールバック全体から Swift runtime 依存を除いたことにはならない。比較する場合は `VideoAudioTapState.epoch` と `SpectrumAnalyzer.realtimeVideoGeneration` の読み取りも含めて境界を先に定義し、1サンプルごとの言語間呼び出しや `NSArray<NSNumber *>` のような数値のオブジェクト化を避ける。

現在の [PitchShiftAudioUnit.mm](https://github.com/log5r/simple-media-player/blob/269937a56e0045681806f3da5ce6fd5f857012ec/SimpleMediaPlayer/Services/PitchShiftAudioUnit.mm#L241) は、Objective-C の AU ラッパーから raw `PitchRenderState*` を C++ の render 処理へ渡している。事前確保バッファと lock-free atomic を使う既存の参考例である。C/C++ を使う判断の根拠は処理時間と所有権を明示しやすいことであり、Objective-C のメソッド呼び出しが Swift より速いことではない。

Apple の現行 SDK の `MTAudioProcessingTap.h` は、process がリアルタイム処理であり、メモリ確保・ブロッキング呼び出しを避けるよう求めている。[公式 process API](https://developer.apple.com/documentation/mediatoolbox/mtaudioprocessingtapcallbacks/process)を参照。Objective-C にも runtime 処理があり、言語を変えるだけではこれらの制約を満たせない。Apple の[Audio Unit Extensions の資料（2015年、p.135）](https://devstreaming-cdn.apple.com/videos/wwdc/2015/508691kyzp/508/508_audio_unit_extensions.pdf)も C struct / C++ object の状態を使う設計を示す。ただし、この古い資料だけを根拠に現在の Swift 全般をリアルタイム用途不可と判断しない。

## Swift のまま優先して調べる部分

| 対象 | 確認できた処理 | 先に比較する改善 |
| --- | --- | --- |
| [AudioEngineService.swift](https://github.com/log5r/simple-media-player/blob/269937a56e0045681806f3da5ce6fd5f857012ec/SimpleMediaPlayer/Services/AudioEngineService.swift#L818) と [SpectrumAnalyzer.swift](https://github.com/log5r/simple-media-player/blob/269937a56e0045681806f3da5ce6fd5f857012ec/SimpleMediaPlayer/Services/SpectrumAnalyzer.swift#L301) | 通常音声 tap → 表示時計の `NSLock` → 解析受付の `NSLock` → 左右 PCM 配列の生成 → `queue.async`。解析中・非表示・停止時の受付抑制は既存。 | 実際の tap スレッド、待機時間、PCM コピー数を測定し、事前確保バッファと時計共有の設計を検討する。 |
| [SpectrumFFT.swift](https://github.com/log5r/simple-media-player/blob/269937a56e0045681806f3da5ce6fd5f857012ec/SimpleMediaPlayer/Services/SpectrumFFT.swift#L27) | FFT 自体は Accelerate の `vDSP_fft_zrip` 等。setup・window はキャッシュ済みだが、windowed / real / imaginary / magnitude の作業配列を都度確保。 | 同じ解析キュー内で作業バッファを再利用する。FFT の言語を変える効果とは区別する。 |
| [SpectrumAnalyzer.swift](https://github.com/log5r/simple-media-player/blob/269937a56e0045681806f3da5ce6fd5f857012ec/SimpleMediaPlayer/Services/SpectrumAnalyzer.swift#L88) と [VideoSpectrumAccumulator.swift](https://github.com/log5r/simple-media-player/blob/269937a56e0045681806f3da5ce6fd5f857012ec/SimpleMediaPlayer/Services/VideoSpectrumAccumulator.swift#L27) | 履歴配列の共有後の変更、append、先頭削除、chunk の配列化がある。 | コピー量・CoW・先頭シフトを測定し、再利用領域と読み書き位置で管理する。古い世代が履歴を汚さない現在の検証を保持する。 |
| [EqualizerSettings.swift](https://github.com/log5r/simple-media-player/blob/269937a56e0045681806f3da5ce6fd5f857012ec/SimpleMediaPlayer/Models/EqualizerSettings.swift#L144) と [EqualizerPanelView.swift](https://github.com/log5r/simple-media-player/blob/269937a56e0045681806f3da5ce6fd5f857012ec/SimpleMediaPlayer/Views/Top/EqualizerPanelView.swift#L336) | EQ 曲線120点それぞれでゲイン配列と係数計算を繰り返す。 | 設定・sample rate が同じ間の係数再利用、曲線のキャッシュ。 |
| [LibraryListProjection.swift](https://github.com/log5r/simple-media-player/blob/269937a56e0045681806f3da5ce6fd5f857012ec/SimpleMediaPlayer/Models/LibraryListProjection.swift#L138) / [PlaylistAddCandidateProjection.swift](https://github.com/log5r/simple-media-player/blob/269937a56e0045681806f3da5ce6fd5f857012ec/SimpleMediaPlayer/Models/PlaylistAddCandidateProjection.swift#L110) / [MainView.swift](https://github.com/log5r/simple-media-player/blob/269937a56e0045681806f3da5ce6fd5f857012ec/SimpleMediaPlayer/Views/Top/MainView.swift#L135) | 初回 snapshot 捕捉と結果適用は MainActor。検索・ソートは背景処理済み。比較器内で trim、数値解析、ロケール比較等を繰り返す。 | 初回捕捉量、再捕捉回数、ソートキーの事前生成、検索キーの再利用を計測。日本語・英語・結合文字・数値順序と locale 変更を保持する。 |
| [MediaListView.swift](https://github.com/log5r/simple-media-player/blob/269937a56e0045681806f3da5ce6fd5f857012ec/SimpleMediaPlayer/Views/Top/MediaListView.swift#L164) / [IPhoneTrackListView.swift](https://github.com/log5r/simple-media-player/blob/269937a56e0045681806f3da5ce6fd5f857012ec/SimpleMediaPlayer/Views/Top/IPhoneTrackListView.swift#L193) / [LyricsPanelView.swift](https://github.com/log5r/simple-media-player/blob/269937a56e0045681806f3da5ce6fd5f857012ec/SimpleMediaPlayer/Views/Top/LyricsPanelView.swift#L105) | body からの全件 map/grouping、歌詞行の線形探索・全行 VStack。 | 集計キャッシュ、更新範囲の縮小、索引・遅延表示を比較する。 |
| [MediaListTableSupport.swift](https://github.com/log5r/simple-media-player/blob/269937a56e0045681806f3da5ce6fd5f857012ec/SimpleMediaPlayer/Views/Top/MediaListTableSupport.swift#L75) | macOS Table の各セルに背景用 NSView を置き、layout・状態更新で同じ行の subviews を再帰走査。 | まず行単位の管理と重複走査削減。NSArray との bridging や ARC が支配する実測結果を得た場合だけ、狭い Objective-C helper を比較する。 |
| LibraryService / ExtendedAudioCache / メタデータ writer | 同期ファイル操作、ロック内ディレクトリ走査、Data の組立・複製、CRC 処理。 | 実行アクター、ロック保持範囲、I/O量・コピー量を改善する。Objective-C化でも同じ I/O と待機は残る。 |

**通常音声 tap と動画の process callback は同一視しない。** [AudioEngineService.swift](https://github.com/log5r/simple-media-player/blob/269937a56e0045681806f3da5ce6fd5f857012ec/SimpleMediaPlayer/Services/AudioEngineService.swift#L818) の `AVAudioNodeTapBlock` について、[Apple の資料](https://developer.apple.com/documentation/avfaudio/avaudionodetapblock)が示すのはメイン以外のスレッドで呼ばれる可能性であり、今回確認した資料から `MTAudioProcessingTapProcessCallback` と同じ render thread・同じ締切を持つとは判断できない。コード上の `bufferSize: 512` も実際に渡されるフレーム数の保証として使わない。ロックや確保の存在だけで可聴音切れの原因と断定せず、callback の実測と出力への影響を対応付ける。

LED は静的 path・ラベル・フォントをキャッシュし、VU は針と文字盤を分離し、マーキーは停止・待機・Reduce Motion 時の更新を抑制している。これらを Objective-C の AppKit/UIKit 画面へ全面的に作り直すことは、言語の変更に加えて描画構造の変更となる。Swift から同じ AppKit/UIKit/Core Graphics API を使う案と比較する必要がある。

## 移植による利益を見込めない主な理由

音声デコードの中核は `ExtendedAudioSource` から SFBAudioEngine / FFmpeg、FFT とラウドネスの主要演算は Accelerate、音楽解析は MusicUnderstanding、画像処理は ImageIO、再生は AVFoundation を利用している。Swift の呼び出し側だけを Objective-C に変えても、これらの中核処理は置き換わらない。

`@Model`、`@Observable`、SwiftUI、async/await を中心とするモデル・画面・状態管理は、Objective-C への移行でブリッジや同期の管理が増える可能性がある。I/O 待ち、ソートの計算量、モデル走査、描画回数は言語変更では解消しない。数値配列を Objective-C のオブジェクトコレクションへ変換すると、むしろ要素のオブジェクト化や参照管理を増やす場合がある。

[Apple の Swift 性能解説](https://developer.apple.com/videos/play/wwdc2024/10217/)は、関数呼び出し、データ表現、確保、コピー・破棄の費用を実測し、最適化後の処理を確認する方法を説明している。Swift にも低レベルの改善手段があり、[InlineArray・Span の解説](https://developer.apple.com/videos/play/wwdc2025/312/)では参照カウントや余分な確保の削減を扱う。このプロジェクトでも「Swift だから最適化できない」という前提は置かない。

## 比較測定と採用条件

移植案を実装する場合は、現行 Swift、Swift のまま改善した版、同じアルゴリズムの C/C++ 版を比較する。macOS と iPhone/iPad 実機の Release・デバッガ非接続を基本とし、同じ音声、sample rate、チャンネル数、実際のバッファ幅で条件をそろえる。最適化・coverage・sanitizer・計測器の有無を記録し、Debug の結果を配布版の優劣へ読み替えない。

| 対象 | 測るもの | 同時に保持すべき仕様 |
| --- | --- | --- |
| 動画 callback / EQ / ring | callback の中央値・p95/p99・観測最大値、実際の締切超過、確保・ARC・待機の有無、CPU・電力。定常状態と初回・設定切替を分ける。 | mono/stereo、interleaved/noninterleaved、複数sample rate、EQ再有効化、設定更新競合、ring満杯、seek/pause/resume/stop/切替/unprepare後の古い入力拒否。設定の寿命と回収側を保持。 |
| 通常音声 tap | 実行thread、lock待機分布、確保数、受渡し遅延、可視化と時計の連続性。 | 実バッファ幅、速度変更、処理遅延補正、停止中の残響、非表示時抑制、世代切替。 |
| SpectrumFFT / 履歴 | 10/30/60 HzでCPU時間、確保バイト、ピークメモリ、キュー滞留、UIへ発行される時刻。 | FFT windowと低域分解能、チャンネル、ピーク・RMS減衰、無効な結果による履歴汚染防止。 |
| 検索・一覧・描画 | 1万曲規模の初回/更新/入力/スクロール別のMainActor時間、worker時間、描画frame time、GPU・メモリ。 | 日英検索・ソート規則、選択保持、削除中のモデル寿命、画像品質、アクセシビリティ、OS別レイアウト。 |

最悪値の保証と、有限回の試行で得た観測最大値は区別する。速度差が測定揺れを超えて再現し、仕様の回帰がなく、対象端末で改善が得られた範囲だけ採用する。現在のコードは既に pointer・atomic を用いるため、C/C++ 版との有意差が出なければ Swift を維持する。

既存の `VideoEqualizerRealtimeTests` は1万回の設定変更競合で保持 snapshot 数と出力整合を、`VideoAudioSampleRingTests` はコピー所有権・満杯・世代・producer/consumer を確認する。`VisualizerRenderingCacheTests` と `PlaybackClockObservationTests` は生成回数・更新範囲を検証する。いずれも言語間の処理時間比較ではない。`AudioEngineProcessingLatencyTests` の latency は時計へ反映する音声処理遅延であり、callback を計算する所要時間とは異なる。

開発用 `ExtendedAudioCacheBenchmark.swift` は wall time・CPU・書込量を測れるが、旧 PCM キャッシュ生成方式との比較用であり、Objective-C 版との比較ではない。過去の[動画リアルタイム音声の検証記録](Video-Realtime-Audio-Tap)も、実機の音切れ、Audio System Trace、malloc/lock trace は未検証としている。[大規模検索の検証](Large-Library-Input-Performance)は Swift の snapshot/背景処理による改善を示すが、その数値を今回のコミットや実機の計測値として転用しない。

## 環境と API の確認

選択されていた Xcode toolchain は Apple Swift 6.4、アプリの言語モードは Swift 6。プロジェクトは Debug に `-Onone`、Release に whole-module compilation を設定している。macOS deployment target は26.5、iOS/iPadOSテスト設定は27.0。ここではビルド設定の解決・実機ビルドはしていない。

音声処理候補は macOS と iOS/iPadOS で共有され、Table の AppKit helper は macOS 限定。現在の `MTAudioProcessingTapCreate` は SDK ヘッダー上 macOS10.9 / iOS6.0 以降で利用可能で、新しい API を必須にする提案ではない。27.0以降の別 API へ変更する場合は macOS26.5 を個別に考慮する。MusicUnderstanding の既存27.0 availability guardは維持する。

選択 SDK の Swift interface では `InlineArray` の基本型は Apple OS26以降、`Span` の基本型はそれ以前にも対応する宣言を確認できた。ただし利用する個々の member と toolchain の条件は別に確認する。これらの導入や C/C++ への移植による効果は、今回測定していない。
