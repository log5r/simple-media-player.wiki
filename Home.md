# Simple Media Player Wiki

- [メディアプレーヤーの技術調査と導入候補（2026年12月）](https://github.com/log5r/simple-media-player/wiki/Media-Player-Technology-2026)
- [開発ロードマップと機能別Issue（全5段階・36件）](https://github.com/log5r/simple-media-player/wiki/Development-Roadmap-2026)
- [Signalsmith Stretch によるピッチ処理と検証](Pitch-Shifting-with-Signalsmith-Stretch)
- [Signalsmith Stretch と Apple TimePitch の比較分析](Signalsmith-Pitch-Shifting-Algorithm-Analysis)
- [キーを下げたときの音の荒れの調査](https://github.com/log5r/simple-media-player/wiki/Pitch-Shift-Audio-Quality-Investigation)
- [TestFlight 配布前の準備と確認方法](https://github.com/log5r/simple-media-player/wiki/TestFlight-Distribution-Preparation)
- [iPhone 実機への Release ビルドのインストール](iPhone-Release-Installation)
- [Ogg Vorbis の読み込み検証（iOS 27）](https://github.com/log5r/simple-media-player/wiki/Ogg-Vorbis-Readability-on-iOS-27)
- [CI の単体テスト失敗（exit code 65）](https://github.com/log5r/simple-media-player/wiki/Xcode-Project-CI)
- [GitHub Actions へのテスト集約](https://github.com/log5r/simple-media-player/wiki/GitHub-Actions-Test-Offloading)
- [追加音声形式のデコーダーとキャッシュ](https://github.com/log5r/simple-media-player/wiki/Extended-Audio-Decoder-and-Cache)
- [拡張音声の取り込み検証とPCMキャッシュ生成](https://github.com/log5r/simple-media-player/wiki/Extended-Audio-Cache-Import-Optimization)
- [3000曲規模のライブラリ性能レビュー](https://github.com/log5r/simple-media-player/wiki/Large-Library-Performance-Review)
- [大量取り込み中のライブラリ一覧の更新](Library-Import-List-Updates)
- [取り込み中に元ファイルが変わったときの重複判定と曲情報](Import-File-Consistency)
- [遅いファイルを取り込むときの画面操作とキャンセル](Slow-File-Import-Responsiveness)
- [性能重点のソースコードレビュー（2026-10-07）](https://github.com/log5r/simple-media-player/wiki/Performance-Code-Review-2026-10-07)
- [再生時計の監視範囲と回帰検証](https://github.com/log5r/simple-media-player/wiki/Playback-Clock-Observation)
- [動画の切り替えと遅れて届く終端通知](Video-Playback-Requests)
- [音声と動画の再生失敗後の再試行](Playback-Retry)
- [ライブラリのアートワーク分離とメモリ使用量](https://github.com/log5r/simple-media-player/wiki/Lazy-Library-Artwork)
- [iPhone の LED Dock レイアウトと検証](https://github.com/log5r/simple-media-player/wiki/iPhone-LED-Dock-Layout)
- [iPhone Duo 対応の仕様調査と実装計画](https://github.com/log5r/simple-media-player/wiki/iPhone-Duo-Implementation-Plan)

- [TestFlight 配布前の SDK 選択と限定ビルドの検証](TestFlight-Workshop-Native-Build)

- [Music のメタデータ補完と編集値の優先順位](https://github.com/log5r/simple-media-player/wiki/Music-Metadata-Import-Snapshots)

- [アルバム集計キャッシュと回帰検証](https://github.com/log5r/simple-media-player/wiki/Album-Aggregation-Cache)

- [音声タップのPCMバッファ再利用と実測](Audio-Tap-PCM-Buffer)
- [スペクトラム解析のメモリ確保と CPU 時間](Spectrum-FFT-Workspace)
- [Video real-time audio tap: buffering, snapshot lifetime, and regression validation](https://github.com/log5r/simple-media-player/wiki/Video-Realtime-Audio-Tap)
- [Video spectrum: source continuity, low-frequency resolution, and regression validation](https://github.com/log5r/simple-media-player/wiki/Video-Spectrum-Frequency-Resolution)

- [MP4 metadata layout safety and regression verification](https://github.com/log5r/simple-media-player/wiki/MP4-Metadata-Layout-Safety)

- [削除した歌詞と文字項目の保持](https://github.com/log5r/simple-media-player/wiki/Deleted-Metadata-Preservation)
- [AAC版と調整済みコピーの歌詞](Lyrics-in-Converted-Copies)

- [iPhone／iPad での Music ライブラリの一時再生と取り込み](https://github.com/log5r/simple-media-player/wiki/Music-Library-Playback-and-Import)

- [可視化・マーキーの抑制と scenePhase の挙動](https://github.com/log5r/simple-media-player/wiki/Visualization-Idle-Suppression)

- [タグ保存のその場での上書き](https://github.com/log5r/simple-media-player/wiki/In-Place-Metadata-Write)

- [一括編集の所要時間と読み込み回数](https://github.com/log5r/simple-media-player/wiki/Bulk-Metadata-Edit-Performance)

- [曲の切り替えの遅延と協調プールの占有](https://github.com/log5r/simple-media-player/wiki/Track-Switch-Latency)

- [楽曲解析時の utility タスクの開始遅延](https://github.com/log5r/simple-media-player/wiki/MusicAnalysis-Executor-Trace)

- [Release ビルドでの一覧の列ソート](https://github.com/log5r/simple-media-player/wiki/Table-Sort-KeyPath-Mapping)

- [一括タグ保存後の Mp3tag／Finder／Music 互換性](https://github.com/log5r/simple-media-player/wiki/Metadata-Native-App-Compatibility)

- [選択件数を伝える編集ボタンのアクセシビリティ](https://github.com/log5r/simple-media-player/wiki/Toolbar-Selection-Accessibility)

- [大規模ライブラリの候補検索と名前入力の実測](https://github.com/log5r/simple-media-player/wiki/Large-Library-Input-Performance)

- [Swift と Objective-C の性能調査](Swift-Objective-C-Performance-Audit-2026-10-22)
- [Objective-C++ / C++ の性能追加調査と動画EQの比較](Swift-Objective-Cpp-Performance-Audit-2026-10-22)

- [ユニットテスト精査とコードカバレッジ（2026-10-23）](Unit-Test-Audit-and-Coverage-2026-10-23)
- [テスト強化とカバレッジ再計測（2026-10-23）](Test-Hardening-and-Coverage-2026-10-23)

- [UI テストの端末ごとの保証範囲と要素の探し方](UI-Test-Device-Coverage)

- [ライブラリからの削除と中断後のファイル回収](Library-File-Removal)
- [コンテナ移動後の管理ファイルの参照](Managed-File-Bookmarks)

- [起動時にライブラリを開けない場合の再試行](Library-Startup-Retry)

- [長時間の音声の再生区間と終了通知](Long-Audio-Playback)

- [iPhone・iPad での共有の中断と書き出し対象](Interrupted-Export-Sharing)

- [埋め込みタグとライブラリの保存失敗からの復旧](Metadata-Save-Recovery)
