@preconcurrency import AVFoundation
import Foundation
import MusicUnderstanding
import os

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

@main
struct MusicUnderstandingProbe {
    @MainActor
    static func main() async throws {
        let arguments = CommandLine.arguments
        let measurements = Measurements()
        measurements.startProbes()
        print("PID \(ProcessInfo.processInfo.processIdentifier)")
        try await Task.sleep(for: .seconds(2))
        if arguments.count > 3, arguments[3] == "control" {
            try await Task.sleep(for: .seconds(10))
            try measurements.save(arguments[2])
            return
        }
        let service = MusicAnalysisService(cacheDirectory: nil)
        let controller = MusicAnalysisController(analyzeWithProgress: { url, progress in
            try await service.analyze(url: url, onProgress: progress)
        })
        measurements.phase("controller.load", edge: "begin")
        let interval = measurements.signposter.beginInterval("Controller load")
        guard let task = controller.load(url: URL(fileURLWithPath: arguments[1])) else { fatalError("No analysis task") }
        while controller.status == .analyzing {
            try await Task.sleep(for: .milliseconds(10))
        }
        await task.value
        measurements.signposter.endInterval("Controller load", interval)
        measurements.phase("controller.load", edge: "end")
        print("Controller status \(controller.status), result \(controller.result != nil), pace \(controller.paceLevels.count), tempo \(controller.tempoByBeat.count)")
        if let reason = controller.failureReason { print("Failure \(reason)") }
        try await Task.sleep(for: .seconds(1))
        try measurements.save(arguments[2])
    }
}
