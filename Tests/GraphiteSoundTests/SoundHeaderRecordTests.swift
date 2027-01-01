import struct Foundation.Data
import Testing
import GraphiteCore
import GraphiteSound

/// Headers laid out as a 32-bit program has them, from the records of the
/// Sound Manager's interface: fields in the machine's byte order.
@Suite struct SoundHeaderRecordTests {

    private func put<T: FixedWidthInteger>(_ value: T, at offset: Int, in bytes: inout [UInt8]) {
        withUnsafeBytes(of: value) { raw in
            for index in 0 ..< raw.count { bytes[offset + index] = raw[index] }
        }
    }

    private func header(size: Int, length: Int32, rate: UInt32 = 22050 << 16, loop: (UInt32, UInt32) = (0, 0), encode: UInt8,
                        baseNote: UInt8 = 60, samples: [UInt8]) -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: size) + samples
        put(length, at: 4, in: &bytes)
        put(rate, at: 8, in: &bytes)
        put(loop.0, at: 12, in: &bytes)
        put(loop.1, at: 16, in: &bytes)
        bytes[20] = encode
        bytes[21] = baseNote
        return bytes
    }

    private func extended(channels: Int32, frames: Int32, bits: UInt16, samples: [UInt8]) -> [UInt8] {
        var bytes = header(size: 64, length: channels, encode: 0xFF, samples: samples)
        put(frames, at: 22, in: &bytes)
        put(bits, at: 48, in: &bytes)
        return bytes
    }

    private func compressed(channels: Int32 = 1, frames: Int32, format: FourCharCode?, compressionID: Int16 = -1, bits: UInt16 = 16,
                            samples: [UInt8]) -> [UInt8] {
        var bytes = header(size: 64, length: channels, encode: 0xFE, samples: samples)
        put(frames, at: 22, in: &bytes)
        put(format?.rawValue ?? 0, at: 40, in: &bytes)
        put(compressionID, at: 56, in: &bytes)
        put(bits, at: 62, in: &bytes)
        return bytes
    }

    private func read(_ bytes: [UInt8], initBits: UInt32 = 0) throws -> SampledSound {
        try bytes.withUnsafeBytes { try SampledSound(recordAt: $0.baseAddress!, initBits: initBits) }
    }

    #if _endian(big)
    private let machineOrder = SoundEncoding.signedBigEndian
    #else
    private let machineOrder = SoundEncoding.signedLittleEndian
    #endif

    private func inMachineOrder(_ samples: [Int16]) -> [UInt8] {
        samples.flatMap { sample in withUnsafeBytes(of: sample) { Array($0) } }
    }

    @Test func aStandardHeader() throws {
        let sound = try read(header(size: 22, length: 3, loop: (1, 3), encode: 0x00, baseNote: 48, samples: [128, 255, 0, 9]))
        #expect(sound.encoding == .unsigned8)
        #expect(sound.channels == 1 && sound.bitsPerSample == 8 && sound.count == 3)
        #expect(sound.sampleRate == 22050)
        #expect(sound.baseNote == 48)
        #expect(sound.loop == 1 ..< 3)
        // Three samples, as its length says, not what comes after them.
        #expect(Array(sound.data) == [128, 255, 0])
        #expect(try sound.pcm16() == [0, 127 << 8, -128 << 8])
    }

    @Test func anExtendedHeadersSamplesAreInTheMachinesOrder() throws {
        let stereo = try read(extended(channels: 2, frames: 2, bits: 16, samples: inMachineOrder([1, -2, 300, -400])))
        #expect(stereo.encoding == machineOrder)
        #expect(stereo.channels == 2 && stereo.bitsPerSample == 16 && stereo.count == 2)
        #expect(stereo.loop == nil)
        #expect(try stereo.pcm16() == [1, -2, 300, -400])

        let bytes = try read(extended(channels: 1, frames: 2, bits: 8, samples: [128, 129]))
        #expect(bytes.encoding == .unsigned8)
        #expect(try bytes.pcm16() == [0, 256])
    }

    @Test func aCompressedHeaderOfUncompressedSamples() throws {
        let little = try read(compressed(frames: 2, format: "sowt", samples: [0x01, 0x00, 0xFE, 0xFF]))
        #expect(little.encoding == .signedLittleEndian)
        #expect(try little.pcm16() == [1, -2])

        let big = try read(compressed(frames: 2, format: "twos", samples: [0x00, 0x01, 0xFF, 0xFE]))
        #expect(big.encoding == .signedBigEndian)
        #expect(try big.pcm16() == [1, -2])

        let signedBytes = try read(compressed(frames: 2, format: "twos", bits: 8, samples: [0x01, 0xFF]))
        #expect(signedBytes.bitsPerSample == 8)
        #expect(try signedBytes.pcm16() == [256, -256])

        // 'raw ' and no format go by the sample's size.
        let raw = try read(compressed(frames: 2, format: "raw ", compressionID: 0, bits: 8, samples: [128, 130]))
        #expect(raw.encoding == .unsigned8)
        #expect(try raw.pcm16() == [0, 512])
        let none = try read(compressed(frames: 2, format: nil, compressionID: 0, samples: inMachineOrder([7, -7])))
        #expect(none.encoding == machineOrder)
        #expect(try none.pcm16() == [7, -7])
    }

    @Test func aCompressedHeaderOfPackets() throws {
        let ulaw = try read(compressed(frames: 3, format: "ulaw", samples: [0x00, 0x80, 0xFF]))
        #expect(ulaw.encoding == .ulaw)
        #expect(ulaw.count == 3 && ulaw.bitsPerSample == 16)
        #expect(ulaw.data.count == 3)

        let ima = try read(compressed(channels: 2, frames: 1, format: "ima4", samples: [UInt8](repeating: 0, count: 68)))
        #expect(ima.encoding == .ima4)
        #expect(ima.data.count == 68)
        #expect(ima.frameCount == 64)

        // MACE by its compression ID alone.
        #expect(try read(compressed(frames: 1, format: nil, compressionID: 3, samples: [0, 0])).encoding == .mace3)
        #expect(try read(compressed(frames: 1, format: nil, compressionID: 4, samples: [0])).encoding == .mace6)
        #expect(try read(compressed(frames: 1, format: "MAC3", samples: [0, 0])).encoding == .mace3)
    }

    @Test func headersThatAreNotOnes() throws {
        #expect(throws: MacError.badFormat) { try read(header(size: 22, length: 1, encode: 0x7F, samples: [0])) }
        #expect(throws: MacError.badFormat) { try read(header(size: 22, length: 1, rate: 0, encode: 0x00, samples: [0])) }
        #expect(throws: MacError.badFormat) { try read(header(size: 22, length: -1, encode: 0x00, samples: [0])) }
        #expect(throws: MacError.badFormat) { try read(extended(channels: 0, frames: 1, bits: 16, samples: [0, 0])) }
        #expect(throws: MacError.badFormat) { try read(extended(channels: 1, frames: 1, bits: 12, samples: [0, 0])) }
        #expect(throws: MacError.invalidCompression) { try read(compressed(frames: 1, format: "zzzz", samples: [0])) }
        #expect(throws: MacError.invalidCompression) { try read(compressed(frames: 1, format: nil, compressionID: 9, samples: [0])) }
    }

    @Test func samplesThatAreElsewhere() throws {
        // A samplePtr is an address of 32 bits, so this is only for a machine whose addresses are.
        guard MemoryLayout<UInt>.size == 4 else { return }
        let samples: [UInt8] = [128, 200, 50]
        try samples.withUnsafeBytes { raw in
            var bytes = header(size: 22, length: 3, encode: 0x00, samples: [1, 1, 1])
            put(UInt32(UInt(bitPattern: raw.baseAddress!)), at: 0, in: &bytes)
            let sound = try read(bytes)
            #expect(Array(sound.data) == [128, 200, 50])
        }
    }

    @Test func theSamplesAreCopied() throws {
        var bytes = header(size: 22, length: 2, encode: 0x00, samples: [10, 20])
        let sound = try read(bytes)
        bytes[22] = 99
        #expect(Array(sound.data) == [10, 20])
    }
}
