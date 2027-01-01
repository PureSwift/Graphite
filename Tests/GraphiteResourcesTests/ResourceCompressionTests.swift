import Testing
import GraphiteCore
import GraphiteResources

/// Compressed resources, in streams written here by hand: one code at a time, then together.
@Suite struct ResourceCompressionTests {

    /// A version 8 header for 'dcmp' 0 and a stream, ended.
    static func compressed(_ length: Int, _ stream: [UInt8], version: UInt8 = 8, decompressor: UInt8 = 0) -> [UInt8] {
        [0xA8, 0x9F, 0x65, 0x72, 0x00, 0x12, version, 0x01,
         UInt8(length >> 24 & 0xFF), UInt8(length >> 16 & 0xFF), UInt8(length >> 8 & 0xFF), UInt8(length & 0xFF),
         0x60, 0x0A, 0x00, decompressor, 0x00, 0x00] + stream + [0xFF]
    }

    @Test func wordsComeAsTheyAre() throws {
        // Two words, then a count too long for the code's four bits.
        #expect(try ResourceCompression.decompress(Self.compressed(4, [0x02, 1, 2, 3, 4])) == [1, 2, 3, 4])
        let long = (0 ..< 40).map { UInt8($0) }
        #expect(try ResourceCompression.decompress(Self.compressed(40, [0x00, 20] + long)) == long)
    }

    @Test func rememberedWordsComeBack() throws {
        // "ab" and "cdef" are remembered; 0x23 is the first, 0x24 the second. Plain words are not.
        let stream: [UInt8] = [0x11, 0x61, 0x62, 0x01, 0x78, 0x79, 0x12, 0x63, 0x64, 0x65, 0x66, 0x24, 0x23]
        #expect(try ResourceCompression.decompress(Self.compressed(14, stream)) == Array("abxycdefcdefab".utf8))
    }

    @Test func laterRunsAreReachedByALongerIndex() throws {
        // Forty-one remembered words: the last is index 0x28, past what one code byte reaches.
        var stream: [UInt8] = []
        var expected: [UInt8] = []
        for index in 0 ... 40 {
            stream += [0x11, 0x40, UInt8(index)]
            expected += [0x40, UInt8(index)]
        }
        stream += [0x20, 0x00, 0x4A, 0x22, 0x00, 0x00]
        expected += [0x40, 40, 0x40, 39, 0x40, 40]
        #expect(try ResourceCompression.decompress(Self.compressed(expected.count, stream)) == expected)
    }

    @Test func constantWordsComeFromTheTable() throws {
        // The first and last of the table, and " S" from the middle of a sentence.
        #expect(try ResourceCompression.decompress(Self.compressed(6, [0x4B, 0xFD, 0x51])) == [0x00, 0x00, 0x48, 0x41, 0x20, 0x53])
        #expect(try ResourceCompression.decompress(Self.compressed(4, [0x4E, 0x66])) == [0x4E, 0x75, 0x00, 0x01])
    }

    @Test func bytesAndWordsRepeat() throws {
        // Eighty zero bytes: the count is one less, and one byte up to 0x7F.
        #expect(try ResourceCompression.decompress(Self.compressed(80, [0xFE, 0x02, 0x00, 0x4F])) == [UInt8](repeating: 0, count: 80))
        // Three words of 0x0102: a two-byte number is (first - 0xC0) * 256 + second.
        #expect(try ResourceCompression.decompress(Self.compressed(6, [0xFE, 0x03, 0xC1, 0x02, 0x02])) == [1, 2, 1, 2, 1, 2])
    }

    @Test func wordsAndLongsStepByDifferences() throws {
        // 0x0010, then +1, -2 as signed bytes.
        #expect(try ResourceCompression.decompress(Self.compressed(6, [0xFE, 0x04, 0x10, 0x02, 0x01, 0xFE]))
            == [0x00, 0x10, 0x00, 0x11, 0x00, 0x0F])
        // 0x0010, then +0x100 and -1 as numbers.
        #expect(try ResourceCompression.decompress(Self.compressed(6, [0xFE, 0x05, 0x10, 0x02, 0xC1, 0x00, 0xBF, 0xFF]))
            == [0x00, 0x10, 0x01, 0x10, 0x01, 0x0F])
        // A long of 0x00010000 as a five-byte number, then +4.
        #expect(try ResourceCompression.decompress(Self.compressed(8, [0xFE, 0x06, 0xFF, 0x00, 0x01, 0x00, 0x00, 0x01, 0x04]))
            == [0x00, 0x01, 0x00, 0x00, 0x00, 0x01, 0x00, 0x04])
    }

    @Test func jumpTablesAreSpelledOut() throws {
        // Segment 2, two entries: offsets 0x10 and 0x10 + 4 + 6.
        #expect(try ResourceCompression.decompress(Self.compressed(16, [0xFE, 0x00, 0x02, 0x02, 0x10, 0x04]))
            == [0x00, 0x10, 0x3F, 0x3C, 0x00, 0x02, 0xA9, 0xF0, 0x00, 0x1A, 0x3F, 0x3C, 0x00, 0x02, 0xA9, 0xF0])
    }

    @Test func anOddLengthDropsTheLastByte() throws {
        #expect(try ResourceCompression.decompress(Self.compressed(3, [0x02, 1, 2, 3, 0])) == [1, 2, 3])
        #expect(try ResourceCompression.decompressedLength(Self.compressed(3, [])) == 3)
    }

    @Test func damagedAndUnknownDataIsRefused() {
        #expect(throws: MacError.badExtendedResource) { try ResourceCompression.decompress([1, 2, 3, 4]) }
        // Another decompressor, and the header version that names none.
        #expect(throws: MacError.cannotDecompress) { try ResourceCompression.decompress(Self.compressed(2, [0x4B], decompressor: 2)) }
        #expect(throws: MacError.cannotDecompress) { try ResourceCompression.decompress(Self.compressed(2, [0x4B], version: 9)) }
        // A reference to nothing, words that run out, a wrong length and no end.
        #expect(throws: MacError.cannotDecompress) { try ResourceCompression.decompress(Self.compressed(2, [0x23])) }
        #expect(throws: MacError.cannotDecompress) { try ResourceCompression.decompress(Self.compressed(8, [0x04, 1, 2])) }
        #expect(throws: MacError.cannotDecompress) { try ResourceCompression.decompress(Self.compressed(8, [0x4B])) }
        #expect(throws: MacError.cannotDecompress) { try ResourceCompression.decompress(Array(Self.compressed(2, [0x4B]).dropLast())) }
    }

    @Test func aFileGivesACompressedResourceUnpacked() throws {
        let packed = Self.compressed(4, [0x4E, 0x66])
        let fork = try ResourceMap.write([
            (Resource(type: "TEST", id: 128, attributes: .compressed), packed),
            // The attribute alone, on data that isn't packed, changes nothing.
            (Resource(type: "TEST", id: 129, attributes: .compressed), [9, 8, 7]),
            // Neither does packed-looking data without the attribute.
            (Resource(type: "TEST", id: 130), packed),
        ])
        let file = try ResourceFile(bytes: fork)
        #expect(try file.bytes(type: "TEST", id: 128) == [0x4E, 0x75, 0x00, 0x01])
        #expect(try file.size(type: "TEST", id: 128) == 4)
        #expect(try file.bytes(type: "TEST", id: 129) == [9, 8, 7])
        #expect(try file.bytes(type: "TEST", id: 130) == packed)
        #expect(try file.size(type: "TEST", id: 130) == packed.count)
    }
}
