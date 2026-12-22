import Compression
import Foundation

/// Reads single files out of a ZIP archive in memory (stored or deflated entries), enough to
/// unpack a language pack without a third-party library.
///
/// Only the files asked for are read, and each is written under a name the caller chooses, so
/// a path inside the archive ("../../x") can never place a file outside the install folder.
struct ZipReader {
    enum ZipError: Error, Equatable {
        case notAZip
        case missingEntry(String)
        case unsupportedCompression(method: UInt16)
        case tooLarge(String)
        case corrupt(String)
    }

    struct Entry: Equatable {
        let path: String
        let method: UInt16
        let compressedSize: Int
        let uncompressedSize: Int
        let localHeaderOffset: Int
    }

    let entries: [String: Entry]
    private let data: Data

    init(data: Data) throws {
        self.data = data
        entries = try Self.readCentralDirectory(data)
    }

    /// The bytes of the file at `path`, refusing anything over `maxBytes` once unpacked.
    func contents(of path: String, maxBytes: Int) throws -> Data {
        guard let entry = entries[path] else { throw ZipError.missingEntry(path) }
        guard entry.uncompressedSize <= maxBytes else { throw ZipError.tooLarge(path) }
        let header = entry.localHeaderOffset
        guard header + 30 <= data.count, read32(header) == 0x0403_4B50 else { throw ZipError.corrupt(path) }
        let start = header + 30 + Int(read16(header + 26)) + Int(read16(header + 28))
        guard start + entry.compressedSize <= data.count else { throw ZipError.corrupt(path) }
        let compressed = data.subdata(in: (data.startIndex + start)..<(data.startIndex + start + entry.compressedSize))

        switch entry.method {
        case 0:
            guard compressed.count == entry.uncompressedSize else { throw ZipError.corrupt(path) }
            return compressed
        case 8:
            return try Self.inflate(compressed, expectedSize: entry.uncompressedSize, path: path)
        default:
            throw ZipError.unsupportedCompression(method: entry.method)
        }
    }

    // MARK: - Parsing

    private static func readCentralDirectory(_ data: Data) throws -> [String: Entry] {
        // The end-of-central-directory record is in the last 22 bytes plus any comment (≤ 64 KB).
        guard data.count >= 22 else { throw ZipError.notAZip }
        let reader = ByteReader(data: data)
        let lowest = max(0, data.count - 22 - 0xFFFF)
        var end = data.count - 22
        while end >= lowest, reader.u32(end) != 0x0605_4B50 {
            end -= 1
        }
        guard end >= lowest else { throw ZipError.notAZip }
        let count = Int(reader.u16(end + 10))
        var offset = Int(reader.u32(end + 16))

        var entries: [String: Entry] = [:]
        for _ in 0..<count {
            guard offset + 46 <= data.count, reader.u32(offset) == 0x0201_4B50 else { throw ZipError.corrupt("central directory") }
            let nameLength = Int(reader.u16(offset + 28))
            let extraLength = Int(reader.u16(offset + 30))
            let commentLength = Int(reader.u16(offset + 32))
            guard offset + 46 + nameLength <= data.count else { throw ZipError.corrupt("central directory") }
            let nameStart = data.startIndex + offset + 46
            let path = String(decoding: data[nameStart..<(nameStart + nameLength)], as: UTF8.self)
            entries[path] = Entry(
                path: path,
                method: reader.u16(offset + 10),
                compressedSize: Int(reader.u32(offset + 20)),
                uncompressedSize: Int(reader.u32(offset + 24)),
                localHeaderOffset: Int(reader.u32(offset + 42))
            )
            offset += 46 + nameLength + extraLength + commentLength
        }
        return entries
    }

    /// Raw DEFLATE (what ZIP uses) is Compression's `COMPRESSION_ZLIB`.
    private static func inflate(_ compressed: Data, expectedSize: Int, path: String) throws -> Data {
        guard expectedSize > 0 else { return Data() }
        var output = Data(count: expectedSize)
        let written = output.withUnsafeMutableBytes { destination in
            compressed.withUnsafeBytes { source in
                compression_decode_buffer(
                    destination.bindMemory(to: UInt8.self).baseAddress!, expectedSize,
                    source.bindMemory(to: UInt8.self).baseAddress!, compressed.count,
                    nil, COMPRESSION_ZLIB
                )
            }
        }
        guard written == expectedSize else { throw ZipError.corrupt(path) }
        return output
    }

    private func read16(_ offset: Int) -> UInt16 { ByteReader(data: data).u16(offset) }
    private func read32(_ offset: Int) -> UInt32 { ByteReader(data: data).u32(offset) }
}

/// Little-endian reads at byte offsets from the start of `data`.
private struct ByteReader {
    let data: Data

    func u16(_ offset: Int) -> UInt16 {
        let base = data.startIndex + offset
        return UInt16(data[base]) | UInt16(data[base + 1]) << 8
    }

    func u32(_ offset: Int) -> UInt32 {
        let base = data.startIndex + offset
        return UInt32(data[base]) | UInt32(data[base + 1]) << 8 | UInt32(data[base + 2]) << 16 | UInt32(data[base + 3]) << 24
    }
}
