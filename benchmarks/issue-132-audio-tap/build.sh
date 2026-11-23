#!/bin/bash
set -eu
dir=$1
platform=$2
case "$platform" in
  mac) sdk=macosx; target=arm64-apple-macos27 ;;
  sim) sdk=iphonesimulator; target=arm64-apple-ios27.0-simulator ;;
  *) echo 'Specify mac or sim' >&2; exit 1 ;;
esac
root=$(cd "$(dirname "$0")" && pwd)
sdkpath=$(xcrun --sdk "$sdk" --show-sdk-path)
xcrun --sdk "$sdk" clang -O2 -isysroot "$sdkpath" -target "$target" -c "$root/probe.c" -o "$dir/$platform.o"
xcrun --sdk "$sdk" swiftc -O -whole-module-optimization -swift-version 6 -module-cache-path "$dir/ModuleCache" -sdk "$sdkpath" -target "$target" -import-objc-header "$root/probe.h" "$dir"/*.swift "$root"/Mode.swift "$root"/main.swift "$dir/$platform.o" -o "$dir/$platform"
