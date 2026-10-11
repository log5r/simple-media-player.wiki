import AVFoundation
import Foundation
nonisolated enum L10n { static func string(_ key: String) -> String { key } }
nonisolated enum AppSettingsKey { static let equalizerSettings = "equalizerSettings" }
@MainActor
protocol AudioPlaybackControlling: AnyObject {
    var currentTime: TimeInterval { get }
    var duration: TimeInterval { get }
    var onFinished: (@MainActor () -> Void)? { get set }
    var onError: (@MainActor (String) -> Void)? { get set }
    var onFormatLoaded: (@MainActor (_ duration: TimeInterval, _ formatInfo: MediaFormatInfo) -> Void)? { get set }

    func setVolume(_ volume: Float)
    func setPitchCents(_ cents: Float)
    func setPlaybackRate(_ rate: Float)
    func setVolumeNormalizationEnabled(_ enabled: Bool)
    func setEqualizer(_ settings: EqualizerSettings)
    func load(url: URL)
    func play()
    func pause()
    func stop(reset: Bool)
    func suspend()
    func seek(to time: TimeInterval, autoPlay: Bool)
    func resetEngine()
}

enum VisualizerResponseMode: String, CaseIterable, Identifiable {
    case slow
    case normal
    case fast

    var id: String { rawValue }

    var label: String {
        switch self {
        case .slow: L10n.string("Slow")
        case .normal: L10n.string("Normal")
        case .fast: L10n.string("Fast")
        }
    }

    nonisolated var framesPerSecond: Double {
        switch self {
        case .slow: 10
        case .normal: 30
        case .fast: 60
        }
    }
}

