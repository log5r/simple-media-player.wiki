#!/bin/zsh
set -eu
artifact_directory="$(cd -- "$(dirname -- "$0")" && pwd)"
repository_directory="${1:?Usage: run.sh REPOSITORY_DIRECTORY [RESULT_DIRECTORY]}"
result_directory="${2:-$artifact_directory}"
mkdir -p "$result_directory"
xcrun swiftc -swift-version 6 -O -parse-as-library \
  -module-cache-path "$result_directory/module-cache" \
  "$artifact_directory/Benchmark.swift" \
  "$artifact_directory/EmbeddedMetadataEditabilityChecker.swift" \
  "$artifact_directory/PredicateExtracts.swift" \
  "$artifact_directory/OldLibraryService.swift" \
  -o "$result_directory/benchmark"
"$result_directory/benchmark" "$repository_directory" "$result_directory"
