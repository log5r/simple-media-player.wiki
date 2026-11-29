"""Measure the target tone envelope and onset transients in probe WAV files."""
import json
from pathlib import Path
import subprocess
import sys

import numpy as np


def read_clip(path, frames):
    data = subprocess.check_output([
        "ffmpeg", "-v", "error", "-i", str(path), "-f", "f32le", "-acodec", "pcm_f32le", "-"
    ])
    clip = np.frombuffer(data, dtype="<f4").reshape(-1, 2)
    if len(clip) != frames or not np.isfinite(clip).all():
        raise ValueError(f"Invalid recording: {path}")
    return clip


def measure(path, reference):
    metadata = json.loads(path.with_suffix(".json").read_text())
    rate = metadata["sampleRate"]
    clip = read_clip(path, metadata["frames"])
    switch = next(event["timeSeconds"] for event in metadata["events"] if event["event"] == "switch")
    play = next(event["timeSeconds"] for event in metadata["events"] if event["event"] == "play")
    steady_clip = clip[round((switch + 2) * rate):round((switch + 3.5) * rate)]
    fft = abs(np.fft.rfft(steady_clip, axis=0))
    steady_peak = fft.max(axis=0)
    peak_hz = np.argmax(fft, axis=0) * rate / len(steady_clip)
    result = {
        "steadyDominantFrequencyHz": [round(float(hz), 1) if peak > 0 else None
                                      for hz, peak in zip(peak_hz, steady_peak)],
        "steadyRMS": [float(rms) for rms in np.sqrt(np.mean(steady_clip ** 2, axis=0))],
        "sampleRate": rate,
        "capturedBuffers": metadata["capturedBuffers"],
        "events": metadata["events"],
    }
    if metadata["skippedBuffers"]:
        raise ValueError(f"Missing samples in {path}")
    if abs(peak_hz[0] - 970) > 5:
        result["targetToneMissingInLeftChannel"] = True
        return result

    spacing = round(rate / 1000)
    windows = np.lib.stride_tricks.sliding_window_view(clip[:, 0], round(rate / 100))[::spacing]
    window = np.hanning(windows.shape[1])
    tone = np.exp(-2j * np.pi * 970 * np.arange(len(window)) / rate)
    amplitudes = 2 * abs(windows @ (window * tone)) / window.sum()
    times = (np.arange(len(amplitudes)) * spacing + len(window) / 2) / rate
    steady = np.median(amplitudes[(switch + 2 < times) & (times < switch + 3.5)])
    audible = np.flatnonzero((times > play - 0.01) & (amplitudes > 0.2 * steady))
    if not np.isfinite(steady) or steady < 1e-4 or not len(audible):
        raise ValueError(f"Missing target tone or samples in {path}")
    onset = times[audible[0]]
    elapsed = times - onset
    decibels = 20 * np.log10(np.maximum(amplitudes, 1e-10))
    early_level = float(np.median(decibels[(0.12 < elapsed) & (elapsed < 0.35)]))
    steady_level = float(20 * np.log10(steady))
    result.update({
        "onsetFromSwitchMs": round(1000 * (onset - switch), 1),
        "earlyLevelDbFS": round(early_level, 3),
        "steadyLevelDbFS": round(steady_level, 3),
        "gainChangeDb": round(steady_level - early_level, 3),
    })

    if abs(steady_level - early_level) > 0.5:
        progress = (decibels - early_level) / (steady_level - early_level)
        start = np.flatnonzero((elapsed > 0.35) & (progress > 0.1))[0]
        stop = np.flatnonzero((np.arange(len(progress)) >= start) & (progress > 0.9))[0]
        result["gainRampMsAfterOnset"] = [round(1000 * elapsed[index], 1) for index in (start, stop)]

    # The source tones are below 1.4 kHz. Measure peak energy above ~5 kHz in the
    # 200 ms around onset to screen for a sample discontinuity in the recording.
    taps = np.arange(-48, 49)
    low_pass = 2 * 5000 / rate * np.sinc(2 * 5000 / rate * taps) * np.hanning(len(taps))
    high_pass = -low_pass / low_pass.sum()
    high_pass[len(taps) // 2] += 1
    start, stop = (round((onset + offset) * rate) for offset in (-0.10, 0.10))
    onset_peak = max(np.max(abs(np.convolve(samples, high_pass, mode="same")[start:stop])) for samples in clip.T)
    result["onsetHighPassPeakDbFS"] = round(float(20 * np.log10(max(onset_peak, 1e-10))), 1)

    if reference is not None and "earlyLevelDbFS" in reference:
        result["earlyGainVersusOffDb"] = round(early_level - reference["earlyLevelDbFS"], 3)
        result["steadyGainVersusOffDb"] = round(steady_level - reference["steadyLevelDbFS"], 3)
    return result


def main(root):
    results = {}
    for take in sorted(root.iterdir()):
        if not (take / "wav-off.wav").is_file():
            continue
        take_results = results[take.name] = {}
        for extension in ("wav", "wv"):
            reference = None
            for mode in ("off", "cold", "warm"):
                key = f"{extension}-{mode}"
                result = take_results[key] = measure(take / f"{key}.wav", reference)
                if mode == "off":
                    reference = result
    print(json.dumps(results, indent=2))


if __name__ == "__main__":
    main(Path(sys.argv[1]))
