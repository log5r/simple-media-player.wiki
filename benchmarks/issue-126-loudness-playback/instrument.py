"""Apply temporary recording hooks to a disposable macOS source snapshot."""
import argparse
from pathlib import Path


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("snapshot", type=Path)
    parser.add_argument("variant", choices=("before", "after"))
    args = parser.parse_args()
    app = args.snapshot / "SimpleMediaPlayer"
    services = app / "Services"
    probe = app / "Issue126Probe.swift"
    if probe.exists():
        raise SystemExit(f"Already instrumented: {probe}")
    changes = {}

    def replace(path, old, new):
        source = changes[path] if path in changes else path.read_text()
        if source.count(old) != 1:
            raise SystemExit(f"Could not locate unique {old!r} in {path}")
        changes[path] = source.replace(old, new)

    replace(app / "SimpleMediaPlayerApp.swift", "@main\nstruct SimpleMediaPlayerApp:", "struct SimpleMediaPlayerApp:")
    if args.variant == "before":
        service = services / "AudioEngineService.swift"
        replace(service, "buffer, _ in\n            guard let self else { return }\n            let clock",
                "buffer, when in\n            Issue126Recorder.shared.capture(buffer, when: when)\n"
                "            guard let self else { return }\n            let clock")
        replace(service, "                playerNode.play()", "                playerNode.play()\n"
                "                Issue126Recorder.shared.markPlay()")
        replace(services / "AudioLoudnessNormalizer.swift", '"audioLoudnessNormalizationCache.v1"',
                '"issue126ScratchAudioLoudnessNormalizationCache"')
    else:
        service = services / "AudioEngineService+Processing.swift"
        replace(service, "buffer, when in\n            guard let self else { return }\n            let clock",
                "buffer, when in\n            Issue126Recorder.shared.capture(buffer, when: when)\n"
                "            guard let self else { return }\n            let clock")
        replace(services / "AudioEngineService+Playback.swift", "            try playerNode.playAudio()",
                "            try playerNode.playAudio()\n            Issue126Recorder.shared.markPlay()")
        loudness = services / "AudioLoudnessCache.swift"
        replace(loudness, '"audioLoudnessNormalizationCache.v1"', '"issue126ScratchAudioLoudnessNormalizationCache"')
        old_root = "static let defaultDirectory: URL? = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?"
        replace(loudness, old_root, "static let defaultDirectory: URL? = (Issue126Files.cacheRoot\n"
                "        ?? FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first)?")

    entry = "func applyLoudnessGain(_ decibels: Float) {"
    replace(service, entry, f"{entry}\n        Issue126Recorder.shared.markGain(decibels)")
    cache = services / "ExtendedAudioSource.swift"
    replace(cache, "    private static func cacheDirectory() throws -> URL {",
            "    private static func cacheDirectory() throws -> URL {\n"
            "        if let root = Issue126Files.cacheRoot {\n"
            "            let directory = root.appendingPathComponent(\"CompatibleAudio\", isDirectory: true)\n"
            "            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)\n"
            "            return directory\n"
            "        }")

    for path, content in changes.items():
        path.write_text(content)
    probe.write_text(Path(__file__).with_name(probe.name).read_text())
    print(f"Instrumented {args.variant} snapshot at {args.snapshot}")


if __name__ == "__main__":
    main()
