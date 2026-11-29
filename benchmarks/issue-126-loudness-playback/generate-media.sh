#!/bin/bash
# Synthetic stereo test signals for issue #126. No source recordings are used.
set -euo pipefail

output_directory=${1:?Usage: generate-media.sh OUTPUT_DIRECTORY}
mkdir -p "$output_directory"
ffmpeg_options=(-hide_banner -loglevel error -n)

# A different tone in each channel identifies which track is still audible around the switch.
ffmpeg "${ffmpeg_options[@]}" -f lavfi \
    -i "aevalsrc='0.12*sin(2*PI*490*t)|0.12*sin(2*PI*730*t)':s=44100:d=12" \
    -af 'afade=t=in:d=0.020,afade=t=out:st=11.90:d=0.10' \
    -c:a pcm_s16le "$output_directory/previous.wav"

# The steady target is low enough for the app's normalization gain to be observable.
ffmpeg "${ffmpeg_options[@]}" -f lavfi \
    -i "aevalsrc='0.038*sin(2*PI*970*t)|0.038*sin(2*PI*1330*t)':s=44100:d=30" \
    -af 'afade=t=in:d=0.020,afade=t=out:st=29.9:d=0.1' \
    -c:a pcm_s16le "$output_directory/target.wav"

# Both input formats should decode to the same samples.
ffmpeg "${ffmpeg_options[@]}" -i "$output_directory/target.wav" \
    -c:a wavpack "$output_directory/target.wv"
ffmpeg -v error -i "$output_directory/target.wav" -map 0:a -f hash -hash sha256 -
ffmpeg -v error -i "$output_directory/target.wv" -map 0:a -f hash -hash sha256 -
