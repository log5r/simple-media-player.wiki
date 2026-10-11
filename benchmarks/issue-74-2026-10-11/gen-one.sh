#!/bin/zsh
# usage: gen-one.sh <index> <outdir>
set -e
i=$1; out=$2
n=$(printf "%03d" $i)
fmt=$(( i % 3 ))
freq=$(( 220 + i ))
tmp=$(mktemp -d)
/opt/homebrew/bin/ffmpeg -nostdin -loglevel error -f lavfi -i "sine=frequency=${freq}:sample_rate=44100:duration=30" -ac 2 -c:a pcm_s16le "$tmp/a.wav"
title="Song $n"; artist="Artist $(( i % 20 ))"; album="Album $(( i % 40 ))"; comment="Original comment $n"
case $fmt in
  0) /opt/homebrew/bin/lame --quiet -b 192 --id3v2-only --tt "$title" --ta "$artist" --tl "$album" --tc "$comment" "$tmp/a.wav" "$out/song$n.mp3" ;;
  1) /opt/homebrew/bin/ffmpeg -nostdin -loglevel error -i "$tmp/a.wav" -c:a aac -b:a 192k -movflags +faststart -metadata title="$title" -metadata artist="$artist" -metadata album="$album" -metadata comment="$comment" "$out/song$n.m4a" ;;
  2) /opt/homebrew/bin/flac --silent -5 -T "TITLE=$title" -T "ARTIST=$artist" -T "ALBUM=$album" -T "COMMENT=$comment" -o "$out/song$n.flac" "$tmp/a.wav" ;;
esac
rm -rf "$tmp"
