# Signalsmith Stretch の固定遅延・リセット・終端の検証

2026-10-17 に実施した合成信号の検証を保存した。インパルス、正弦波、決定的な乱数だけを生成し、提供音源、録画、音声ファイル、実行バイナリは含めていない。ライブラリとアダプターはアプリ側のソースを使う。採用バージョンと設計判断は [Signalsmith Stretch によるピッチ処理](../../Pitch-Shifting-with-Signalsmith-Stretch.md) を参照する。

| ファイル | 検証する条件 |
| --- | --- |
| `stream-tests.cpp` | C++ ライブラリ単体。44.1／48 kHz、可変ブロック、両端のインパルス、正弦波、乱数、リセットとピッチ変更時の C++ `new`／`new[]` 計測 |
| `stream-tests.jsonl` | 上記の測定値。`pattern` は 0 が両端インパルス、1 が 440 Hz、2 が乱数。`split` は計算分散の有無 |
| `au-tests.mm` | 本番 `SMPPitchEffect`。44.1／48／96 kHz、ブロック分割、無音フラグ付き入力、リセット、入力取得中のリセット |
| `au-tests.txt` | 世代照合を加えた本番アダプターでの結果 |
| `au-reset-pull-before.txt` | 比較用。reset 要求だけを atomic 化し、render 中の世代照合をまだ加えていない中間版では旧インパルスが残った |
| `engine-tests.mm` / `.txt` | AVAudioEngine のオフライン処理。64／4800 フレームを file／segment で予約し、追加の無音バッファを予約せず末尾まで描画 |
| `live-engine-tests.mm` / `.txt` | mainMixer の音量を 0 にした実時間エンジン。effect 出力の tap と `dataPlayedBack` 通知を観測 |

保存した測定は macOS 27.0.1、Xcode 27.0、arm64 で行った。ライブラリ単体は `-O3`、本番アダプターは `-O2` でコンパイルした。以下の再実行コマンドも同じ最適化条件を指定する。実出力デバイスのバッファ長やスケジューリングは実行環境によって変わる。

`stream-tests.cpp` の計測対象は C++ `new`／`new[]` である。`process`、`reset`、`setTransposeSemitones` の呼び出し中の追加確保は 0 だった。Accelerate 内部の `malloc` 等は計測していないため、すべての内部処理でメモリー確保が起きないことを証明する結果としては扱わない。

入力取得中のリセットは `au-tests.mm` の pull callback 内で再現する。最初の試作では公開 reset から `AUAudioUnit.reset` を呼んでおり、同一 render 中の再入で `flushEventSchedule` 内の mutex を待ち続けた。公開 reset を atomic 要求に分けた中間版では待ちはなくなったが、旧入力のインパルスが peak 0.5 で残った。本番アダプターでは入力要求前、入力取得後、DSP 処理後で世代を照合し、途中で reset されたブロックを無音にする。保存した修正後の結果では旧インパルスの peak は 0 である。

Wiki を clone したディレクトリで、`SMP_REPO` をアプリの checkout に設定して実行する。出力は新しい一時ディレクトリに作る。

```bash
set -euo pipefail
: "${SMP_REPO:?Set SMP_REPO to the app checkout}"
probe_dir="$(pwd)/benchmarks/signalsmith-stretch-2026-10-17"
run_dir="$(mktemp -d /tmp/smp-signalsmith-XXXXXX)"
vendor_dir="$SMP_REPO/SimpleMediaPlayer/Vendor/SignalsmithStretch"
service_dir="$SMP_REPO/SimpleMediaPlayer/Services"

xcrun --sdk macosx clang++ -std=c++17 -O3 -DNDEBUG \
  -DSIGNALSMITH_USE_ACCELERATE -I "$vendor_dir" \
  "$probe_dir/stream-tests.cpp" -framework Accelerate \
  -o "$run_dir/stream-tests"
"$run_dir/stream-tests" > "$run_dir/stream-tests.jsonl"

for probe in au-tests engine-tests live-engine-tests; do
  xcrun --sdk macosx clang++ -std=c++17 -O2 -fobjc-arc -fblocks -fmodules \
    -I "$service_dir" "$service_dir/PitchShiftAudioUnit.mm" "$probe_dir/$probe.mm" \
    -framework Foundation -framework AVFoundation -framework AudioToolbox -framework Accelerate \
    -o "$run_dir/$probe" > "$run_dir/$probe-compile.log" 2>&1
  "$run_dir/$probe" > "$run_dir/$probe.txt" 2> "$run_dir/$probe-runtime.log"
done
printf 'Results: %s\n' "$run_dir"
```

`engine-tests` と `live-engine-tests` は一時的な合成 CAF を作成し、各ケース終了時に削除する。実時間テストは mainMixer の音量を 0 に設定するが、Core Audio の出力デバイスを使用する。実行環境が Audio Unit や出力デバイスの使用を制限する場合、その失敗を DSP の測定値には含めない。アプリの App Sandbox を無効にする必要はない。

オフライン手動レンダリングでは `dataPlayedBack` が発火しなかったため、`engine-tests.txt` の `completionObservedAt=-1` は完了通知時刻の測定結果ではない。実時間側では全 4 ケースで両端インパルスと完了通知を確認した。通知時刻は tap から推定した最後のインパルスの host 時刻より約 2.6〜6.4 ms 早く、処理遅延 120 ms 全体を切り捨てる通知ではなかった。この差は出力バッファや tap の時刻の解釈を含むため、スピーカーから聞こえる瞬間を測定した値としては扱わない。
