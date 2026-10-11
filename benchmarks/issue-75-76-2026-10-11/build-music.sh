#!/bin/bash
set -euo pipefail
: "${SMP_REPO:?}" "${SMP_WORK:?}"
mkdir -p "$SMP_WORK"
xcrun swiftc -O -g -swift-version 6 -default-isolation=MainActor \
 -enable-upcoming-feature MemberImportVisibility -enable-upcoming-feature InferIsolatedConformances \
 -enable-upcoming-feature NonisolatedNonsendingByDefault -parse-as-library \
 -module-cache-path "$SMP_WORK/module-cache" -o "$SMP_WORK/music-probe" \
 "$SMP_WORK/MusicUnderstandingProbe.swift" "$SMP_WORK/WAVSource.swift" \
 "$SMP_REPO/SimpleMediaPlayer/Services/BlockingWorkExecutor.swift" \
 "$SMP_REPO/SimpleMediaPlayer/Services/MusicAnalysisService.swift" \
 "$SMP_REPO/SimpleMediaPlayer/Services/MusicAnalysisCache.swift" \
 "$SMP_REPO/SimpleMediaPlayer/Services/FileAttributeCacheKey.swift" \
 "$SMP_REPO/SimpleMediaPlayer/Models/MusicAnalysis.swift"
