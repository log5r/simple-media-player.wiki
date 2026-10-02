#!/bin/zsh
set -euo pipefail
benchmark_directory=${0:A:h}
benchmark_stores=${1:-${benchmark_directory}/stores}
xcrun swiftc -parse-as-library -swift-version 6 -O \
  -module-cache-path "${benchmark_directory}/module-cache" \
  "${benchmark_directory}/before/MediaItem.swift" "${benchmark_directory}/before/Localization.swift" \
  "${benchmark_directory}/Benchmark.swift" -o "${benchmark_directory}/before-benchmark"
xcrun swiftc -parse-as-library -swift-version 6 -O -D AFTER \
  -module-cache-path "${benchmark_directory}/module-cache" \
  "${benchmark_directory}"/after/*.swift "${benchmark_directory}/Benchmark.swift" \
  -o "${benchmark_directory}/after-benchmark"
mkdir -p "${benchmark_stores}"
for mode in before after; do
  if [[ ! -f "${benchmark_stores}/${mode}-random/store.sqlite" ]]; then
    "${benchmark_directory}/${mode}-benchmark" seed "${benchmark_stores}/${mode}-random" random
  fi
done
for repetition in 1 2 3; do
  for mode in before after; do
    "${benchmark_directory}/${mode}-benchmark" fetch "${benchmark_stores}/${mode}-random" random
  done
done
if [[ ! -f "${benchmark_stores}/after-jpeg/store.sqlite" ]]; then
  "${benchmark_directory}/after-benchmark" seed "${benchmark_stores}/after-jpeg" jpeg
fi
for size in 60 600; do
  "${benchmark_directory}/after-benchmark" scroll "${benchmark_stores}/after-jpeg" jpeg "${size}"
done
for mode in before after; do
  if [[ ! -f "${benchmark_stores}/${mode}-import/store.sqlite" ]]; then
    "${benchmark_directory}/${mode}-benchmark" import "${benchmark_stores}/${mode}-import" random
  fi
done
