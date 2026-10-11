from pathlib import Path
import os, subprocess, uuid
root=Path(os.environ['SMP_REPO']).resolve()
out=Path(os.environ['SMP_WORK']).resolve()
out.mkdir(parents=True,exist_ok=True)
old=subprocess.check_output(['git','show','6889bd1:SimpleMediaPlayer/Services/AudioLoudnessNormalizer.swift'],cwd=root,text=True)
(out/'LegacyAudioLoudnessNormalizer.swift').write_text(old)
subprocess.run(['xcrun','swiftc','-O','-swift-version','6','-parse-as-library','-o',str(out/'legacy-seed'),str(out/'LegacySeed.swift'),str(out/'LegacyAudioLoudnessNormalizer.swift')],check=True)
cache=(root/'SimpleMediaPlayer/Services/AudioLoudnessCache.swift').read_text()
original='static let defaultDirectory: URL? = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?\n        .appendingPathComponent("SimpleMediaPlayer/Loudness", isDirectory: true)'
assert cache.count(original)==1
cache=cache.replace(original,'static let defaultDirectory: URL? = URL(fileURLWithPath: ProcessInfo.processInfo.environment["SMP_LEGACY_CACHE"]!, isDirectory: true)')
(out/'AudioLoudnessCacheIsolatedStartup.swift').write_text(cache)
name='SimpleMediaPlayerIssue66StartupProbe-'+str(uuid.uuid4())
command=['xcrun','swiftc','-O','-g','-swift-version','6','-default-isolation=MainActor','-enable-upcoming-feature','MemberImportVisibility','-enable-upcoming-feature','InferIsolatedConformances','-enable-upcoming-feature','NonisolatedNonsendingByDefault','-parse-as-library','-module-cache-path',str(out/'module-cache'),'-o',str(out/name),str(out/'LegacyStartupVerify.swift'),str(out/'WAVSource.swift'),str(out/'AudioLoudnessCacheIsolatedStartup.swift'),str(root/'SimpleMediaPlayer/Services/AudioLoudnessNormalizer.swift'),str(root/'SimpleMediaPlayer/Services/FileAttributeCacheKey.swift')]
subprocess.run(command,check=True)
media=out/'legacy-256'
env=os.environ.copy();env['SMP_LEGACY_CACHE']=str(out/'legacy-cache')
subprocess.run([str(out/'legacy-seed'),str(media),name],check=True)
subprocess.run([str(out/name),str(media),name],env=env,check=True)
