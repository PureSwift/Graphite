import Testing
import GraphiteCore
import GraphiteSound

/// Checked against the AIFF and AIFF-C specifications' chunk layouts, and by
/// reading back what was written.
@Suite struct AIFFHeaderTests {

    @Test func anUncompressedSoundIsAnAIFFFile() throws {
        let header = AIFFHeader.bytes(encoding: .signedBigEndian, channels: 2, sampleRate: 44100, bitsPerSample: 16, byteCount: 8)
        var expected = BigEndianWriter()
        expected.write(FourCharCode("FORM").rawValue)
        expected.write(UInt32(4 + 26 + 16 + 8))
        expected.write(FourCharCode("AIFF").rawValue)
        expected.write(FourCharCode("COMM").rawValue)
        expected.write(UInt32(18))
        expected.write(UInt16(2))
        expected.write(UInt32(2))                                       // 8 bytes of 2 channels of 2 bytes
        expected.write(UInt16(16))
        expected.write(bytes: Extended80(44100).bytes)
        expected.write(FourCharCode("SSND").rawValue)
        expected.write(UInt32(16))
        expected.writeZeros(8)
        #expect(header == expected.bytes)
        #expect(header.count == 54)

        let sound = try SampledSound(aiff: header + [0, 1, 0, 2, 0, 3, 0, 4])
        #expect(sound.encoding == .signedBigEndian)
        #expect(sound.channels == 2 && sound.count == 2 && sound.bitsPerSample == 16 && sound.sampleRate == 44100)
        #expect(try sound.pcm16() == [1, 2, 3, 4])
    }

    @Test func anyOtherEncodingIsAnAIFFCFile() throws {
        let header = AIFFHeader.bytes(encoding: .ima4, channels: 1, sampleRate: 22050, bitsPerSample: 16, byteCount: 68)
        #expect(Array(header[8 ..< 12]) == Array("AIFC".utf8))
        #expect(Array(header[12 ..< 24]) == Array("FVER".utf8) + [0, 0, 0, 4, 0xA2, 0x80, 0x51, 0x40])
        #expect(Array(header[24 ..< 32]) == Array("COMM".utf8) + [0, 0, 0, 24])
        // Two packets of 64 frames.
        #expect(Array(header[34 ..< 38]) == [0, 0, 0, 128])
        #expect(Array(header[50 ..< 56]) == Array("ima4".utf8) + [0, 0])
        #expect(header.count == 72)
        // The form's size is what follows it: the rest of the header, and the samples to come.
        #expect(Array(header[4 ..< 8]) == [0, 0, 0, UInt8(72 - 8 + 68)])

        let sound = try SampledSound(aiff: header + [UInt8](repeating: 0, count: 68))
        #expect(sound.encoding == .ima4)
        #expect(sound.data.count == 68)

        let little = AIFFHeader.bytes(encoding: .signedLittleEndian, channels: 1, sampleRate: 8000, bitsPerSample: 16, byteCount: 4)
        let read = try SampledSound(aiff: little + [1, 0, 2, 0])
        #expect(read.encoding == .signedLittleEndian)
        #expect(try read.pcm16() == [1, 2])
    }

    @Test func sizesCountAPadByteForAnOddCount() throws {
        let header = AIFFHeader.bytes(encoding: .signedBigEndian, channels: 1, sampleRate: 8000, bitsPerSample: 8, byteCount: 3)
        #expect(Array(header[4 ..< 8]) == [0, 0, 0, UInt8(54 - 8 + 4)])
        // The sound data chunk's own size is of its bytes, not its pad.
        #expect(Array(header[42 ..< 46]) == [0, 0, 0, 11])
        #expect(Array(header[22 ..< 26]) == [0, 0, 0, 3])
    }

    @Test func theFramesAreThoseGivenOrWorkedOut() throws {
        let given = AIFFHeader.bytes(encoding: .signedBigEndian, channels: 2, sampleRate: 8000, bitsPerSample: 16, byteCount: 0, frames: 500)
        #expect(Array(given[22 ..< 26]) == [0, 0, 0x01, 0xF4])
        let none = AIFFHeader.bytes(encoding: .signedBigEndian, channels: 0, sampleRate: 8000, bitsPerSample: 16, byteCount: 100)
        #expect(Array(none[22 ..< 26]) == [0, 0, 0, 0])
        let empty = AIFFHeader.bytes(encoding: .ulaw, channels: 2, sampleRate: 8000, bitsPerSample: 16, byteCount: 0)
        #expect(Array(empty[34 ..< 38]) == [0, 0, 0, 0])
        let law = AIFFHeader.bytes(encoding: .ulaw, channels: 2, sampleRate: 8000, bitsPerSample: 16, byteCount: 10)
        #expect(Array(law[34 ..< 38]) == [0, 0, 0, 5])
    }
}
