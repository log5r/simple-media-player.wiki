import AVFoundation
import Foundation

@main
struct AVCo64Probe {
    static func main() async throws {
        let file = URL(fileURLWithPath: CommandLine.arguments[1])
        let asset = AVURLAsset(url: file)
        let duration = try await asset.load(.duration)
        let playable = try await asset.load(.isPlayable)
        let tracks = try await asset.load(.tracks)
        let metadata = try await asset.load(.commonMetadata)
        var tags: [String: String] = [:]
        for (key, name) in [(AVMetadataKey.commonKeyTitle, "title"), (.commonKeyArtist, "artist"), (.commonKeyAlbumName, "album")] {
            if let item = AVMetadataItem.metadataItems(from: metadata, withKey: key, keySpace: .common).first,
               let value = try await item.load(.stringValue) { tags[name] = value }
        }
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        let frame = try await generator.image(at: CMTime(seconds: 190, preferredTimescale: 24))
        let report: [String: Any] = ["path": file.path, "durationSeconds": duration.seconds,
            "isPlayable": playable, "trackCount": tracks.count, "tags": tags,
            "requestedFrameSeconds": 190, "actualFrameSeconds": frame.actualTime.seconds,
            "frameWidth": frame.image.width, "frameHeight": frame.image.height]
        let data = try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])
        print(String(decoding: data, as: UTF8.self))
    }
}
