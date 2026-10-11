# 測定ソースの来歴

基準HEAD: `88f559c81a294505c6a5663beb551ad3a3ab58a1`。測定日: 2026-10-11 JST。

`source-snapshots/sources-before` と `sources-after` は #75 の実コンパイルに投入したファイルをそのまま保存した。beforeのAudioEngineServiceだけを基準HEADから取得し、afterは当日の作業中sourceである。両者とも時刻markとmixer tapを計測用に挿入し、キャッシュ保存先を隔離している。

`sources-integrated` は #76 noawait実統合測定に投入したsource、`sources-preferred` は不採用のexecutor preference候補の実コンパイルsourceである。計測hookと隔離cache以外の製品コードは当日の作業中sourceを使用した。`music-wav-verbatim` はWAV単独測定の入力だった製品sourceの保存版であり、計測後にも変更されていない該当ファイルからコピーした。probeとWAV adapterはrepro直下に保存している。

`legacy` は旧gain生成sourceと、自動移行確認でdefaultDirectoryのみを隔離保存先へ差し替えたcache sourceを含む。旧sourceのrevisionは `6889bd1`。command.txtは実測時のコンパイル引数の記録であり、実行環境の絶対パスを含む。移動後の再現にはREADMEのパラメータ化したscriptsを使う。

`SHA256SUMS` はsnapshot、probe、再現script、resultsのSHA-256である。trace bundle、音声fixture、binary、依存objectは含まない。package objectのcoverage条件はreport本文とREADMEを参照。
