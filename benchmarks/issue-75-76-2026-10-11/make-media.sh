#!/bin/bash
set -euo pipefail
M="$1"; mkdir -p "$M"; cd "$M"
FF=("${SMP_FFMPEG:-/opt/homebrew/bin/ffmpeg}" -hide_banner -loglevel error -y)
"${FF[@]}" -f lavfi -i "anoisesrc=d=240:c=pink:r=44100:a=0.08" -f lavfi -i "aevalsrc='0.2*sin(2*PI*220*t)*(0.6+0.4*sin(2*PI*0.5*t))+0.15*sin(2*PI*330*t+sin(2*PI*3*t))|0.2*sin(2*PI*277*t)*(0.6+0.4*sin(2*PI*0.7*t))+0.15*sin(2*PI*440*t)':s=44100:d=240" -filter_complex "[0:a]aformat=channel_layouts=stereo[n];[n][1:a]amix=inputs=2:normalize=0" -c:a pcm_s16le source.wav
"${FF[@]}" -f lavfi -i "anoisesrc=d=180:c=brown:r=44100:a=0.1" -f lavfi -i "aevalsrc='0.2*sin(2*PI*196*t)|0.2*sin(2*PI*247*t)':s=44100:d=180" -filter_complex "[0:a]aformat=channel_layouts=stereo[n];[n][1:a]amix=inputs=2:normalize=0" -c:a aac -b:a 256k prev.m4a
"${FF[@]}" -i source.wav -c:a libmp3lame -b:a 256k track.mp3
"${FF[@]}" -i source.wav -c:a aac -b:a 256k track.m4a
"${FF[@]}" -i source.wav -c:a flac track.flac
"${FF[@]}" -i source.wav -c:a wavpack track.wv
"${FF[@]}" -i source.wav -c:a wmav2 -b:a 192k track.wma

"${FF[@]}" -f lavfi -i "anullsrc=r=44100:cl=mono" -t 10 -c:a pcm_s16le silent.wav
