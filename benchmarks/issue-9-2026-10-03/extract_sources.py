#!/usr/bin/env python3
"""Extract the list benchmark's real source; omit app/UI dependencies only.

Usage: python3 extract_sources.py /path/to/simple-media-player OUTPUT_DIR [--ref COMMIT] [--before]
"""
import argparse
from pathlib import Path
import re
import subprocess

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('repository', type=Path)
parser.add_argument('output', type=Path)
parser.add_argument('--ref', help='Read a Git ref instead of the working tree.')
parser.add_argument('--before', action='store_true', help='Extract the original filter/sort only.')
args = parser.parse_args()


def read(path: str) -> str:
    if args.ref:
        return subprocess.check_output(['git', '-C', str(args.repository), 'show', f'{args.ref}:{path}'], text=True)
    return (args.repository / path).read_text()


model = read('SimpleMediaPlayer/Models/MediaItem.swift')
search = read('SimpleMediaPlayer/Models/LibrarySearchFilter.swift')
main = read('SimpleMediaPlayer/Views/Top/MainView.swift')
stubs = Path(__file__).with_name('Stubs.swift').read_text()
start_declaration = 'LibrarySortField' if args.before else 'LibrarySection'
match = re.search(rf'(?:nonisolated )?enum {start_declaration}:', main)
if not match:
    raise SystemExit(f'{start_declaration} declaration not found; review the extraction boundaries.')
parts = ['import SwiftUI\n', model, search, stubs, main[match.start():]]
if not args.before:
    playlist = read('SimpleMediaPlayer/Views/Top/PlayerLibraryView.swift')
    parts.append(playlist[playlist.index('extension Playlist {'):])
args.output.mkdir(parents=True, exist_ok=True)
(args.output / 'Models.swift').write_text('\n'.join(parts))
if not args.before:
    for name in ['LibraryListSnapshot.swift', 'LibraryListProjection.swift']:
        (args.output / name).write_text(read(f'SimpleMediaPlayer/Models/{name}'))
print(args.output)
