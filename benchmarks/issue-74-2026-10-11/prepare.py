from pathlib import Path
import shutil,subprocess,sys
repo=Path(sys.argv[2] if len(sys.argv)>2 else '/Users/judau/dev/github/log5r/simple-media-player')
root=Path(sys.argv[1] if len(sys.argv)>1 else '/private/tmp/smp-issues-74')
baseline=sys.argv[3] if len(sys.argv)>3 else '88f559c81a294505c6a5663beb551ad3a3ab58a1'
(root/'results').mkdir(parents=True,exist_ok=True)
old=Path(__file__).with_name('Issue65BulkBenchmarkTests.swift')
harness='// swiftlint:disable function_body_length\n'+old.read_text().replace('Issue65','Issue74').replace('__ROOT__',str(root)).replace('issue 65','issue 74')
probe='''import Foundation
nonisolated enum Issue74Probe {
    private static let state = State()
    private final class State: @unchecked Sendable {
        let lock = NSLock()
        var counts: [String: Int] = [:]
    }
    static func hit(_ name: String) { state.lock.withLock { state.counts[name, default: 0] += 1 } }
    static func reset() { state.lock.withLock { state.counts = [:] } }
    static func snapshot() -> [String: Int] { state.lock.withLock { state.counts } }
}
'''
for version in ['before','after']:
 target=root/version
 if target.exists():shutil.rmtree(target)
 shutil.copytree(repo,target,ignore=shutil.ignore_patterns('.git','.build','tmp','*.xcresult','.DS_Store'))
 if version=='before':
  text=subprocess.check_output(['git','show',f'{baseline}:SimpleMediaPlayer/Services/LibraryService+StoredMetadata.swift'],cwd=repo,text=True)
  (target/'SimpleMediaPlayer/Services/LibraryService+StoredMetadata.swift').write_text(text)
 (target/'SimpleMediaPlayerTests/Issue74BulkBenchmarkTests.swift').write_text(harness.replace('__VERSION__',version))
 (target/'SimpleMediaPlayer/Services/Issue74Probe.swift').write_text(probe)
 def instrument(file,needle,name):
  path=target/'SimpleMediaPlayer/Services'/file
  text=path.read_text()
  assert needle in text,(file,needle)
  path.write_text(text.replace(needle,needle+'\n        Issue74Probe.hit("'+name+'")',1))
 instrument('LibraryService.swift','private func allMetadata(for asset: AVURLAsset) async -> [AVMetadataItem] {','allMetadata')
 instrument('ID3TagWriter.swift','from url: URL, textFields: Set<MediaMetadataEditField>? = nil\n    ) throws -> MediaMetadataEmbeddedValues? {','id3Reader')
 instrument('MP4TitleReader.swift','from url: URL, textFields: Set<MediaMetadataEditField>? = nil\n    ) throws -> MP4MetadataReadResult? {','mp4Reader')
 instrument('FLACMetadataWriter.swift','static func read(from url: URL, textFields: Set<MediaMetadataEditField>? = nil) throws -> AudioTagReadResult {','flacReader')
 if version=='after':
  instrument('LibraryService+StoredMetadata.swift','private static func commonValues(\n        from url: URL, fields: Set<MediaMetadataEditField>\n    ) async throws -> MediaMetadataEmbeddedValues {','commonMetadataFallback')
 # SwiftLint must not reject this temporary counting hook; product lint runs separately.
 project=target/'SimpleMediaPlayer.xcodeproj/project.pbxproj'
 text=project.read_text()
 # Build tool plugin checks occur before compile; the hooks leave current lint thresholds intact.
 (root/f'{version}-source-revision.txt').write_text(subprocess.check_output(['git','rev-parse','HEAD'],cwd=repo,text=True))
print('Prepared before/after snapshots')
