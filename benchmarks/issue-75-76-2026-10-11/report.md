# 再生準備中の一時停止、楽曲解析の協調スレッド占有、旧ゲイン移行

確認日: 2026-10-11（JST）。対象 Issue: #75、#76、#66。検証は合成ファイルと隔離キャッシュを使用した。利用者の楽曲・ライブラリ・保存済み設定を検証用に変更していない。

## #75: 準備が残響の排出期限を超える場合のエンジン保持

`load` は旧曲を止めた後、残響を排出する期限でエンジンを一時停止する。乾いた設定の期限は250msであり、coldな拡張形式の準備がこの期限を超えると、準備完了後の `performPlay` に `engine.start()` の費用が加わる。

修正後は期限時点で「現在の読み込み世代の準備中かつ再生を希望している」場合に限り、`engine.pause()` を見送る。残響バッファのリセットは期限時点で行う。準備失敗または現世代のキャンセル完了は再生希望を解除して一時停止を再予約する。古い世代の終了は世代番号とロードIDの両方で除外する。

準備中の `seek(autoPlay:false)` は、以前の再生希望を解除する。後から `play()` が来た場合は保留中のseekも再生希望へ更新する。この順序処理により、準備受理時に古いseekの停止意図で後着のplayを失わない。stopとpauseは準備自体を続ける従来の意味を維持する。

恒久テスト `AudioEnginePreparationSuspensionTests` は実物の `AudioEngineService` と `AVAudioEngine` を使用する。ファイル準備をセマフォで止め、排出期限を手動で投入して完了順序を固定する。準備の期限前完了・期限超過、再生希望なし、失敗、CancellationError、stop/pause/seek、後着play、suspend、次load、resetを対象とする。エンジン状態と準備Taskは所有するcontrol queueから非同期に読み、古いTaskの完了後にも状態を検査する。

Release `build-for-testing` は成功し、関連5suite・29testsはすべて成功した（5.084秒）。対象suiteは `AudioEnginePreparationSuspensionTests`、`AudioEngineIdleSuspensionTests`、`AudioEngineTrackSwitchTests`、`AudioEngineFinishNotificationTests`、`AudioLoudnessCacheTests`。SwiftLintは新規errorなし。deadline記録の3要素tupleを小さなRequest型へ整理した最終sourceを含め、統合Releaseビルドも成功した。最終統合Releaseの全単体は804 tests /129 suites、39.156秒で全成功し、xcodebuildも終了0だった。全体SwiftLintも終了0（新規errorなし）。ログは `macos-sort-build.log`、`macos-sort-tests.log`、`lint-sort-final.log`。xcresultは `.build/Issue75DerivedData/Logs/Test/Test-SimpleMediaPlayer-2026.10.11_12-08-06-+0900.xcresult`。最初の全単体で見つかった列sortの失敗と修正は末尾に記録する。

計測用Swift本体は `swiftc -O -g` でコンパイルした。linkした採用依存objectはRelease build-for-testing由来でcoverage counterを含み、clang profile runtimeを併せてlinkした。before/afterは同じ依存objectを使用した。coverageなしの製品配布binaryの絶対時間を再現する測定ではない。

実測は現行Release sourceを用い、修正前の `AudioEngineService` だけを HEAD `88f559c81a294505c6a5663beb551ad3a3ab58a1` から取得した。各試行はprev.m4aを再生し、対象の互換PCMcacheを削除してから `load → play` を呼んだ。load呼び出しからplayerNode.play完了までを内部markで測定した。各形式5回の中央値（ms）は次のとおり。

|形式|修正前load→play|修正後load→play|修正前prepare|修正後prepare|修正前start|pause回数 前→後|
|---|---:|---:|---:|---:|---:|---:|
|WV|550.679|426.533|430.896|424.428|110.228|5→0|
|WMA|250.785|250.149|249.168|244.967|なし|0→0|
|APE|1045.680|964.053|983.803|954.804|52.244|5→0|
|MPC|221.047|175.593|214.647|166.329|なし|0→0|

