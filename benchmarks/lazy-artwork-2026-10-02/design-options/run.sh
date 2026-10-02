#!/bin/zsh
set -euo pipefail
benchmark_directory=${0:A:h}
benchmark_stores=${1:-${benchmark_directory}/stores}
xcrun swiftc -parse-as-library -swift-version 6 -O \
  -module-cache-path "${benchmark_directory}/module-cache" \
  "${benchmark_directory}/ArtworkMemoryBenchmark.swift" \
  -o "${benchmark_directory}/benchmark"
mkdir -p "${benchmark_stores}"
for mode in inline external key relationship; do
  if [[ ! -f "${benchmark_stores}/${mode}/store.sqlite" ]]; then
    "${benchmark_directory}/benchmark" seed "${mode}" "${benchmark_stores}/${mode}"
  fi
done
for repetition in 1 2 3; do
  for mode in inline external key relationship; do
    "${benchmark_directory}/benchmark" fetch "${mode}" "${benchmark_stores}/${mode}"
  done
done
