#!/usr/bin/env bash
set -euo pipefail

project_root="${1:?Usage: reproduce-review.sh app_repository}"
asset_directory="$(cd "$(dirname "$0")" && pwd)"
run_directory="$(mktemp -d)"
trap 'rm -rf "$run_directory"' EXIT
baseline_commit="4494b07b97f48e7fcfc2a2ac457c20a18b8f704f"
after_commit="$(git -C "$project_root" rev-parse HEAD)"
git -C "$project_root" show "$baseline_commit:SimpleMediaPlayer/Services/ExtendedAudioCache.swift" \
    > "$run_directory/baselineCache.swift"
cp "$project_root/SimpleMediaPlayer/Services/ExtendedAudioCache.swift" "$run_directory/afterCache.swift"

xcrun swiftc -swift-version 6 -parse-as-library -module-cache-path "$run_directory/modules" \
    "$run_directory/baselineCache.swift" \
    "$asset_directory/ReviewHarness.swift" -o "$run_directory/before"
xcrun swiftc -swift-version 6 -parse-as-library -module-cache-path "$run_directory/modules" \
    -D AFTER "$run_directory/afterCache.swift" \
    "$asset_directory/ReviewHarness.swift" -o "$run_directory/after"
xcrun swiftc -swift-version 6 -parse-as-library -module-cache-path "$run_directory/modules" \
    -D AFTER -D ALIAS "$run_directory/afterCache.swift" \
    "$asset_directory/ReviewHarness.swift" -o "$run_directory/after-alias"
"$run_directory/before" > "$run_directory/before.json"
"$run_directory/after" > "$run_directory/after.json"
"$run_directory/after-alias" > "$run_directory/after-alias.json"

python3 - "$run_directory" "$baseline_commit" "$after_commit" <<'PY'
import hashlib
import json
from pathlib import Path
import sys

directory = Path(sys.argv[1])
result = {"baseline_commit": sys.argv[2], "after_commit": sys.argv[3]}
for name, filename in (("before_canonical", "before.json"), ("after_canonical", "after.json"),
                       ("after_alias", "after-alias.json")):
    result[name] = json.loads((directory / filename).read_text())
result["cache_source_sha256"] = {
    name: hashlib.sha256((directory / filename).read_bytes()).hexdigest()
    for name, filename in (("before", "baselineCache.swift"), ("after", "afterCache.swift"))
}
print(json.dumps(result, indent=2, sort_keys=True))
PY
