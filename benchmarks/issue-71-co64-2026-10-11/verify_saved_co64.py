from pathlib import Path
import json, subprocess, sys
root = Path(sys.argv[1] if len(sys.argv) > 1 else '/private/tmp/smp-issues-71')
ffmpeg = sys.argv[2] if len(sys.argv) > 2 else '/opt/homebrew/bin/ffmpeg'
ffprobe = sys.argv[3] if len(sys.argv) > 3 else '/opt/homebrew/bin/ffprobe'
media = root / 'media/saved-real-co64.m4v'
results = root / 'results'
commands = []
def run(command, output, log):
    commands.append(command)
    with (results / output).open('w') as out, (results / log).open('w') as err:
        subprocess.run(command, stdout=out, stderr=err, check=True)
    assert not (results / log).read_text().strip(), log
run([ffprobe, '-v', 'error', '-show_format', '-show_streams', '-of', 'json', str(media)], 'ffprobe-after.json', 'ffprobe-after.log')
run([sys.executable, str(Path(__file__).parent / 'inspect_mp4.py'), str(media)], 'layout-save-after.json', 'layout-save-after.log')
run([ffmpeg, '-v', 'error', '-i', str(media), '-map', '0:v', '-map', '0:a', '-f', 'streamhash', '-hash', 'sha256', '-'], 'decoded-streamhash-after.txt', 'decode-after.log')
run([ffmpeg, '-v', 'error', '-i', str(media), '-map', '0:v', '-map', '0:a', '-c', 'copy', '-f', 'streamhash', '-hash', 'sha256', '-'], 'packet-streamhash-after.txt', 'packet-hash-after.log')
for name in ['decoded-streamhash', 'packet-streamhash']:
    assert (results / f'{name}-before.txt').read_bytes() == (results / f'{name}-after.txt').read_bytes(), name
before = json.loads((results / 'layout-save-before.json').read_text())
after = json.loads((results / 'layout-save-after.json').read_text())
assert before['inode'] == after['inode']
assert before['chunkOffsets'] == after['chunkOffsets']
assert any(x['offsetsBeyondUInt32'] > 0 for x in after['chunkOffsets'])
for kind in ['ftyp', 'mdat']:
    assert [x for x in before['topLevel'] if x['type'] == kind] == [x for x in after['topLevel'] if x['type'] == kind], kind
bmoov = next(x for x in before['topLevel'] if x['type'] == 'moov')
amoov = next(x for x in after['topLevel'] if x['type'] == 'moov')
assert bmoov['offset'] == amoov['offset']
probeBefore = json.loads((results / 'ffprobe-before.json').read_text())
probeAfter = json.loads((results / 'ffprobe-after.json').read_text())
assert probeBefore['format']['duration'] == probeAfter['format']['duration']
for key in ['artist', 'album', 'comment']:
    assert probeBefore['format']['tags'][key] == probeAfter['format']['tags'][key], key
assert probeAfter['format']['tags']['title'] == 'Changed co64 title through LibraryService 2026-10-11'
assert not list(media.parent.glob('.*metadata*'))
(results / 'verify-commands.json').write_text(json.dumps(commands, indent=2))
summary = {'decodedStreamHashMatches': True, 'packetStreamHashMatches': True, 'allDecodeLogsEmpty': True,
           'allCo64TablesMatch': True, 'unchangedFtypMdat': True, 'beforeMoov': bmoov, 'afterMoov': amoov,
           'sizeChange': after['fileSize'] - before['fileSize'], 'unchangedDuration': probeAfter['format']['duration'],
           'unchangedArtistAlbumComment': True}
(results / 'verify-summary.json').write_text(json.dumps(summary, indent=2))
print(json.dumps(summary, indent=2))
