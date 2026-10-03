import Foundation

@MainActor
enum PublicationTimings {
    private static var durations: [Double] = []
    static func record(_ milliseconds: Double) { durations.append(milliseconds) }
    static func reset() { durations = [] }
    static var latest: Double? { durations.last }
}
