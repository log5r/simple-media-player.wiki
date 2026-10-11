from pathlib import Path
import shlex
import subprocess
import sys
import os

root = Path(os.environ['SMP_REPO']).resolve()
out = Path(os.environ['SMP_WORK']).resolve()
out.mkdir(parents=True, exist_ok=True)
dd = Path(os.environ.get('SMP_DERIVED_DATA', str(root / '.build/Issue75DerivedData')))
revision = sys.argv[1]
sources = out / ('sources-' + revision)
sources.mkdir(exist_ok=True)
service = (subprocess.check_output(['git', 'show', os.environ.get('SMP_BEFORE_REVISION', '88f559c81a294505c6a5663beb551ad3a3ab58a1') + ':SimpleMediaPlayer/Services/AudioEngineService.swift'], cwd=root, text=True)
           if revision == 'before' else (root/'SimpleMediaPlayer/Services/AudioEngineService.swift').read_text())
service = service.replace('func load(url: URL) {', 'func load(url: URL) {\n        Issue75Probe.mark("load")', 1)
service = service.replace('private func prepareAudio(url: URL, generation: Int, requestID: UUID) {',
                          'private func prepareAudio(url: URL, generation: Int, requestID: UUID) {\n        Issue75Probe.mark("prepare")', 1)
service = service.replace('self.acceptPreparedAudio(file,', 'Issue75Probe.mark("prepared")\n                    self.acceptPreparedAudio(file,', 1)
service = service.replace('try engine.start()', 'Issue75Probe.mark("engineStart")\n                try engine.start()\n                Issue75Probe.mark("engineStarted")', 1)
service = service.replace('playerNode.play()', 'playerNode.play()\n                Issue75Probe.mark("played")', 1)
service = service.replace('self.engine.pause()', 'self.engine.pause()\n                Issue75Probe.mark("paused")', 1)
service = service.replace('let clock = self.advanceDisplayClock', 'Issue75Probe.capture(buffer)\n            let clock = self.advanceDisplayClock', 1)
(sources/'AudioEngineService.swift').write_text(service)
paths = [
    'Services/AudioEngineIdleSuspension.swift', 'Services/AudioLoudnessCache.swift',
    'Services/AudioLoudnessNormalizer.swift', 'Services/AudioLoudnessNormalization.swift',
    'Services/BlockingWorkExecutor.swift', 'Services/ExtendedAudioCache.swift',
    'Services/ExtendedAudioSource.swift', 'Services/FileAttributeCacheKey.swift',
    'Services/SpectrumAnalyzer.swift', 'Services/SpectrumFFT.swift', 'Services/SpectrumSmoothing.swift',
    'Services/VideoSpectrumAccumulator.swift', 'Services/VideoAudioSampleRing.swift', 'Services/AudioFrameData.swift',
    'Models/EqualizerSettings.swift', 'Models/MediaFormatInfo.swift', 'Services/MusicAnalysisService.swift', 'Services/MusicAnalysisCache.swift', 'Models/MusicAnalysis.swift'
]
for path in paths:
    text = (root/'SimpleMediaPlayer'/path).read_text()
    if path.endswith('MusicAnalysisService.swift') and revision == 'preferred':
        original = 'let result = try await analyze(url) { [weak self] partial in\n                    await self?.accept(partial, generation: generation, status: .analyzing)\n                }'
        replacement = 'let result = try await withTaskExecutorPreference(BlockingWorkExecutor.shared) {\n                    try await analyze(url) { [weak self] partial in\n                        await self?.accept(partial, generation: generation, status: .analyzing)\n                    }\n                }'
        assert text.count(original) == 1
        text = text.replace(original, replacement)
    if path.endswith('AudioLoudnessCache.swift'):
        original = 'static let defaultDirectory: URL? = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?\n        .appendingPathComponent("SimpleMediaPlayer/Loudness", isDirectory: true)'
        assert original in text
        text = text.replace(original, 'static let defaultDirectory: URL? = URL(fileURLWithPath: ProcessInfo.processInfo.environment["SMP_INTEGRATED_GAINS"]!, isDirectory: true)')
    if path.endswith('ExtendedAudioSource.swift'):
        original = '''let directory = try FileManager.default.url(
            for: .cachesDirectory, in: .userDomainMask, appropriateFor: nil, create: true
        ).appendingPathComponent("CompatibleAudio", isDirectory: true)'''
        assert original in text
        text = text.replace(original, 'let directory = URL(fileURLWithPath: ProcessInfo.processInfo.environment["SMP_PCM_CACHE"]!, isDirectory: true)')
    (sources/Path(path).name).write_text(text)
