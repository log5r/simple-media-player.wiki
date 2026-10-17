import json
import pathlib
import sys

import numpy as np

root = pathlib.Path(sys.argv[1])
records = [json.loads(line) for line in (root / 'results.jsonl').read_text().splitlines()][1:]
for record in records:
    kind = record['name'].split('-')[0]
    rate = int(record['sample_rate'])
    samples = np.fromfile(root / 'results' / (record['name'] + '.f32'), dtype='<f4')
    # Exclude the first and last second: startup, fade and unflushed tail are not scored.
    stationary = samples[rate:5 * rate].astype(float)
    power = abs(np.fft.rfft(stationary * np.hanning(len(stationary)))) ** 2
    frequencies = np.fft.rfftfreq(len(stationary), 1 / rate)
    factor = 2 ** (record['pitch'] / 1200)
    if kind == 'sine':
        targets = [1000]
    elif kind == 'saw':
        targets = np.arange(1, 61) * 110
    elif kind == 'chord':
        targets = np.concatenate([np.arange(1, 13) * value for value in [110, 138.59131548843604, 164.81377845643496]])
    else:
        targets = []
    mask = np.zeros(len(frequencies), bool)
    for target in targets:
        mask |= abs(frequencies - target * factor) < 5
    record['energy_outside_expected_tones_db'] = (
        float(10 * np.log10(max(1e-20, np.sum(power[~mask]) / np.sum(power)))) if len(targets) else None
    )
    record['stationary_rms'] = float(np.sqrt(np.mean(stationary ** 2)))
    record['stationary_peak'] = float(np.max(np.abs(stationary)))
    record['peak_dbfs'] = float(20 * np.log10(record['peak']))
    if record['pitch'] in [0, -300]:
        print(record['name'], 'peak', round(record['peak'], 3),
              'samples>1', record['over_1_samples'],
              'outside_tones_db', record['energy_outside_expected_tones_db'],
              'render_ms', round(record['render_seconds'] * 1000, 1))
(root / 'analysis.json').write_text(json.dumps(records, indent=2) + '\n')