修正後の全形式でengine.startは発生しなかった。WV/APEは準備中pauseとrestartの解消を確認できる。MPCの変化は準備時間自体の差であり、今回の修正効果とは断定しない。WMA/MPCは修正前も実時間のtail期限約357〜360msより早く準備が終わった。どちらのバイナリもstop後500msの放置でpauseを確認した。再生開始markまでの計測であり、音声装置からの可聴音の開始時刻ではない。

残響は実mixer tap出力で確認した。largeHall、wet100%、volume0.15で旧曲を再生し、無音WAVの準備を止めて次曲を再生待ちにした。load後300〜500msの最大振幅は0.017809156で、期限後は1.4925881e-7、準備完了後の無音曲は5.648787e-8だった。期限後にも2bufferを受信し、その間engine.pauseは発生しなかった。したがってengineを保持したまま旧残響を期限後に消せる。通常の次曲が期限前に始まる場合は、恒久テストで旧deadlineがキャンセルされ新曲を停止しないことを確認した。

元ログは `release-build-final.log`、`release-tests.log`、`cold-before.json/log`、`cold-after.json/log`、`tail-after.json/log`。xcresultは `.build/Issue75DerivedData/Logs/Test/Test-SimpleMediaPlayer-2026.10.11_11-40-16-+0900.xcresult`。

## #76: MusicUnderstanding の actor 境界と調査方法

Xcode 27 SDKの公開Swift interfaceでは、`MusicUnderstandingSession` は actor であり、`analyze` と `cancel` は actor に隔離された非同期APIである。`unownedExecutor` は `@_semantics("defaultActor")` と明記されている。ただしdefault actorはTask executor preferenceを継承できる（SE-0417）。このinterfaceだけから外部のexecutor preferenceで実行先を変えられないと判断してはいけない。現行Controllerの解析Taskは `Task(priority:.utility)` で、preference指定はファイルI/Oを分離する `offActor` のdetached Taskにのみある。

Release調査用バイナリは、現行の `MusicAnalysisService.swift`（Controllerを含む）、`MusicAnalysis.swift`、`MusicAnalysisCache.swift`、`FileAttributeCacheKey.swift`、`BlockingWorkExecutor.swift` をそのまま `swiftc -O -g -swift-version 6` でコンパイルした。本体のMainActor既定とApproachable Concurrencyに合わせ、`-default-isolation=MainActor` と `MemberImportVisibility`、`InferIsolatedConformances`、`NonisolatedNonsendingByDefault` の各upcoming-featureを指定した。WAVは既に読み取り可能なので、拡張形式のデコード経路だけをWAV adapterへ置換した。`MusicAnalysisController.load` から全曲解析・局所key/rhythm解析・結果の変換・表示用データ計算までを実行する。解析キャッシュはnilで、利用者の保存済み解析結果を使用しない。

ハーネスはutilityとuserInitiatedの各協調Taskの開始遅延を10ms間隔で記録する。Swift ConcurrencyとTime Profilerを用いて、Release既定幅と `LIBDISPATCH_COOPERATIVE_POOL_STRICT=1` の差を確認する。断定する原因は記録された実行スタックと照合し、SDK actorの契約だけから内部の同期仕事を推定しない。

初回ハーネスはMainActorから解析Taskの完了を直接awaitしていた。Swift Concurrency traceではframework解析のpriorityがMedium(21)になっていた。この条件ではutility遅延が小さかったが、実Playerは戻りTaskを待たないため、実アプリのutility状態を確認する測定としては無効とした。修正版はcontroller.statusを10ms間隔のTask.sleepで観測し、完了後だけtask.valueをawaitする。

