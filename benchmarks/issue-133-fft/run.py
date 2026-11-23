#!/usr/bin/env python3
"""Compile and measure the two FFT implementations using the same production analyzer."""

import argparse
import csv
from pathlib import Path
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
BASELINE = "db5f58eb5bde514238bbc42a53fec2846e38fb88"
SERVICES = (
    "AudioFrameData", "AudioTapSamples", "SpectrumAnalyzer", "SpectrumSmoothing",
    "VideoAudioSampleRing", "VideoSpectrumAccumulator",
)


def read_source(repo, revision, path):
    if revision == "WORKTREE":
        return (repo / path).read_text()
    return subprocess.check_output(
        ["git", "-C", str(repo), "show", f"{revision}:{path}"], text=True,
    )


def add_measurement(source):
    start = "        let newL = fft.bandLevels"
    end = "        let rms = (left:"
    if source.count(start) != 1 or source.count(end) != 1:
        raise ValueError("Check the measurement boundaries in SpectrumAnalyzer.processChunk.")
    return source.replace(start, "        let measuring = currentTime >= 1\n"
                          "        if measuring { bench_fft_begin() }\n" + start).replace(
                              end, "        if measuring { bench_fft_end() }\n" + end)


def prepare(repo, baseline, variant, work):
    for name in SERVICES:
        source = read_source(repo, baseline, f"SimpleMediaPlayer/Services/{name}.swift")
        if name == "SpectrumAnalyzer":
            source = add_measurement(source)
        (work / f"{name}.swift").write_text(source)

    # Omit the user-facing label, which needs the app's localization service.
    settings = read_source(repo, baseline, "SimpleMediaPlayer/Settings/AppSettings.swift")
    mode = settings.split("enum VisualizerResponseMode:", 1)[1].split("\nenum ", 1)[0]
    declaration = mode.split("    var label:", 1)[0]
    rate = mode.split("    nonisolated var framesPerSecond:", 1)[1]
    (work / "Mode.swift").write_text("enum VisualizerResponseMode:" + declaration
                                    + "    nonisolated var framesPerSecond:" + rate)
    sources = sorted(work.glob("*.swift"))
    meter = work / "meter.o"
    subprocess.run(["xcrun", "clang", "-O2", "-c", HERE / "bench.c", "-o", meter], check=True)
    for binary, ref in [("before", baseline), ("after", variant)]:
        fft = work / binary / "SpectrumFFT.swift"
        fft.parent.mkdir()
        fft.write_text(read_source(repo, ref, "SimpleMediaPlayer/Services/SpectrumFFT.swift"))
        subprocess.run([
            "xcrun", "swiftc", "-O", "-whole-module-optimization", "-swift-version", "6",
            "-target", "arm64-apple-macos27.0", "-module-cache-path", work / "module-cache",
            "-import-objc-header", HERE / "bench.h", *sources, HERE / "Runner.swift", fft, meter,
            "-o", work / f"run-{binary}",
        ], check=True)


def measure(work, seconds, repeats):
    writer = csv.writer(sys.stdout, delimiter="\t", lineterminator="\n")
    writer.writerow(("trial", "measurement", "version", "mode", "seconds", "published_frames",
                     "fft_pairs", "allocations", "requested_bytes", "fft_thread_cpu_ns",
                     "process_cpu_ns", "output_hash"))
    for trial, kind in enumerate(["alloc"] + ["cpu"] * repeats):
        for index, (mode, fps) in enumerate([("slow", 10), ("normal", 30), ("fast", 60)]):
            versions = ["before", "after"]
            if (trial + index) % 2:
                versions.reverse()
            for version in versions:
                row = subprocess.check_output(
                    [work / f"run-{version}", mode, kind, str(seconds)], text=True,
                ).split()
                writer.writerow((trial, kind, version, *row))
                sys.stdout.flush()
                if int(row[2]) != seconds * fps or int(row[3]) != int(row[2]):
                    raise RuntimeError(f"Frame deadline missed: {row}. Repeat when the machine is idle.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("repo", type=Path)
    parser.add_argument("revised", nargs="?", default="5847961ba8607c8d5e48b31dbe2eff1ff43bd941",
                        help="revised Git commit, or WORKTREE for a local edit")
    parser.add_argument("--baseline", default=BASELINE)
    parser.add_argument("--seconds", type=int, default=3)
    parser.add_argument("--cpu-runs", type=int, default=3)
    args = parser.parse_args()
    if args.seconds < 1 or args.cpu_runs < 0:
        parser.error("seconds must be positive and cpu-runs nonnegative")
    with tempfile.TemporaryDirectory(prefix="issue-133-fft-") as directory:
        work = Path(directory)
        prepare(args.repo.resolve(), args.baseline, args.revised, work)
        measure(work, args.seconds, args.cpu_runs)


if __name__ == "__main__":
    main()
