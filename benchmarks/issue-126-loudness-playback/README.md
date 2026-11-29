# 音量の自動調整を使った曲切り替えの計測

macOS 27.0.1、Xcode 27.2（27B52）、Python 3 と NumPy、FFmpeg を使う。`6889bd1` と `08863cf` のアプリソースを個別に書き出す。録音用の変更は、書き出したソースにだけ適用する。録音時は音声出力を使う。アプリ内の音量は 0.15 に設定する。

以下をアプリのリポジトリルートで Bash から実行する。`SMP126_BENCH` にはこの README と再現用コードがあるディレクトリを指定する。

```bash
export SMP126_BENCH=/absolute/path/to/benchmarks/issue-126-loudness-playback
export SMP126_RUN="$PWD/.build/issue-126-reproduction"
mkdir -p "$SMP126_RUN/before" "$SMP126_RUN/after"
git archive 6889bd1 | tar -x -C "$SMP126_RUN/before"
git archive 08863cf | tar -x -C "$SMP126_RUN/after"
bash "$SMP126_BENCH/generate-media.sh" "$SMP126_RUN/media"

for variant in before after; do
  python3 "$SMP126_BENCH/instrument.py" "$SMP126_RUN/$variant" "$variant"
  ./scripts/ci-xcodebuild.sh "issue126-record-$variant" \
    -project "$SMP126_RUN/$variant/SimpleMediaPlayer.xcodeproj" \
    -scheme SimpleMediaPlayer -destination 'platform=macOS' -configuration Release \
    -derivedDataPath "$SMP126_RUN/Build-$variant" \
    -clonedSourcePackagesDirPath "$PWD/.build/SourcePackages" \
    -skipPackagePluginValidation CODE_SIGNING_ALLOWED=NO \
    "PRODUCT_BUNDLE_IDENTIFIER=com.log5.SimpleMediaPlayer.Issue126.$variant" build
done

mkdir -p "$SMP126_RUN/recordings"
for variant in before after; do
  LLVM_PROFILE_FILE="$SMP126_RUN/recordings/$variant.profraw" \
    "$SMP126_RUN/Build-$variant/Build/Products/Release/SimpleMediaPlayer.app/Contents/MacOS/SimpleMediaPlayer" \
      "$SMP126_RUN/media" "$SMP126_RUN/recordings/$variant"
done
python3 "$SMP126_BENCH/inspect-wavs.py" "$SMP126_RUN/recordings" > "$SMP126_RUN/measurements.json"
```

各録音の WAV と JSON を `recordings` に保存する。JSON の `switch` は `load` を呼ぶ直前、`play` はプレーヤーノードに再生を要求した直後、`gain` は補正を適用する直前の時刻を示す。`measurements.json` の補正開始と終了は、録音に現れる音量変化の 10% と 90% の時刻を示す。

音源の生成スクリプトは WAV と WavPack の PCM ハッシュを出力する。旧版のデコード済み CAF では入力 PCM が変わるため、旧版の WavPack では音量を比較せず、録音チャンネルごとの周波数と実効値だけを記録する。聴取時はファイル間の音量差が残るように同じ音量設定で再生する。
