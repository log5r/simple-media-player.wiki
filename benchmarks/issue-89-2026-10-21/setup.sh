#!/bin/bash
set -euo pipefail
probe_dir="$(cd "$(dirname "$0")" && pwd)"
repository_dir="${1:?Usage: setup.sh /path/to/simple-media-player [prepare-only]}"
revision="f5756158f6fd51ff8ee76e3af310512cfbee1d0f"
mkdir -p "$probe_dir/source-before" "$probe_dir/source-after"
source_files=(
  SimpleMediaPlayer/Services/SpectrumAnalyzer.swift
  SimpleMediaPlayer/Services/SpectrumFFT.swift
  SimpleMediaPlayer/Services/SpectrumSmoothing.swift
  SimpleMediaPlayer/Services/AudioFrameData.swift
  SimpleMediaPlayer/Services/VideoSpectrumAccumulator.swift
  SimpleMediaPlayer/Services/VideoAudioSampleRing.swift
  SimpleMediaPlayer/Services/VideoEqualizerProcessor.swift
  SimpleMediaPlayer/Services/VideoPlayerService.swift
  SimpleMediaPlayer/Models/EqualizerSettings.swift
  SimpleMediaPlayer/Models/MediaFormatInfo.swift
)
for source_file in "${source_files[@]}"; do
    source_name="${source_file##*/}"
    git -C "$repository_dir" show "$revision:$source_file" > "$probe_dir/source-before/$source_name"
    cp "$probe_dir/source-before/$source_name" "$probe_dir/source-after/$source_name"
done
patch -s -p1 -d "$probe_dir/source-after" < "$probe_dir/production-fix.patch"
python3 "$probe_dir/instrument.py" "$probe_dir/source-before" "$probe_dir/source-after"
if [ "${2:-}" = "prepare-only" ]; then exit 0; fi
command -v swiftc >/dev/null
command -v ffmpeg >/dev/null
ffmpeg -hide_banner -loglevel error -f lavfi -i 'color=c=black:s=160x90:r=10:d=8' -f lavfi -i 'aevalsrc=0.35*sin(2*PI*55*t)|0.35*sin(2*PI*110*t):s=48000:d=8:c=stereo' -c:v libx264 -preset ultrafast -pix_fmt yuv420p -c:a aac -b:a 192k -shortest -y "$probe_dir/tones.mp4"
ffmpeg -hide_banner -loglevel error -f lavfi -i 'color=c=black:s=160x90:r=10:d=8' -f lavfi -i 'anullsrc=r=48000:cl=stereo:d=8' -c:v libx264 -preset ultrafast -pix_fmt yuv420p -c:a aac -b:a 192k -shortest -y "$probe_dir/silence.mp4"
for probe_variant in before after; do
    if ! swiftc -parse-as-library -swift-version 6 -O -module-cache-path "$probe_dir/ModuleCache" "$probe_dir/source-$probe_variant/"*.swift "$probe_dir/Support.swift" "$probe_dir/Probe.swift" -o "$probe_dir/probe-$probe_variant" > "$probe_dir/compile-$probe_variant.log" 2>&1; then
        tail -n 30 "$probe_dir/compile-$probe_variant.log"
        exit 1
    fi
    for response_mode in slow normal fast; do
        "$probe_dir/probe-$probe_variant" "$probe_dir" "$response_mode" > "$probe_dir/$probe_variant-$response_mode.log" 2>&1
        printf '%s %s: %s\n' "$probe_variant" "$response_mode" "$probe_dir/$probe_variant-$response_mode.log"
        rg 'PHASE|PLAYBACK|END' "$probe_dir/$probe_variant-$response_mode.log"
    done
done
