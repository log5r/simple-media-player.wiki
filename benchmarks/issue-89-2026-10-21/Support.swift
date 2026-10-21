import AVFoundation
import Foundation
nonisolated enum L10n {
    static func string(_ value: String) -> String { value }
}
nonisolated enum VisualizerResponseMode: String, CaseIterable, Sendable {
    case slow, normal, fast
    var framesPerSecond: Double {
        switch self { case .slow: 10; case .normal: 30; case .fast: 60 }
    }
}
@MainActor protocol VideoPlaybackControlling: AnyObject {}
nonisolated enum AppSettingsKey { static let equalizerSettings = "Issue89Probe.Equalizer" }
