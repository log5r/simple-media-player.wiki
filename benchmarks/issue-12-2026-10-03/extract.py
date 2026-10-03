from pathlib import Path
import hashlib, json, subprocess, sys

repo = Path(sys.argv[1]).resolve()
output = Path(__file__).resolve().parent
baseline_ref = sys.argv[2] if len(sys.argv) > 2 else 'main'
baseline = subprocess.check_output(['git', 'rev-parse', baseline_ref], cwd=repo, text=True).strip()
origins = []

def source(path, revision=None):
    if revision:
        text = subprocess.check_output(['git', 'show', f'{revision}:{path}'], cwd=repo, text=True)
    else:
        text = (repo/path).read_text()
    origins.append({'path':path,'revision':revision or 'working tree','sha256':hashlib.sha256(text.encode()).hexdigest()})
    return text

def block(text, marker):
    start = text.index(marker)
    brace = text.index('{', start)
    depth = 1
    cursor = brace + 1
    while depth:
        if text[cursor] == '{': depth += 1
        if text[cursor] == '}': depth -= 1
        cursor += 1
    return text[start:cursor]

checker_path = 'SimpleMediaPlayer/Services/EmbeddedMetadataEditabilityChecker.swift'
checker = source(checker_path)
(output/'EmbeddedMetadataEditabilityChecker.swift').write_text(checker)
writers = ['ID3TagWriter', 'MP4MetadataWriter', 'AIFFMetadataWriter', 'AdditionalAudioMetadata']
parts = ['import Foundation\n']
for name in writers:
    text = source(f'SimpleMediaPlayer/Services/{name}.swift', baseline)
    marker = 'static func canWrite(to' if name == 'AdditionalAudioMetadata' else 'static func canWriteMetadata(to'
    func = block(text, marker)
    parts.append('nonisolated enum '+ name + ' {\n' + func + '\n}\n')
ogg = source('SimpleMediaPlayer/Services/OggMetadataWriter.swift', baseline)
parts.append('nonisolated enum OggMetadataWriter {\n' + '\n'.join(block(ogg,m) for m in [
    'private struct Page', 'static func canWriteMetadata(to', 'private static func readPage(',
    'private static func writeLittle32(', 'private static func checksum('
]) + '\n}\n')
for name, marker in [('MediaFileRewriter', 'static func read(from'), ('XiphMetadata', 'static func uint32(')]:
    text = source(f'SimpleMediaPlayer/Services/{name}.swift', baseline)
    parts.append('nonisolated enum ' + name + ' {\n' + block(text, marker) + '\n}\n')
parts.append('nonisolated enum MediaMetadataEditError: Error { case invalidAudioMetadata }\n')
(output/'PredicateExtracts.swift').write_text('\n'.join(parts))
library = source('SimpleMediaPlayer/Services/LibraryService.swift', baseline)
old_library = '@MainActor final class OldLibraryService {\n let directory: URL\n init(directory: URL) { self.directory = directory }\n func fallbackMediaURL(forFileName fileName: String) -> URL { directory.appendingPathComponent(fileName) }\n'
old_library += block(library, 'func resolvedURL(for item: MediaItem)') + '\n'
old_library += block(library, 'func canEditEmbeddedMetadata(for item: MediaItem)') + '\n}\n'
(output/'OldLibraryService.swift').write_text('import Foundation\n' + old_library)
view = source('SimpleMediaPlayer/Views/Top/MediaListView.swift', baseline)
line = next(line.strip() for line in view.splitlines() if 'editableItemIDs = Set(items.filter' in line)
(output/'OldLoopSource.txt').write_text(line+'\n')
fixtures = {}
for ext in ['flac', 'wav', 'ogg', 'opus']:
    path = f'SimpleMediaPlayerTests/Fixtures/tag-test.{ext}'
    fixtures[path] = {'bytes':(repo/path).stat().st_size,'sha256':hashlib.sha256((repo/path).read_bytes()).hexdigest()}
manifest = {'baseline_commit':baseline,'repo':str(repo),'origins':origins,'fixtures':fixtures,'extracts':{f.name:hashlib.sha256(f.read_bytes()).hexdigest() for f in output.glob('*.swift')}}
(output/'manifest.json').write_text(json.dumps(manifest, indent=2)+'\n')
print(json.dumps({'baseline_commit':baseline,'output':str(output)}))