修正版のWAV単独1回では、最大開始遅延は既定幅utility8.643ms・userInitiated0.880ms、strict1 utility1171.532ms・userInitiated7.004msだった。さらに、実AudioEngine+normalizer+Controllerでcold WVを再生した。前曲を正規化ONで1.5秒再生し、PCMcacheと対象gainを削除してから解析と次曲load/playを同時開始した。strict1の最大遅延はutility1292.536ms・userInitiated0.293ms、全解析12.364秒、結果ready・pace256点・tempo645点、再生開始markありを確認した。これで従来の0.55〜1.2秒程度の遅延に近い条件を再現できた。解析なし対照は後述の同一統合バイナリで行った。

外部executor preferenceがdefault actorへ伝わる可能性を検証するため、隔離copyでControllerの `analyze(url)` 呼び出し全体を `withTaskExecutorPreference(BlockingWorkExecutor.shared)` で囲んだ。Task本体のMainActor、progress accept、世代判定、cancel/失敗処理は変更しなかった。同じnoawait統合strict1を3回実行したが、utility最大遅延は1281.100/1387.916/1560.555ms（中央値1387.916ms）で、改善しなかった。userInitiated最大の中央値は0.588ms、全解析時間は20.241/13.544/12.907秒（中央値13.544秒）。全回ready・pace256/tempo645・再生markありだった。解析なし1回はutility2.386ms・userInitiated0.432msだった。効果がないため、この候補は製品コードへ採用しない。

初期のawait版で小さかった遅延は修正結果ではなく、待ち方によるpriority昇格で隠れたものと解釈する。SDK内部が新しい独立Taskを作るなど、preferenceの伝播範囲外で仕事をしている可能性はあるが、公開interfaceから生成機序までは特定できない。

Swift ConcurrencyとTime Profilerを同時記録したnoawait実統合traceでは、beforeのutility thread `0x1e2d6bc`（pid64315）に `MusicUnderstanding.KeyModelWrapper` actorの197.321/128.753/128.269msなどのRunning区間があった。Task332のRunning区間4385.190〜4582.511msと、同threadのCPU sample4386.050msを対応付けるとCoreML predictionからEspressoのmemory bindingへ進むstackだった。同じthreadが別時点に `Global Concurrent Executor` のTaskにも使われていたが、Dispatch workerは再利用され得るため、この一致だけを当該区間のexecutor証明には使わない。CPU stackではMusicUnderstandingの未公開symbol、CoreMLのMultiArrayコピー・連結、Espresso処理が観測された。

preferred候補でもutility thread `0x1e30219`（pid65424）にKeyModelWrapperの156.403/130.321/126.325msなどの区間が残った。Task274のRunning区間4002.323〜4158.726msと同threadのCPU sample4002.356msは、CoreML predictionからMusicUnderstanding内部へ進むstackだった。framework/CoreML/Espressoの該当CPU sampleは9175件がこのthreadに集中していた。appの解析frameを持ちframework/CoreML/Espresso frameを持たないsampleはbefore15件、after13件だった。`convert`、局所範囲の処理、`displayData` も実sourceで通した範囲では、appの同期計算に秒単位の占有は観測しなかった。samplingで見えない短い処理がないとは保証しない。

既定幅noawaitの実統合traceも、並行build/testを停止した専用枠で採取した。全解析8.718秒、結果ready・pace256/tempo647・再生markありで、framework TaskはLow/Utility(17)だった。このtrace試行の最大開始遅延はutility3.540ms・userInitiated2.372msであり、記録処理を伴わない試行との中央値には混ぜていない。Task359、KeyModelWrapper actor、thread `0x1e44bf9`（pid80122）のRunning表示とCPU sample4242.614msを対応付けると、Espressoのfloat16/float data format変換、`ExecuteSync`、CoreML prediction、MusicUnderstanding内部を通るstackだった。長いRunning表示をそのまま連続CPU時間とみなさない点はstrict版と同じである。

既定幅とstrict1の双方で、priorityを昇格させない実統合経路のtask/actor/CPUを確認した。追加traceは `integrated-noawait-default.trace`、相関は `integrated-default-correlated.txt`、区間・CPU要約は `integrated-default-{tasks,profile}-summary.txt`。初回await版traceはpriority昇格の参考資料としてのみ残す。

