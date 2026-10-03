import Foundation

nonisolated enum ID3TagWriter {
static func canWriteMetadata(to url: URL) -> Bool {
        url.pathExtension.localizedCaseInsensitiveCompare("mp3") == .orderedSame
    }
}

nonisolated enum MP4MetadataWriter {
static func canWriteMetadata(to url: URL) -> Bool {
        ["m4a", "m4v", "mp4", "mov"].contains(url.pathExtension.lowercased())
    }
}

nonisolated enum AIFFMetadataWriter {
static func canWriteMetadata(to url: URL) -> Bool {
        ["aif", "aiff", "aifc"].contains(url.pathExtension.lowercased())
    }
}

nonisolated enum AdditionalAudioMetadata {
static func canWrite(to url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        guard ["flac", "wav", "ogg", "oga", "opus"].contains(ext) else { return false }
        guard let source = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? source.close() }
        guard let header = try? source.read(upToCount: 12) else { return false }
        switch ext {
        case "flac": return header.starts(with: Data("fLaC".utf8))
        case "wav": return header.starts(with: Data("RIFF".utf8)) && header.count >= 12
            && Data(header[8..<12]) == Data("WAVE".utf8)
        default: return header.starts(with: Data("OggS".utf8)) && OggMetadataWriter.canWriteMetadata(to: url)
        }
    }
}

nonisolated enum OggMetadataWriter {
private struct Page {
        let bytes: Data
        let serial: UInt32
        let sequence: UInt32
        let granule: UInt64
        let flags: UInt8
        let segments: [UInt8]
        let end: UInt64
    }
static func canWriteMetadata(to url: URL) -> Bool {
        guard ["ogg", "oga", "opus"].contains(url.pathExtension.lowercased()) else { return false }
        guard let source = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? source.close() }
        guard let size = try? source.seekToEnd(), size >= 27,
              let page = try? readPage(source, at: 0, size: size),
              page.flags & 2 != 0, page.sequence == 0, page.granule == 0,
              let firstLace = page.segments.first, firstLace < 255 else { return false }
        let body = page.bytes.dropFirst(27 + page.segments.count)
        return body.starts(with: Data([1]) + Data("vorbis".utf8))
            || body.starts(with: Data("OpusHead".utf8))
    }
private static func readPage(_ source: FileHandle, at offset: UInt64, size: UInt64) throws -> Page {
        guard offset <= size - 27 else { throw MediaMetadataEditError.invalidAudioMetadata }
        let header = try MediaFileRewriter.read(from: source, at: offset, count: 27)
        guard header.starts(with: Data("OggS".utf8)), header[4] == 0 else {
            throw MediaMetadataEditError.invalidAudioMetadata
        }
        let segmentCount = Int(header[26])
        guard UInt64(segmentCount) <= size - offset - 27 else { throw MediaMetadataEditError.invalidAudioMetadata }
        let segments = try MediaFileRewriter.read(from: source, at: offset + 27, count: segmentCount)
        let bodySize = segments.reduce(0) { $0 + Int($1) }
        let length = 27 + segmentCount + bodySize
        guard UInt64(length) <= size - offset else { throw MediaMetadataEditError.invalidAudioMetadata }
        let bytes = try MediaFileRewriter.read(from: source, at: offset, count: length)
        let storedCRC = XiphMetadata.uint32(bytes, at: 22, little: true)
        var unchecked = bytes
        writeLittle32(0, to: &unchecked, at: 22)
        guard checksum(unchecked) == storedCRC else { throw MediaMetadataEditError.invalidAudioMetadata }
        var granule: UInt64 = 0
        for index in 0..<8 { granule |= UInt64(bytes[6 + index]) << (index * 8) }
        return Page(bytes: bytes, serial: XiphMetadata.uint32(bytes, at: 14, little: true),
                    sequence: XiphMetadata.uint32(bytes, at: 18, little: true), granule: granule,
                    flags: bytes[5], segments: Array(segments), end: offset + UInt64(length))
    }
private static func writeLittle32(_ value: UInt32, to data: inout Data, at offset: Int) {
        for index in 0..<4 { data[offset + index] = UInt8((value >> (index * 8)) & 0xff) }
    }
private static func checksum(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0
        for byte in data {
            crc ^= UInt32(byte) << 24
            for _ in 0..<8 {
                crc = crc & 0x8000_0000 != 0 ? (crc << 1) ^ 0x04C1_1DB7 : crc << 1
            }
        }
        return crc
    }
}

nonisolated enum MediaFileRewriter {
static func read(from handle: FileHandle, at offset: UInt64, count: Int) throws -> Data {
        guard count >= 0 else { throw CocoaError(.fileReadCorruptFile) }
        guard count > 0 else { return Data() }
        try handle.seek(toOffset: offset)
        guard let data = try handle.read(upToCount: count), data.count == count else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return data
    }
}

nonisolated enum XiphMetadata {
static func uint32(_ data: Data, at offset: Int, little: Bool) -> UInt32 {
        let values = (0..<4).map { UInt32(data[offset + $0]) }
        return little ? values.enumerated().reduce(0) { $0 | ($1.element << ($1.offset * 8)) }
            : values.reduce(0) { ($0 << 8) | $1 }
    }
}

nonisolated enum MediaMetadataEditError: Error { case invalidAudioMetadata }
