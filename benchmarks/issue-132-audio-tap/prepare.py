"""Extract each version's actual callback, clock and analyzer sources from the project."""
import argparse
from pathlib import Path
import subprocess

parser = argparse.ArgumentParser()
parser.add_argument("repository", type=Path)
parser.add_argument("revision", help="Git revision or WORKTREE")
parser.add_argument("directory", type=Path)
args = parser.parse_args()
source_root = Path("SimpleMediaPlayer/Services")
here = Path(__file__).resolve().parent
args.directory.mkdir(parents=True, exist_ok=False)

def source(filename):
    relative = source_root / filename
    if args.revision == "WORKTREE":
        return (args.repository / relative).read_text()
    return subprocess.check_output(["git", "-C", str(args.repository), "show",
                                    f"{args.revision}:{relative}"], text=True)

processing = source("AudioEngineService+Processing.swift")
methods = processing[processing.index("    func installTap() throws {"):
                     processing.index("\n}\n\nprivate extension EqualizerReverbPreset")]
needle = "            guard let self else { return }"
assert methods.count(needle) == 1
methods = methods.replace(needle, "            begin_probe(UInt32(buffer.frameLength))\n"
                          "            defer { finish_probe() }\n" + needle)
(args.directory / "Clock.swift").write_text((here / "Clock.swift.in").read_text().replace("__METHODS__", methods))
files = ["AudioFrameData", "SpectrumAnalyzer", "SpectrumFFT", "SpectrumSmoothing", "VideoAudioSampleRing",
         "VideoSpectrumAccumulator", "AudioTapSamples" if "AudioTapSamples(" in methods else "SpectrumAnalyzer+Samples"]
for name in files:
    filename = name + ".swift"
    (args.directory / filename).write_text(source(filename))
