# Spectrum audio tap timing on Apple silicon

From this directory, pass a checkout of simple-media-player and two versions. The baseline was eadc1cf and the repaired revision was 1b481d4. Leave the two build directories absent before the first run.

```sh
python3 prepare.py /path/to/simple-media-player eadc1cf before
python3 prepare.py /path/to/simple-media-player 1b481d4 after
bash build.sh before mac
bash build.sh after mac
./before/mac > before-alloc.txt
./before/mac time > before-time.txt
./after/mac > after-alloc.txt
./after/mac time > after-time.txt
python3 report.py before-alloc.txt after-alloc.txt before-time.txt after-time.txt
```

For Simulator, use `bash build.sh before sim` and `bash build.sh after sim`. With a booted iOS 27 device, replace each invocation of `./before/mac` with `xcrun simctl spawn DEVICE_ID "$PWD/before/sim"` and likewise for after.

The harness loops one second of 48 kHz noninterleaved Float32 stereo (220 Hz left, 880 Hz right), plays it through a real-time AVAudioEngine mixer tap and mutes a downstream mixer. It measures the actual installed callback body including the playback clock and generation check through synchronous return. The graph and surrounding service fields are confined to the harness. The analyzer, FFT, video dependencies, and two service methods are taken from the target revision. Sources are built with Swift 6, whole module optimization and -O. The visualizer is normal/30 Hz, 16 bands. Each of six runs (two versions × three devices) uses the same output route. Each run for a version and device has two separate processes.

Allocation runs attach a development-only `malloc_logger`, counting successful allocate events inside the callback on that thread. Events with requested allocation size from frameCount × 4 through frameCount × 4 + 128 bytes inclusive are counted separately (one Swift Float channel plus object header). The log has one row per callback: index, frame count, total allocated blocks, channel-sized blocks, elapsed nanoseconds. The init, FFT queue, and downstream UI are outside the measured callback. The independent `time` runs skip installation of the allocator hook and use mach_absolute_time to measure elapsed wall time. Ignore the first ten of the 100 records in each run. The p95 is the nearest rank on the remaining 90, not a hard deadline. The analyzer's emitted non-silent frames are also counted to detect accidentally measuring a disabled path. Simulator timing uses host hardware. Audio quality is not measured by this harness.

## Physical iPhone

For each revision, use a dedicated development-signed iOS 27 SwiftUI app and its own bundle ID. Add the sources from the prepared directory, `Mode.swift`, `probe.c`, and `Device/App.swift`. Set `probe.h` as the Swift bridging header. Use Swift 6 whole-module optimization. A generated UIApplicationSceneManifest and SwiftUI WindowGroup are required. Run each version with allocation logging (no launch arguments) and timing (`time` as a launch argument) on the same unlocked device. The app measures the same real-time graph, keeps the screen awake only during its run, exits after receiving 100 buffers, and saves either `Documents/alloc.txt` or `Documents/time.txt`. Collect each file before repeating that mode. The developer measurement hook uses a private debug allocator symbol and belongs only in the dedicated measurement app.

```sh
xcrun devicectl device copy from --device DEVICE_ID --domain-type appDataContainer --domain-identifier YOUR_BENCHMARK_BUNDLE_ID --source Documents/alloc.txt --destination measurement-alloc.txt
```
