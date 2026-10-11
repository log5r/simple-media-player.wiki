#!/bin/zsh
set -euo pipefail
root=${2:-/private/tmp/smp-issues-74}
packages=${3:-/Users/judau/dev/github/log5r/simple-media-player/.build/SourcePackages}
version=$1
cd "$root/$version"
xcodebuild build-for-testing -project SimpleMediaPlayer.xcodeproj -scheme SimpleMediaPlayer -destination 'platform=macOS' -configuration Release -derivedDataPath "$root/dd-$version" -clonedSourcePackagesDirPath "$packages" -skipPackagePluginValidation CODE_SIGNING_ALLOWED=NO ENABLE_TESTABILITY=YES > "$root/results/build-$version.log" 2>&1
script_dir="${0:A:h}"
python3 "$script_dir/run_compiled.py" "$version" "$root" "$packages"
