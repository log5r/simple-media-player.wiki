import AVFoundation
import Foundation
import os

nonisolated enum Issue75Probe {
    struct State {
        var marks: [String: ContinuousClock.Instant] = [:]
        var outputPeaks: [Float] = []
    }
    static let lock = OSAllocatedUnfairLock(initialState: State())
    static func mark(_ name: String) { lock.withLock { $0.marks[name] = .now } }
    static func capture(_ buffer: AVAudioPCMBuffer) {
        guard let channels = buffer.floatChannelData else { return }
        var peak: Float = 0
        for channel in 0..<Int(buffer.format.channelCount) {
            for frame in 0..<Int(buffer.frameLength) { peak = max(peak, abs(channels[channel][frame])) }
        }
        let measuredPeak = peak
        lock.withLock { $0.outputPeaks.append(measuredPeak) }
    }
    static func reset() { lock.withLock { $0 = State() } }
    static func resetOutput() { lock.withLock { $0.outputPeaks = [] } }
    static func snapshot() -> State { lock.withLock { $0 } }
}

nonisolated final class Measurements: @unchecked Sendable {
    private let lock = NSLock()
    private var running = true
    private var phases: [[String: String]] = []
    private var samples: [[String: String]] = []
    let started = ContinuousClock.now
    let signposter = OSSignposter(subsystem: "SimpleMediaPlayer.Issue76", category: .pointsOfInterest)

    func elapsed(_ instant: ContinuousClock.Instant = .now) -> Double {
        let value = started.duration(to: instant).components
        return Double(value.seconds) * 1_000 + Double(value.attoseconds) / 1e15
    }

    func phase(_ name: String, edge: String) {
        let label = String(cString: __dispatch_queue_get_label(nil))
        lock.withLock { phases.append(["phase": name, "edge": edge, "atMs": "\(elapsed())", "queue": label]) }
        print("\(name) \(edge) at \(elapsed()) ms on \(label)")
    }

    func startProbes() {
        for (priority, name) in [(TaskPriority.utility, "utility"), (.userInitiated, "userInitiated")] {
            Thread.detachNewThread { [self] in
                while lock.withLock({ running }) {
                    let at = ContinuousClock.now
                    let semaphore = DispatchSemaphore(value: 0)
                    Task.detached(priority: priority) { [self] in
                        lock.withLock {
                            samples.append(["priority": name, "atMs": "\(elapsed(at))", "latencyMs": "\(elapsed() - elapsed(at))"])
                        }
                        semaphore.signal()
                    }
                    _ = semaphore.wait(timeout: .now() + 30)
                    usleep(10_000)
                }
            }
        }
    }

    func save(_ path: String) throws {
        let output = lock.withLock {
            running = false
            return ["phases": phases, "samples": samples]
        }
        try JSONSerialization.data(withJSONObject: output, options: [.prettyPrinted, .sortedKeys])
            .write(to: URL(fileURLWithPath: path))
    }
}


@main struct IntegratedProbe {
 @MainActor static func main() async throws {
  let root=URL(fileURLWithPath: ProcessInfo.processInfo.environment["SMP_MEDIA"]!)
  let target=root.appendingPathComponent("track.wv")
  let control=CommandLine.arguments.count>2 && CommandLine.arguments[2]=="control"
  let engine=AudioEngineService(analyzer:SpectrumAnalyzer())
  engine.setVolume(0.15)
  engine.setVolumeNormalizationEnabled(true)
  defer { engine.suspend() }
  Issue75Probe.reset()
  engine.load(url:root.appendingPathComponent("prev.m4a"));engine.play()
  while Issue75Probe.snapshot().marks["played"]==nil {try await Task.sleep(for:.milliseconds(2))}
  try await Task.sleep(for:.milliseconds(1500))
  ExtendedAudioSource.removeCache(for:target)
  let gains=AudioLoudnessCache.defaultDirectory!
  try? FileManager.default.removeItem(at:gains)
  let measurements=Measurements();measurements.startProbes()
  let service=MusicAnalysisService(cacheDirectory:nil)
  let controller=MusicAnalysisController(analyzeWithProgress:{url,progress in try await service.analyze(url:url,onProgress:progress)})
  measurements.phase("cold WV play+normalization+analysis",edge:"begin")
  Issue75Probe.reset()
  let task=control ? nil : controller.load(url:target)
  engine.load(url:target);engine.play()
  if let task {
   while controller.status == .analyzing {try await Task.sleep(for:.milliseconds(10))}
   await task.value
  } else {try await Task.sleep(for:.seconds(12))}
  measurements.phase("cold WV play+normalization+analysis",edge:"end")
  print("Controller status \(controller.status), result \(controller.result != nil), pace \(controller.paceLevels.count), tempo \(controller.tempoByBeat.count)")
  print("played \(Issue75Probe.snapshot().marks["played"] != nil)")
  try measurements.save(CommandLine.arguments[1])
 }
}
