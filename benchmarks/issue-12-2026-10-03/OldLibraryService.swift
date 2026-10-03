import Foundation
@MainActor final class OldLibraryService {
 let directory: URL
 init(directory: URL) { self.directory = directory }
 func fallbackMediaURL(forFileName fileName: String) -> URL { directory.appendingPathComponent(fileName) }
func resolvedURL(for item: MediaItem) -> URL? {
        var stale = false
        do {
            #if os(macOS)
            let options: URL.BookmarkResolutionOptions = [.withSecurityScope]
            #else
            let options: URL.BookmarkResolutionOptions = []
            #endif
            return try URL(
                resolvingBookmarkData: item.bookmarkData,
                options: options,
                relativeTo: nil,
                bookmarkDataIsStale: &stale
            )
        } catch {
            return fallbackMediaURL(forFileName: item.fileName)
        }
    }
func canEditEmbeddedMetadata(for item: MediaItem) -> Bool {
        guard let url = resolvedURL(for: item) else { return false }
        return ID3TagWriter.canWriteMetadata(to: url)
            || MP4MetadataWriter.canWriteMetadata(to: url)
            || AIFFMetadataWriter.canWriteMetadata(to: url)
            || AdditionalAudioMetadata.canWrite(to: url)
    }
}