vm = (root/'SimpleMediaPlayer/ViewModels/PlayerViewModel.swift').read_text()
protocol = vm[vm.index('@MainActor\nprotocol AudioPlaybackControlling'):vm.index('@MainActor\nprotocol VideoPlaybackControlling')]
settings = (root/'SimpleMediaPlayer/Settings/AppSettings.swift').read_text()
visualizer = settings[settings.index('enum VisualizerResponseMode:'):settings.index('enum LEDGlassStyle:')]
(sources/'HarnessSupport.swift').write_text('import AVFoundation\nimport Foundation\nnonisolated enum L10n { static func string(_ key: String) -> String { key } }\nnonisolated enum AppSettingsKey { static let equalizerSettings = \"equalizerSettings\" }\n' + protocol + visualizer)
objects = [p for p in (dd/'Build/Products/Release').glob('*.o')]
ffmpeg = dd/'Build/Intermediates.noindex/SimpleMediaPlayer.build/Release/SimpleMediaPlayer.build/Objects-normal/arm64/FFmpegAudioBridge.o'
objects.append(ffmpeg)
command = ['xcrun', 'swiftc', '-O', '-g', '-swift-version', '6', '-parse-as-library',
           '-default-isolation=MainActor', '-enable-upcoming-feature', 'MemberImportVisibility', '-enable-upcoming-feature', 'InferIsolatedConformances', '-enable-upcoming-feature', 'NonisolatedNonsendingByDefault', '-module-cache-path', str(out/'module-cache'), '-I', str(dd/'Build/Products/Release'),
           '-F', str(dd/'Build/Products/Release'), '-F', str(dd/'Build/Products/Release/PackageFrameworks'),
           '-import-objc-header', str(root/'SimpleMediaPlayer/Services/FFmpegAudioBridge.h'),
           '-Xcc', '-fmodule-map-file='+str(dd/'Build/Intermediates.noindex/GeneratedModuleMaps/CSFBAudioEngine.modulemap')]
response = next((dd/'Build/Intermediates.noindex/SFBAudioEngine.build/Release/CSFBAudioEngine-t.build/Objects-normal/arm64').glob('*-common-args.resp'))
for arg in shlex.split(response.read_text()):
    if arg.startswith('-I'): command += ['-Xcc', arg]
    if arg.startswith('-fmodule-map-file='): command += ['-Xcc', arg]
command += [str(out/'Issue76Integrated.swift'), *map(str, sources.glob('*.swift')), *map(str, objects)]
frameworks = ['AudioToolbox','CoreMedia','CoreVideo','VideoToolbox','Accelerate','AVFAudio','Foundation','ImageIO','UniformTypeIdentifiers','CoreAudio',
              'wavpack','ogg','FLAC','opus','vorbis','lame','mpc','mpg123','sndfile','tta-cpp',
              'AetherLibavcodec','AetherLibavformat','AetherLibavutil','AetherLibswresample','AetherLibswscale','AetherLibavfilter','AetherLibdav1d','AetherLibzimg','AetherLibzvbi']
for framework in frameworks: command += ['-framework', framework]
command += ['-lc++','-lz','-lbz2','-liconv','-Xlinker','-rpath','-Xlinker',str(dd/'Build/Products/Release'), '-Xlinker','-fprofile-instr-generate',
            '-o', str(out/('service-probe-'+revision))]
# The package objects contain profiling counters and require clang's runtime.
runtime = Path(subprocess.check_output(['xcrun','--find','clang'], text=True).strip()).parent.parent/'lib/clang/21/lib/darwin/libclang_rt.profile_osx.a'
if runtime.exists(): command.remove('-fprofile-instr-generate'); command.pop(command.index('-o')-1); command.insert(command.index('-o'),str(runtime))
(out/('service-probe-'+revision+'-command.txt')).write_text(shlex.join(command)+'\n')
subprocess.run(command, check=True)
