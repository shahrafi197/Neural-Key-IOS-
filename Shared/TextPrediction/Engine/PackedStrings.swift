import Foundation

/// Many short texts in one block of memory: their UTF-8 bytes one after another, and where each
/// ends.
///
/// The word lists are kept this way because iOS closes a keyboard that uses too much memory. A
/// `String` takes 16 bytes, and one longer than 15 bytes (a Russian word of 8 letters) a block of
/// its own on top; here a text takes its bytes and 4 more.
struct PackedStrings: Sendable {
    private var bytes: [UInt8] = []
    private var ends: [UInt32] = []

    var count: Int { ends.count }

    mutating func append(_ text: some StringProtocol) {
        bytes.append(contentsOf: text.utf8)
        ends.append(UInt32(bytes.count))
    }

    /// Adds the text at `index` of another list.
    mutating func append(_ index: Int, of other: PackedStrings) {
        bytes.append(contentsOf: other.bytes[other.range(index)])
        ends.append(UInt32(bytes.count))
    }

    /// Gives back the memory reserved while the list grew.
    mutating func trim() {
        bytes = Self.trimmed(bytes)
        ends = Self.trimmed(ends)
    }

    static func trimmed<Element>(_ array: [Element]) -> [Element] {
        array.withUnsafeBufferPointer { Array($0) }
    }

    subscript(index: Int) -> String {
        String(decoding: bytes[range(index)], as: UTF8.self)
    }

    private func range(_ index: Int) -> Range<Int> {
        (index == 0 ? 0 : Int(ends[index - 1]))..<Int(ends[index])
    }

    /// The text's letters (Unicode scalars), written over what `letters` held.
    func decode(_ index: Int, into letters: inout [UInt32]) {
        letters.removeAll(keepingCapacity: true)
        let range = range(index)
        bytes.withUnsafeBufferPointer { bytes in
            var position = range.lowerBound
            while position < range.upperBound {
                let first = UInt32(bytes[position])
                let length = first < 0x80 ? 1 : first < 0xE0 ? 2 : first < 0xF0 ? 3 : 4
                var letter = length == 1 ? first : first & (0x7F >> UInt32(length))
                for offset in 1..<max(length, 1) {
                    letter = letter << 6 | UInt32(bytes[position + offset] & 0x3F)
                }
                letters.append(letter)
                position += length
            }
        }
    }

    /// The order of two of its texts, byte by byte (for UTF-8 that is the order of the letters'
    /// Unicode values): below 0, 0 or above 0.
    func order(_ first: Int, _ second: Int) -> Int32 {
        let a = range(first), b = range(second)
        return bytes.withUnsafeBufferPointer {
            Self.order(UnsafeBufferPointer(rebasing: $0[a]), UnsafeBufferPointer(rebasing: $0[b]))
        }
    }

    private static func order(_ a: UnsafeBufferPointer<UInt8>, _ b: UnsafeBufferPointer<UInt8>) -> Int32 {
        let shared = min(a.count, b.count)
        if shared > 0 {
            let order = memcmp(a.baseAddress!, b.baseAddress!, shared)
            if order != 0 { return order }
        }
        return a.count < b.count ? -1 : a.count > b.count ? 1 : 0
    }

    /// In a sorted list: the position of the first text that is not before `text`.
    func firstIndex(notBefore text: String) -> Int {
        var text = text
        return text.withUTF8 { wanted in
            bytes.withUnsafeBufferPointer { bytes in
                var low = 0
                var high = ends.count
                while low < high {
                    let middle = (low + high) / 2
                    if Self.order(UnsafeBufferPointer(rebasing: bytes[range(middle)]), wanted) < 0 {
                        low = middle + 1
                    } else {
                        high = middle
                    }
                }
                return low
            }
        }
    }

    /// In a sorted list: where `text` is, if it is there.
    func index(of text: String) -> Int? {
        let index = firstIndex(notBefore: text)
        return index < count && equals(index, text) ? index : nil
    }

    func equals(_ index: Int, _ text: String) -> Bool {
        let range = range(index)
        return range.count == text.utf8.count && bytes[range].elementsEqual(text.utf8)
    }

    func hasPrefix(_ index: Int, _ prefix: String) -> Bool {
        bytes[range(index)].starts(with: prefix.utf8)
    }
}