thread欄には正確なdispatch queueラベルが出ないため、上記は同時刻のTask ID・priority・actor・thread ID・CPU sampleまでの対応である。その時点のTaskExecutor/queueを示す列は得られていない。末尾まで伸びる長いRunning表示もあり、表示された区間長だけを連続CPU占有時間とみなさず、Time ProfilerのCPU stackと併せて判断した。framework内部のTask生成やpreference継承の切断点は未公開symbolのため特定できていない。アプリの境界からpreferenceを設定する案で遅延を解消できなかった、という結果までを確認範囲とする。

旧 #66 Wikiの環境もApple M3・macOS27.0.1・Xcode27.0で、今回と一致する。旧 #66 資材との差は、旧測定がcold拡張形式+正規化+service.analyzeのTaskを同時開始し、再生開始後300msで解析をcancelしたのに対し、今回の最終統合版はControllerのprogress受理・displayDataまで通して完了を待った点である。初期WAV版にはdecode/normalizerの併走がなく、初期await版にはpriority昇格もあった。最終版はcold WV・正規化・noawaitで前者を補い、WAV noawaitでもstrict遅延を再現した。解析featureは両者ともstructure/pace/rhythm/keyで、局所key/rhythm補完も現行実sourceのままである。合成波形のレシピは旧スクリプトを復元したが、noise seedが固定されておらず、消失した旧音声との波形一致は保証しない。モデルの初回準備の温度も厳密に固定していない。

#76は製品コードを変更せず、調査結果と不採用案を記録する。改善前後の比較はこの隔離候補で行った。SE-0417はdefault actor/async let/TaskGroupへの継承を定める一方、`Task {}` と `Task.detached {}` の非構造化Taskはpreferenceを継承しない。ただし今回SDK内部がそのどの機序を使ったかは未特定である。元ログは `music-noawait-default-1.json/log`、`music-noawait-strict-1.json/log`、`integrated-noawait-strict-1.json/log`、`integrated-preferred-strict-{1,2,3,control}.json/log`。元traceは `integrated-noawait-before.trace` と `integrated-noawait-preferred.trace`、同時区間の相関は `integrated-{before,preferred}-correlated.txt`、解析済みの区間・CPU stackは `integrated-{before,preferred}-tasks-summary.txt`、`integrated-{before,preferred}-profile-summary.txt`、`integrated-{before,preferred}-app-work.txt`。非trace試行の比較値とtrace試行の観測値は区別し、trace試行の遅延を非trace試行の中央値へ混ぜていない。

