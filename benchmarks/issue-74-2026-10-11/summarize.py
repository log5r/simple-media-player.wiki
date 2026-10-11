from pathlib import Path
import json, statistics, sys
root = Path(sys.argv[1] if len(sys.argv) > 1 else '/private/tmp/smp-issues-74')
summary = {}
for version in ['before', 'after']:
    paths = sorted((root / 'results').glob(f'{version}-Release-placeholders-*.json'))
    if len(paths) != 3:
        raise SystemExit(f'{version}: expected 3 runs, found {len(paths)}')
    for run in [1, 2, 3]:
        log = root / 'results' / f'run-{version}-{run}.log'
        assert 'Test run with 1 test in 1 suite passed' in log.read_text(), f'{log}: expected exactly one Swift Testing test'
    rows = [json.loads(path.read_text()) for path in paths]
    for path, row in zip(paths, rows):
        for field in ['updated', 'verifiedFiles', 'persistedChanged', 'saveCount', 'didSaveNotifications']:
            assert row[field] == 500, (path, field, row[field])
        for field in ['failed', 'unprocessed']:
            assert row[field] == 0, (path, field, row[field])
        expected = {'id3Reader': 167, 'mp4Reader': 167, 'flacReader': 166}
        for field, count in expected.items():
            assert row['probes'].get(field, 0) == count, (path, field, row['probes'])
        assert row['probes'].get('allMetadata', 0) == (500 if version == 'before' else 0), (path, row['probes'])
        assert row['probes'].get('commonMetadataFallback', 0) == 0, (path, row['probes'])
    times = [row['elapsedSeconds'] for row in rows]
    summary[version] = {'files': [str(path.relative_to(root)) for path in paths],
                        'elapsedSeconds': times, 'medianSeconds': statistics.median(times),
                        'saveTotalSeconds': [row['saveTotalSeconds'] for row in rows],
                        'probes': rows[0]['probes']}
summary['reductionPercent'] = 100 * (1 - summary['after']['medianSeconds'] / summary['before']['medianSeconds'])
result = json.dumps(summary, indent=2, ensure_ascii=False)
(root / 'results' / 'summary.json').write_text(result + '\n')
print(result)
