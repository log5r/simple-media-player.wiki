from pathlib import Path
import json, subprocess, sys
version = sys.argv[1]
assert version in {'before', 'after'}
root = Path(sys.argv[2] if len(sys.argv) > 2 else '/private/tmp/smp-issues-74')
packages = sys.argv[3] if len(sys.argv) > 3 else '/Users/judau/dev/github/log5r/simple-media-player/.build/SourcePackages'
command = ['xcodebuild', 'test-without-building', '-project', 'SimpleMediaPlayer.xcodeproj', '-scheme', 'SimpleMediaPlayer',
           '-destination', 'platform=macOS', '-configuration', 'Release', '-derivedDataPath', str(root / f'dd-{version}'),
           '-clonedSourcePackagesDirPath', packages, '-skipPackagePluginValidation', '-parallel-testing-enabled', 'NO',
           '-collect-test-diagnostics', 'never', 'CODE_SIGNING_ALLOWED=NO', 'ENABLE_TESTABILITY=YES',
           '-only-testing:SimpleMediaPlayerTests/Issue74BulkBenchmarkTests/bulkCommentEdit500Placeholders()']
for run in [1, 2, 3]:
    print(f'{version} run {run} started', flush=True)
    existing = set((root / 'results').glob(f'{version}-Release-placeholders-*.json'))
    log_path = root / 'results' / f'run-{version}-{run}.log'
    with log_path.open('w') as log:
        subprocess.run(command, cwd=root / version, stdout=log, stderr=subprocess.STDOUT, check=True)
    assert 'Test run with 1 test in 1 suite passed' in log_path.read_text(), f'{log_path}: expected exactly one Swift Testing test'
    created = set((root / 'results').glob(f'{version}-Release-placeholders-*.json')) - existing
    assert len(created) == 1, f'{log_path}: expected one new JSON, found {len(created)}'
    row = json.loads(created.pop().read_text())
    assert row['updated'] == row['verifiedFiles'] == row['persistedChanged'] == 500, row
    assert row['failed'] == row['unprocessed'] == 0, row
    print(f'{version} run {run} succeeded', flush=True)
