# メディアプレーヤーの技術調査と導入候補

調査日　2026年12月26日　｜　[調査時点の実装 3d91c56](https://github.com/log5r/simple-media-player/tree/3d91c561985e5af9c35a69ac4527bd6a3b0f3b2a)　｜　[開発ロードマップと全36件のIssue](https://github.com/log5r/simple-media-player/wiki/Development-Roadmap-2026)

## 何から取り入れるか

SimpleMediaPlayerはローカルの音楽と動画を再生し、歌詞や楽曲の構造を表示できる。既存の再生処理と解析結果を使い、次の順で改善する。

1. **日々の操作をそろえる。** 同じ曲を2回入れても再生順を編集できるキューを作る。リピート、シャッフル、曲送り、先読みが同じ「次の1曲」を参照できるようにする。歌詞の行からの移動、動画の続き再生も優先する。
2. **待ち時間の長い箇所を測って減らす。** 次曲の準備を前倒しする。大規模ライブラリは更新・検索・描画を分けて測り、追加分の反映と曲順の再利用を試す。
3. **OSと連携する。** ロック画面・イヤホン操作、バックグラウンド音声、動画の小窓再生とシークプレビューに標準APIを使う。
4. **練習と選曲に解析結果を生かす。** A–Bリピートを拍や小節に合わせる。原曲のBPMとキーでライブラリを検索し、似た曲を選べるようにする。
5. **音質や端末負荷に左右される機能は段階的に検証する。** ギャップレス、LUFS補正、クロスフェードは出力波形と試聴で評価する。自然言語検索には通常の検索手段を残し、音源分離は短い区間で採否を判断する。

対象は[プロジェクトの対応環境](https://github.com/log5r/simple-media-player/blob/3d91c561985e5af9c35a69ac4527bd6a3b0f3b2a/README.ja.md#必要な環境)であるmacOS・iOS・iPadOS 27以降、Swift 6、Xcode 27.1以降。以下では製品の公開機能、公開コードから読める処理、本アプリへの提案を区別する。各製品の対応OS、契約、配信地域によって利用できる機能は異なる。

## 11製品で見られる機能と使いどころ

利用規模の一例として、[Spotifyの2026年第3四半期発表](https://newsroom.spotify.com/2026-10-22/spotify-q3-2026-earnings/)は月間アクティブユーザー7億8,800万人、[Android版VLCのストア](https://play.google.com/store/apps/details?id=org.videolan.vlc)は累計5億ダウンロード以上を示す。指標と対象端末が異なるため、両者の大小は比較できない。調査対象には利用規模の大きいサービスに加え、ローカル再生、楽曲解析、映像処理の実装を参考にできる製品を含めた。

| 製品 | 公開されている機能・技術 | SimpleMediaPlayerでの使いどころ |
| --- | --- | --- |
| Spotify | [歌詞の翻訳・オフライン表示](https://newsroom.spotify.com/2026-02-04/lyric-translations-offline-previews/)、[最近聴いた曲を考慮するシャッフル](https://engineering.atspotify.com/2025/11/shuffle-making-random-feel-more-human)、[BPMとキーで曲順を整えるSmart Reorder](https://newsroom.spotify.com/2026-02-25/smart-reorder-playlist-mixing/) | 手元の時刻付き歌詞を各画面で操作可能にする。通常のシャッフル、履歴を使う選曲、曲間の相性を使う並べ替えを別の操作にする。 |
| Apple Music | [iOS 27のAutoMix](https://artists.apple.com/ja-jp/support/5616-iOS-27-whats-new)はループ、リバーブ、ディレイも使い、アルバムでは既定でオフ。[Macのスマートプレイリスト](https://support.apple.com/ja-jp/guide/music/-mus1712973f4/mac)は条件に合う曲を自動更新する。 | アルバムの曲順や強弱を保てる設計にする。条件の保存を自然言語検索より先に整える。 |
| YouTube Music | [Ask Music](https://support.google.com/youtubemusic/answer/17090260)では文章で好みや状況を指定できる。[SpotifyのPrompted Playlist](https://newsroom.spotify.com/2026-01-22/prompted-playlists-expansion/)にも文章を使う選曲がある。 | 「タイトルに夜を含むジャズ」のように手元のデータで判定できる条件へ変換し、実行前に確認・修正できるようにする。 |
| Plexamp | [次曲の事前キャッシュとギャップレス再生](https://www.plex.tv/plexamp/)。[Sonic Analysis](https://support.plex.tv/articles/sonic-analysis-music/)はサーバーで音の特徴を解析して類似度を求める。大規模な初回解析には長時間かかり得る。 | 先読みを次の1件に限定し、類似曲は計算済みのBPM・キーなどから始める。 |
| foobar2000 | [iOS版の変更履歴](https://www.foobar2000.org/changelog-ios)に、2026年10月のチャプター一覧・画像キャッシュ設定、11月のピッチ・テンポ・再生レート処理がある。 | 曲中の目印を一覧にする。再生速度を変更しても、検索用の原曲BPMを保つ。 |
| djay | [キューポイントと拍に合わせた位置指定](https://help.algoriddim.com/user-manual/djay-ios/dj-tools/cueing-looping/cues-points)、[端末別に処理品質を調整するNeural Mix](https://help.algoriddim.com/topic/using-djay/neuralmix-compatibility) | 練習区間と目印を先に実装し、音源分離は機種別に品質・発熱を測る。 |
| VLC | [iOS・iPadOS版](https://apps.apple.com/us/app/vlc-media-player/id650377962)は複数音声、字幕、ネットワーク共有、クラウド連携に対応する。 | 最初はローカル動画でAVFoundationが列挙できる字幕と音声を対象にする。 |
| IINA | [macOSのPiPやLive Text](https://www.iina.io/)に対応し、[シーク用画像をキャッシュ](https://github.com/iina/iina/blob/v1.5.2/iina/ThumbnailCache.swift#L33-L135)する。 | 小窓再生と、移動先が分かる軽量なプレビューを導入する。 |
| mpv | [次ファイルの先読み](https://github.com/mpv-player/mpv/blob/v0.42.0/player/loadfile.c#L1371-L1440)、[音声出力の維持](https://github.com/mpv-player/mpv/blob/v0.42.0/player/audio.c#L387-L399)、[Apple環境でのGPUへの画像受け渡し](https://github.com/mpv-player/mpv/blob/v0.42.0/video/out/hwdec/hwdec_vt_pl.m#L219-L268)が公開されている。 | 先読みしたファイルがまだ次曲かを検証する。曲間の出力継続は別に検証する。 |
| Infuse | [Mac版8.5.11の更新履歴](https://firecore.com/releases)にPlex・Jellyfin・Emby経由のプレビューがある。 | 利用者がドラッグ中に場面を探せる操作を、端末内で生成した画像で実現する。 |
| Jellyfin | [12.0](https://jellyfin.org/posts/jellyfin-release-12.0/)でプレイリストのページ分割や差分更新を活用。[10.10のTrickplay](https://jellyfin.org/posts/jellyfin-release-10.10.0/#trickplay)ではキーフレームを使って速度と精度を調整できる。 | 曲一覧では変更分だけを更新する。動画では移動中の概略表示と指を離した後の実際のシークを分ける。 |

## 過去の計測から見た改善余地

以下は既存Wikiの実験を要約した値。調査時点のビルドでの再測定や端末ごとの保証値は含まない。

### 曲の切り替え

[2026年10月11日の追試](https://github.com/log5r/simple-media-player/wiki/Track-Switch-Latency)ではApple M3、macOS 27.0.1、Release相当の条件で前曲を再生中に240秒の合成音へ切り替えた。PCMキャッシュを毎回消した条件の各5回の中央値をミリ秒単位に丸めた。開始は音声サービスの `load` 呼び出し、終了は `playerNode.play()` から戻った時点。UIでの選曲操作やスピーカーから音が出るまでの遅延は範囲外。

| 形式 | 読み込みから再生指示の完了まで | うち準備処理 |
| --- | ---: | ---: |
| Monkey’s Audio（APE） | 964 ms | 955 ms |
| WavPack（WV） | 427 ms | 424 ms |
| WMA | 250 ms | 245 ms |
| Musepack（MPC） | 176 ms | 166 ms |

この条件では準備が時間の大部分を占めた。再生中に次曲の準備を終えられる場合の短縮幅と、予測が外れたときの余分な処理量を併せて測る。

[11月29日の音量測定](https://github.com/log5r/simple-media-player/wiki/Track-Switch-Latency)では各条件を1回録音した。補正値が未計測のとき、WAVは約0.76秒後、デコード済みCAFを用意したWavPackは約0.75秒後に音量が変わり始めた。保存済みなら冒頭から補正がかかった。PCMと補正値は独立に準備・評価する。[実機の出力経路の確認](https://github.com/log5r/simple-media-player/issues/125)と[実楽曲での聴き比べ](https://github.com/log5r/simple-media-player/issues/126)も必要になる。

### ライブラリと動画解析

- [1万曲に500件の短いWAVを追加した比較](https://github.com/log5r/simple-media-player/wiki/Library-Import-List-Updates)では、macOSのReleaseビルドとメモリ上のストアを使い、修正前後を各1回測った。修正後の `df25f96` では全曲照合が500回から2回に減った一方、表示用データの取得は524回、一覧の同期処理は最長862 ms。AppKitイベントの待ち時間は95パーセンタイルで0.85秒、最大4.02秒だった。複数の処理を含むため、原因別の寄与と試行間のばらつきを再測定する。
- [スペクトラム解析の作業領域再利用](https://github.com/log5r/simple-media-player/wiki/Spectrum-FFT-Workspace)では、48 kHz・ステレオ・16帯域の計測で1更新当たりのヒープ確保が459,328バイトから192バイトに減った。高速モードではCPU時間の中央値が増えた。次は非表示時のタイマー起動回数、CPU時間と実機消費電力をそれぞれ確認する。

## 実装にどう取り入れるか

### 再生順を一か所で決める

[曲送りと曲戻し](https://github.com/log5r/simple-media-player/blob/3d91c561985e5af9c35a69ac4527bd6a3b0f3b2a/SimpleMediaPlayer/ViewModels/PlayerViewModel.swift#L331)は現在曲のIDがキューで最初に一致する位置を使う。たとえば「A、B、A、C」で2回目のAを再生していても、曲IDだけでは1回目と区別できない。キュー項目ごとのIDと現在位置を持ち、利用者の並べ替え、リピート、シャッフルを反映した次の項目を、表示・曲送り・先読みで共有する。保存済みプレイリストには操作を波及させない。[キューの管理 #218](https://github.com/log5r/simple-media-player/issues/218)

[リピート #219](https://github.com/log5r/simple-media-player/issues/219)では自動終了と手動の曲送りを区別する。1曲リピート中でも「次へ」で別の曲に移れるようにする。[通常シャッフル #220](https://github.com/log5r/simple-media-player/issues/220)では再生中の位置と元の曲順を保持し、解除時に迷わず戻れるようにする。

[歌詞の現在行](https://github.com/log5r/simple-media-player/blob/3d91c561985e5af9c35a69ac4527bd6a3b0f3b2a/SimpleMediaPlayer/Views/Top/LyricsPanelView.swift#L154)は、対象曲と時間情報が一致し、再生時刻を取得できる場合に決まる。[iPhoneのデッキ](https://github.com/log5r/simple-media-player/blob/3d91c561985e5af9c35a69ac4527bd6a3b0f3b2a/SimpleMediaPlayer/Views/Bottom/IPhoneDeckView.swift#L193)はプレーヤーを渡している。[詳細パネル](https://github.com/log5r/simple-media-player/blob/3d91c561985e5af9c35a69ac4527bd6a3b0f3b2a/SimpleMediaPlayer/Views/Top/DetailAreaView.swift#L117)と[シート](https://github.com/log5r/simple-media-player/blob/3d91c561985e5af9c35a69ac4527bd6a3b0f3b2a/SimpleMediaPlayer/Views/Top/IOSLibraryPresentations.swift#L30)でも同じ時刻を参照し、時刻付きの行を選んだときだけその位置へ移動する。手動スクロールやテキスト選択との競合を確認する。[歌詞同期 #221](https://github.com/log5r/simple-media-player/issues/221)・[行からの移動 #222](https://github.com/log5r/simple-media-player/issues/222)

### 先読み、ギャップレス、クロスフェードを分けて設計する

- **先読み**は準備の待ち時間を減らす。[mpv 0.42.0](https://github.com/mpv-player/mpv/blob/v0.42.0/player/loadfile.c#L1371-L1440)は先に開いた対象のURLや読み込み条件を照合する。本アプリの[曲末処理](https://github.com/log5r/simple-media-player/blob/3d91c561985e5af9c35a69ac4527bd6a3b0f3b2a/SimpleMediaPlayer/ViewModels/PlayerViewModel+AudioSession.swift#L4)より前に、次の音声1件だけを低優先度で準備する。残り15〜30秒を最初の比較条件とし、短い曲、低電力モード、容量不足では準備の範囲を抑える。キュー変更・停止・削除・再選択後には項目ID、読み込み世代、ファイルの変更有無、現在の再生希望を確認する。先読みが外れたら通常の再生経路へ戻す。[#225](https://github.com/log5r/simple-media-player/issues/225)
- **追加形式のデコード**は[取り込み検証とPCM生成](https://github.com/log5r/simple-media-player/wiki/Extended-Audio-Cache-Import-Optimization)を分けた現行設計を保つ。取り込み時は終端まで確認し、必要時に再生用のCAFを作る。[1ファイル4 GiB、キャッシュ全体8 GiBの設定](https://github.com/log5r/simple-media-player/blob/3d91c561985e5af9c35a69ac4527bd6a3b0f3b2a/SimpleMediaPlayer/Services/ExtendedAudioSource.swift#L37)と[同一対象の要求をまとめる仕組み](https://github.com/log5r/simple-media-player/blob/3d91c561985e5af9c35a69ac4527bd6a3b0f3b2a/SimpleMediaPlayer/Services/ExtendedAudioCache.swift#L60)を使う。終端の出力、失敗、キャンセルを確認し、未完成のファイルを再利用しない。補正値は自動調整がオンのときだけ先に取得する。[#226](https://github.com/log5r/simple-media-player/issues/226)・[#227](https://github.com/log5r/simple-media-player/issues/227)
- **ギャップレス**は音声サンプルが曲境界で途切れないことが条件。[既存の区間予約](https://github.com/log5r/simple-media-player/blob/3d91c561985e5af9c35a69ac4527bd6a3b0f3b2a/SimpleMediaPlayer/Services/AudioEngineService+Processing.swift#L123)は同一ファイル用。まずサンプルレートとチャンネル構成が同じPCMで次ファイルを連続予約し、分割前の波形と比較する。圧縮形式ではエンコーダー由来の先頭・末尾の余分なサンプルも調べる。[SFBAudioEngineのプレーヤー実装](https://github.com/sbooth/SFBAudioEngine/blob/7dea577e74723a182189687ab84d962c4607c3d5/Sources/CSFBAudioEngine/Player/AudioPlayer.mm#L1427-L1453)は参照例。本アプリで同ライブラリをデコードに使っていても、この制御は別途必要になる。[#247](https://github.com/log5r/simple-media-player/issues/247)
- **クロスフェード**は2曲を同時に出力し、それぞれの音量を変える。[既存の停止時フェード](https://github.com/log5r/simple-media-player/blob/3d91c561985e5af9c35a69ac4527bd6a3b0f3b2a/SimpleMediaPlayer/Services/AudioEngineService+Processing.swift#L56)に加えて、2系統の再生位置、合成後のピーク、途中のスキップ、画面上の現在曲を管理する。ライブ盤や曲間の余韻を残したい場合は無効にできるようにする。[#250](https://github.com/log5r/simple-media-player/issues/250)

### 大規模ライブラリで繰り返す処理を減らす

[Spotifyのクライアント設計](https://engineering.atspotify.com/2020/5/spotify-modernizes-client-side-architecture-to-accelerate-service-on-all-devices)は、よく使う並び順を事前に計算して再利用する例。SimpleMediaPlayerは[全曲の取得](https://github.com/log5r/simple-media-player/blob/3d91c561985e5af9c35a69ac4527bd6a3b0f3b2a/SimpleMediaPlayer/Views/Top/PlayerLibraryView.swift#L11)後、[表示用データの作成と並べ替え](https://github.com/log5r/simple-media-player/blob/3d91c561985e5af9c35a69ac4527bd6a3b0f3b2a/SimpleMediaPlayer/Models/LibraryListProjection.swift#L139)を分け、連続追加時の更新を約500 msごとに抑えている。並べ替えをバックグラウンドで行っても、メインアクターで表示用データを取得する費用は残る。

1. [計測 #228](https://github.com/log5r/simple-media-player/issues/228)でデータ取得、背景計算、反映、描画の区間を分ける。1万・5万・10万曲で初回表示、検索、並べ替え、プレイリストへの追加候補、取り込み中の操作を測る。
2. [差分反映 #229](https://github.com/log5r/simple-media-player/issues/229)では、追加だけと証明できる場合に限り、追加分を既存の一覧に統合する。削除と追加が混在する場合、保存失敗、条件変更、古い非同期結果では再照合する。[SwiftDataのResultsObserver](https://developer.apple.com/videos/play/wwdc2026/274/)も候補だが、変更の通知だけで行単位の差分が分かるとは限らない。
3. [並べ替えの再利用 #230](https://github.com/log5r/simple-media-player/issues/230)では、対象・並び順・データの版が同じ間は曲順を維持して絞り込む。編集直後の順番、同名曲、削除済み項目、検索の解除を毎回作り直した結果と比較する。

### システム操作と動画再生

- **Now Playing**　OS 27の[Now Playing](https://developer.apple.com/documentation/nowplaying)で、`MediaSessionRepresentable` を通して現在の状態を公開し、`MediaSession` でローカル再生を管理する。経過時間・時刻・速度を状態変化時に更新し、画面の毎フレーム更新をシステムに転送しない。[MediaCommand](https://developer.apple.com/documentation/nowplaying/playback-commands)をアプリ内と同じ再生制御へつなぐ。従来の `MPNowPlayingInfoCenter` と `MPRemoteCommandCenter` の二重登録を避ける。[#232](https://github.com/log5r/simple-media-player/issues/232)・[#233](https://github.com/log5r/simple-media-player/issues/233)
- **画面ロックと小窓再生**　iOS・iPadOSでは[既存の音声セッション](https://github.com/log5r/simple-media-player/blob/3d91c561985e5af9c35a69ac4527bd6a3b0f3b2a/SimpleMediaPlayer/Services/PlaybackAudioSession.swift#L65)が `.playback` を設定している。[バックグラウンドモードの設定](https://developer.apple.com/documentation/avfoundation/configuring-your-app-for-media-playback)と[割り込みからの復帰](https://developer.apple.com/documentation/avfaudio/handling-audio-interruptions)を検証する。動画は[AVPictureInPictureController](https://developer.apple.com/documentation/avkit/adopting-picture-in-picture-in-a-custom-player)の利用可否を確認し、元のウィンドウと再生位置に戻せるようにする。[#234](https://github.com/log5r/simple-media-player/issues/234)・[#235](https://github.com/log5r/simple-media-player/issues/235)
- **動画の続き再生**　[再生項目を切り替える処理](https://github.com/log5r/simple-media-player/blob/3d91c561985e5af9c35a69ac4527bd6a3b0f3b2a/SimpleMediaPlayer/ViewModels/PlayerViewModel.swift#L195)に合わせて、動画ごとの視聴位置を保存する。次回は続きと先頭を選べるようにし、視聴完了や削除で位置を消す。手動の移動や別の選択が先に行われたときは、遅れて読み出した位置を適用しない。[#223](https://github.com/log5r/simple-media-player/issues/223)
- **再生開始とトラック選択**　[動画の読み込み](https://github.com/log5r/simple-media-player/blob/3d91c561985e5af9c35a69ac4527bd6a3b0f3b2a/SimpleMediaPlayer/Services/VideoPlayerService.swift#L46)は表示用の詳細情報も待つ。再生に必須の準備を先に済ませ、情報は同じ動画が選択中の場合だけ後から反映する。[字幕・音声グループ](https://developer.apple.com/documentation/avfoundation/avmediaselectiongroup)の切り替え時は、[先頭の音声トラックを参照する処理](https://github.com/log5r/simple-media-player/blob/3d91c561985e5af9c35a69ac4527bd6a3b0f3b2a/SimpleMediaPlayer/Services/VideoPlayerService.swift#L208)も追従させ、EQとスペクトラムが選択音声に一致するか確かめる。[#224](https://github.com/log5r/simple-media-player/issues/224)・[#236](https://github.com/log5r/simple-media-player/issues/236)
- **プレビューと代表画像**　[IINAのバックグラウンド処理](https://github.com/iina/iina/blob/v1.5.2/iina/PlayerCore.swift#L2922-L2964)と[画像・時刻・ファイル属性を使うキャッシュ](https://github.com/iina/iina/blob/v1.5.2/iina/ThumbnailCache.swift#L33-L135)を参考にする。[シークバー](https://github.com/log5r/simple-media-player/blob/3d91c561985e5af9c35a69ac4527bd6a3b0f3b2a/SimpleMediaPlayer/Views/Top/SeekBarView.swift#L113)のドラッグ中は[AVAssetImageGenerator](https://developer.apple.com/documentation/avfoundation/creating-images-from-a-video-asset)で縮小画像を非同期生成し、時刻の許容幅を設ける。新しい要求を優先し、実際のシークは操作確定時に行う。一覧では[KeyFrameAnalysisRequest](https://developer.apple.com/documentation/mediaintelligence/keyframeanalysisrequest)で内容を代表する場面の時刻を選ぶ。圧縮映像のデコード起点であるキーフレームとは目的が違う。原本、編集済み画像、明示的な削除を尊重する。[#237](https://github.com/log5r/simple-media-player/issues/237)・[#238](https://github.com/log5r/simple-media-player/issues/238)
- **電力と描画**　[動画の音声サンプルを読むタイマー](https://github.com/log5r/simple-media-player/blob/3d91c561985e5af9c35a69ac4527bd6a3b0f3b2a/SimpleMediaPlayer/Services/SpectrumAnalyzer.swift#L271)は8 ms間隔で動く。非表示時に解析結果を捨てるだけでタイマーが動き続ける条件を調べ、停止・復帰時の古いサンプルを除く。[mpvの描画処理](https://github.com/mpv-player/mpv/blob/v0.42.0/video/out/hwdec/hwdec_vt_pl.m#L219-L268)はVideoToolboxからの画像をMetalテクスチャとして扱い、CPU側のコピーを抑える例。現行のAVPlayerを維持し、[描画負荷の計測](https://developer.apple.com/documentation/xcode/improving-your-app-s-rendering-efficiency)で課題を特定してから独自描画の要否を決める。[#231](https://github.com/log5r/simple-media-player/issues/231)

### 楽曲解析を練習、検索、選曲に使う

[現在の楽曲解析](https://github.com/log5r/simple-media-player/blob/3d91c561985e5af9c35a69ac4527bd6a3b0f3b2a/SimpleMediaPlayer/Services/MusicAnalysisService.swift#L378)はMusic Understandingの `.structure`、`.pace`、`.rhythm`、`.key` を取得し、リズムとキーを追加解析している。[Appleの技術解説](https://developer.apple.com/videos/play/wwdc2026/253/)を踏まえ、解析項目を必要なときだけ追加する。

| 操作 | 使うデータと判定方法 | 失敗時や未解析時の扱い |
| --- | --- | --- |
| [区間リピート](https://github.com/log5r/simple-media-player/issues/239)・[拍への位置合わせ](https://github.com/log5r/simple-media-player/issues/240)・[キューポイント](https://github.com/log5r/simple-media-player/issues/241) | 原曲上の時刻を保存する。拍・小節・セクションの検出時刻を用い、A点とB点の間を音声フレーム単位で予約する。 | [6/8拍子の判定に関する報告](https://github.com/log5r/simple-media-player/issues/182)がある。手動指定を残し、遅れて届いた解析結果で調整済みの区間を動かさない。 |
| [楽器の活動表示](https://github.com/log5r/simple-media-player/issues/242) | `.instrumentActivity` からボーカル、ドラム、ベースなどが鳴る時間帯や強さを取り出し、LEDに反映する。 | 信頼できる値がない区間と無音を区別する。音声そのものの分離には別の処理が要る。 |
| [スマートプレイリスト](https://github.com/log5r/simple-media-player/issues/243)・[BPMとキーの検索](https://github.com/log5r/simple-media-player/issues/244) | [表示BPM](https://github.com/log5r/simple-media-player/blob/3d91c561985e5af9c35a69ac4527bd6a3b0f3b2a/SimpleMediaPlayer/Models/MusicAnalysis.swift#L334)には速度変更が反映される。検索には原速BPMと原曲キーを使い、条件式を保存して再適用する。 | 未解析の曲を0 BPMと扱わない。キャッシュの消去、再解析、原本の差し替えで値が食い違わないようにする。 |
| [スマートシャッフル](https://github.com/log5r/simple-media-player/issues/245) | [Spotifyの方式](https://engineering.atspotify.com/2025/11/shuffle-making-random-feel-more-human)を参考に、同じキューの候補順を複数作り、履歴に近い曲が先頭に偏らない順を選ぶ。 | 履歴がなければ通常のシャッフルを使う。曲の重複数を保ち、先読みと同じ確定順を使う。 |
| [類似曲](https://github.com/log5r/simple-media-player/issues/246) | 現在曲とライブラリ全体を比較し、原速BPM、キー、楽器など取得済みの特徴量から候補と理由を示す。 | 欠損項目を考慮し、選ばれた候補だけをキューに追加する。 |
| [BPMとキーで曲順を提案](https://github.com/log5r/simple-media-player/issues/252) | 選択したプレイリスト内だけで、隣り合う曲のテンポ差とキーの相性を評価する。 | 未解析の曲や重複も維持する。提案を取り消した場合は元の順番を保ち、承認された場合だけ反映する。 |

[解析キャッシュ](https://github.com/log5r/simple-media-player/blob/3d91c561985e5af9c35a69ac4527bd6a3b0f3b2a/SimpleMediaPlayer/Services/MusicAnalysisCache.swift#L19)はURL、サイズ、更新日時、版に依存するJSON。検索のたびに全曲分を開くとI/Oが増える。検索に使う短い要約だけをSwiftDataに保存し、原本の識別情報・更新情報・解析の版を照合する設計を試す。詳細な時系列は必要な曲だけ読み込む。再生成可能な解析データと、利用者が付けたキューポイントや検索条件は分けて保存する。

### 音量とAI機能の導入条件

- **曲単位・アルバム単位の補正**　[現行処理](https://github.com/log5r/simple-media-player/blob/3d91c561985e5af9c35a69ac4527bd6a3b0f3b2a/SimpleMediaPlayer/Services/AudioLoudnessNormalizer.swift#L62)は0.4秒ごとの平均二乗値とピークを使い、目標は−18 dB。[Spotifyの通常設定](https://support.spotify.com/de-en/artists/article/loudness-normalization/)は−14 LUFSで、アルバム再生時は共通の補正を使う。両方式の数値は直接比較できない。[LoudnessResult](https://developer.apple.com/documentation/musicunderstanding/loudnessresult)を使って曲全体のLUFSを取得し、BS.1770準拠の独立した測定と比較する。ピーク値の単位と測定方法を確認し、トゥルーピークとみなせるかを検証する。キャッシュに方式と版を記録し、アルバムは通し測定した基準値との一致と曲間の強弱の保持を確かめる。[#248](https://github.com/log5r/simple-media-player/issues/248)・[#249](https://github.com/log5r/simple-media-player/issues/249)
- **自然言語検索**　[Foundation Models](https://developer.apple.com/documentation/foundationmodels)の端末内モデルと `@Generable` で「タイトルに夜を含むジャズ」などを[既存の検索条件](https://github.com/log5r/simple-media-player/blob/3d91c561985e5af9c35a69ac4527bd6a3b0f3b2a/SimpleMediaPlayer/Models/LibrarySearchFilter.swift#L17)に変換する。解釈した条件を表示し、実際の候補は手元のライブラリに限る。モデルを利用できない機種や準備中・失敗時にも詳細検索を残す。[#251](https://github.com/log5r/simple-media-player/issues/251)
- **音源分離**　[端末ごとの処理品質を切り替えるdjay](https://help.algoriddim.com/topic/using-djay/neuralmix-compatibility)を参考にする。モデルと重みの利用・配布条件を確認し、利用許諾のある短い音源で試す。ボーカルの残り、伴奏の欠落、ずれ、処理時間、発熱、ピークメモリから、本採用・端末を絞った継続試験・見送りを判断する。[#253](https://github.com/log5r/simple-media-player/issues/253)

## 評価方法と優先度の見直し

次の値は**初回の比較に使う仮目標**。上記の実測と測定区間が異なるため、同じ機種・条件で変更前の値を取り直してから採用基準を決める。

| 操作 | 計測区間と条件 | 仮目標 |
| --- | --- | ---: |
| 準備済みの次曲へ移る | UI操作から最初の音声出力まで。出力経路ごとに集計し、自然な曲末の無音区間は別に評価 | 150 ms以内 |
| 1万曲からの検索、取り込み中の操作 | 入力から該当する表示更新まで。検索とスクロールを別に集計 | それぞれ95パーセンタイルで100 ms以内 |
| シークプレビュー | キャッシュにある時刻を指定してから画像が表示されるまで。初回生成は別集計 | 50 ms以内 |

Releaseビルドで同じ条件を複数回試し、端末・OS・コミット・データ件数・キャッシュの状態・試行数を記録する。Instrumentsと `OSSignposter` でファイルI/O、ロック待ち、CPU、メモリ、描画、タイマー起動を区別する。中央値、95パーセンタイル、最大値とともに、結果の正しさや音の欠落も記録する。Macに加えてiPhoneとiPadの実機で画面ロック、Bluetooth、AirPlay、発熱を確認する。

今回の優先範囲は手元のメディアを快適に使う機能。NAS・クラウド統合、再生エンジンの全面交換、全ライブラリの常時AI解析は、必要性と費用を判断できる材料が増えた時点で再検討する。

[開発ロードマップで着手順と完了条件を確認する](https://github.com/log5r/simple-media-player/wiki/Development-Roadmap-2026)　｜　[Wikiホーム](https://github.com/log5r/simple-media-player/wiki)
