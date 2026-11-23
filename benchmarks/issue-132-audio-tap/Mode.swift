enum VisualizerResponseMode {
    case slow, normal, fast
    var framesPerSecond: Double {
        switch self {
        case .slow: 10
        case .normal: 30
        case .fast: 60
        }
    }
}
