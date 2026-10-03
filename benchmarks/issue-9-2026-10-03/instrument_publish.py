#!/usr/bin/env python3
"""Add clock recording to a benchmark-only copy of publish; production source remains unchanged."""
import argparse
from pathlib import Path

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('source', type=Path)
parser.add_argument('output', type=Path)
args = parser.parse_args()
text = args.source.read_text()
marker = '    private func publish(_ result: LibraryListResult) {\n'
if text.count(marker) != 1:
    raise SystemExit('publish declaration changed; review measurement insertion before running.')
text = text.replace(marker, marker + '''        let issue9PublishStart = ContinuousClock.now
        defer { PublicationTimings.record(milliseconds(since: issue9PublishStart)) }
''', 1)
args.output.mkdir(parents=True, exist_ok=True)
(args.output / 'LibraryListProjection.swift').write_text(text)
(args.output / 'PublicationTimings.swift').write_text('''import Foundation

@MainActor
enum PublicationTimings {
    private static var durations: [Double] = []
    static func record(_ milliseconds: Double) { durations.append(milliseconds) }
    static func reset() { durations = [] }
    static var latest: Double? { durations.last }
}
''')
print(args.output)