executor preferenceの契約は [SE-0417](https://github.com/swiftlang/swift-evolution/blob/main/proposals/0417-task-executor-preference.md) に基づく。採用SDKのinterfaceは `MusicUnderstanding.framework/Versions/A/Modules/MusicUnderstanding.swiftmodule/arm64e-apple-macos.swiftinterface` で確認した。

## #66: 旧形式256件の別プロセス移行

旧リビジョン `6889bd1` の `AudioLoudnessNormalizer.swift` をそのままコンパイルし、seedプロセスで `audioLoudnessNormalizationCache.v1` に256件のゲインを保存した。ファイル名にUnicodeと `|` を含む合成ファイルを使用した。保存先はテスト専用の `UserDefaults` suiteである。

次に現行の `AudioLoudnessCache` と `AudioLoudnessNormalizer` をコンパイルした別プロセスで、同suiteを明示的に隔離cacheへ移行した。新プロセスでは256件すべてのgainが旧値と一致し、旧keyが削除され、`cachedOrMeasuredGain` のmeasure呼び出し回数は0だった。確認後、テスト用suiteを削除した。

さらに、自動移行を呼び出す最初の `entryURL` 起点も別プロセスで確認した。`AudioLoudnessCache` は `defaultDirectory` の保存先1箇所だけを隔離ディレクトリへ差し替えた。旧コードのseed先suiteと新バイナリのプロセス名を専用の同一名 `SimpleMediaPlayerIssue66StartupProbe-66F68DC6` にし、Bundle識別子nil・プロセス名・標準defaultsのdomainを実行前に照合した。この条件下で、変更していない `entryURL → legacyMigration → UserDefaults.standard` の経路が実行され、256/256件一致、再計測0、旧キー削除、新gainファイル256件を確認した。専用domainは終了時に削除した。

これは合成データと専用domainでの自動移行経路の検証である。利用者の既存標準defaults、通常のアプリcache、実楽曲の聴き比べは対象外とした。恒久テスト `aFullLegacyDictionaryMigratesWithoutMeasuringAgain` も追加した。自動経路のログは `legacy-startup-seed.log` と `legacy-startup-verify.log`、コードは `LegacyStartupVerify.swift` である。

ログ: `/private/tmp/smp-issues-75-76/legacy-seed.log`、`legacy-verify.log`。再現コード: `LegacySeed.swift`、`LegacyVerify.swift`、`LegacyAudioLoudnessNormalizer.swift`、`WAVSource.swift`。

## 検証環境と残る範囲

`xcrun xctrace list devices` のオンライン実機はMacBook Proのみだった。iPhoneの登録は存在するがofflineであり、iPhone実機での切り替えと正規化は未検証である。冒頭ノイズ・途中のゲイン変化の聴き比べ、利用者の実楽曲、UIからの操作経路も別途確認が必要である。

元の #66 計測資材は `/private/tmp/claude-501/-Users-judau-dev-github-log5r-simple-media-player/04affa75-cc40-4c54-81a2-a3ad4c4c08af/scratchpad/issue66` に残っていた。元mediaディレクトリは削除済みで、今回は同スクリプトの合成WAVを再生成した。AAC生成は環境でaac_atが拒否されたためffmpeg内蔵aacへ変更した。APE/MPCは採用SFBAudioEngine0.14のconverterで生成した。APE encoderのcallbackがNULLのbytesWritten引数を参照して落ちたため、隔離copyのその1箇所だけにNULL checkを加えてfixtureを生成した。採用依存のsource/packageは変更していない。sourceは240秒44.1kHz stereo PCM16で、WV/WMA/APEは240秒、MPCは239.072653秒だった。

## 元ログと再現資材

本文中のログ名は、明記のない限り `/private/tmp/smp-issues-75-76/` 内のファイルである。最小再現セットは同ディレクトリの `repro/` に保存する。

最小再現セットのREADMEはroot/work/derivedDataを環境変数で指定する手順を含む。scriptsはPython構文とbash構文を確認済みだが、パラメータ化したセット一式での全再実行は未実施である。元測定は本文に挙げた固定tmpパスの版で実行した。

## 全単体で検出したRelease列ソートの不具合

全単体の初回Release実行で、16列すべてのsort-field変換が失敗した。実callsiteも `String(describing: comparator.keyPath)` の末尾プロパティ名に依存しており、最適化によってdebug用descriptionがその形にならないと列sortを適用できなかった。修正は `MediaTableRow.sortField` が `PartialKeyPath<MediaTableRow>` を直接受け、16列のkeyPathとfieldを等値mappingで対応させるものにした。テストも実Tableと同じ `KeyPathComparator<MediaTableRow>.keyPath` 境界を通し、16列の対応と未知の `.id` がnilを返すことを検査する。repo全体を検索し、同じString化によるkeyPath変換はこのcallsiteとテストだけだった。修正後のRelease再ビルドと全804 tests/129 suitesが成功（39.156秒、xcodebuild終了0）、全体lintも終了0だった。16列と未知keyPathのtestは0.001秒で成功した。修正前の16expectations失敗は `macos-final-tests.log`、修正後は `macos-sort-tests.log` に残している。
