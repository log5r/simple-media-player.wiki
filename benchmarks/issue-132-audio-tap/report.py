"""Print steady-state allocation counts or timing statistics from a saved run."""
from collections import Counter
from pathlib import Path
from statistics import median
from sys import argv

for name in argv[1:]:
    lines = Path(name).read_text().splitlines()
    print(name, next(line for line in lines if line.startswith("OUT ")))
    rows = [list(map(int, line.split()[1:])) for line in lines if line.startswith("PROBE ")][10:100]
    assert len(rows) == 90
    print("  (all allocs, PCM-sized allocs) per callback:", dict(Counter((row[2], row[3]) for row in rows)))
    times = sorted(row[4] / 1000 for row in rows)
    print(f"  median={median(times):.3f} µs, p95={times[85]:.3f} µs")
