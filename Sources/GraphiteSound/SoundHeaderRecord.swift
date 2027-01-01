// Sampled sound headers as a program has them in memory, for bufferCmd and
// soundCmd: the records of a 32-bit program, whose pointers and longs are 4
// bytes, packed to 2 bytes, with their fields in the machine's byte order.
//
//   SoundHeader      samplePtr 0, length 4, sampleRate 8, loopStart 12,
//                    loopEnd 16, encode 20, baseFrequency 21, samples 22
//   ExtSoundHeader   numChannels 4, numFrames 22, sampleSize 48, samples 64
//   CmpSoundHeader   numChannels 4, numFrames 22, format 40,
//                    compressionID 56, sampleSize 62, samples 64

import struct Foundation.Data
import GraphiteCore

public extension SampledSound {

    /// The sound of a header in memory: standard (8-bit mono), extended or
    /// compressed. Its samples are where its samplePtr says, or after the
    /// header when that is nil, and are copied, so the program can change or
    /// free them once this returns. An extended header's samples of more than
    /// 8 bits are in the machine's byte order. A compressed header's are as
    /// its format says: 'sowt', 'twos', 'raw ' or none for uncompressed
    /// samples ('raw ' and none by their size, 8 bits offset binary and more
    /// in the machine's order), or a codec's packets. `initBits` are the
    /// channel's, for a compressed header that says MACE by its compression ID
    /// alone. `badFormat` for a header that isn't one, and
    /// `invalidCompression` for a format that isn't known.
    init(recordAt header: UnsafeRawPointer, initBits: UInt32 = 0) throws(MacError) {
        func field<T: FixedWidthInteger>(_ offset: Int, _ type: T.Type) -> T {
            header.loadUnaligned(fromByteOffset: offset, as: type)
        }
        let samplesAddress = UInt(field(0, UInt32.self))
        let length = Int(field(4, Int32.self))
        let rate = Double(field(8, UInt32.self)) / 65536
        let loopStart = Int(clamping: field(12, UInt32.self)), loopEnd = Int(clamping: field(16, UInt32.self))
        let baseNote = Int(field(21, UInt8.self))
        #if _endian(big)
        let machineOrder = SoundEncoding.signedBigEndian
        #else
        let machineOrder = SoundEncoding.signedLittleEndian
        #endif
        let encoding: SoundEncoding
        let channels: Int, bits: Int, count: Int, headerSize: Int
        switch field(20, UInt8.self) {
        case 0x00:
            (encoding, channels, bits, count, headerSize) = (.unsigned8, 1, 8, length, 22)
        case 0xFF:
            bits = Int(field(48, UInt16.self))
            (encoding, channels, count, headerSize) = (bits == 8 ? .unsigned8 : machineOrder, length, Int(field(22, Int32.self)), 64)
        case 0xFE:
            let format = field(40, UInt32.self), compression = field(56, Int16.self)
            let size = Int(field(62, UInt16.self))
            (channels, count, headerSize) = (length, Int(field(22, Int32.self)), 64)
            if format == 0 || format == ("raw " as FourCharCode).rawValue {
                switch compression {
                case 3 where format == 0: (encoding, bits) = (.mace3, 16)
                case 4 where format == 0: (encoding, bits) = (.mace6, 16)
                case 0, -1: (encoding, bits) = (size == 8 ? .unsigned8 : machineOrder, size)
                default: throw .invalidCompression
                }
            } else if let known = SoundEncoding(compressionType: FourCharCode(format)) {
                (encoding, bits) = (known, known.isCompressed || size == 0 ? 16 : size)
            } else {
                throw .invalidCompression
            }
        default:
            throw .badFormat
        }
        // Bounded, so the arithmetic below can't overflow on a 32-bit CPU.
        guard channels >= 1, channels <= 256, count >= 0, rate > 0 else { throw .badFormat }
        if !encoding.isCompressed {
            guard [8, 16, 24, 32].contains(bits), encoding != .unsigned8 || bits == 8 else { throw .badFormat }
        }
        let width = encoding.packet?.bytes ?? bits / 8
        let size = Int(clamping: Int64(channels) * Int64(count) * Int64(width))
        guard let samples = samplesAddress == 0 ? header + headerSize : UnsafeRawPointer(bitPattern: samplesAddress) else {
            throw .badFormat
        }
        self.init(encoding: encoding, sampleRate: rate, channels: channels, bitsPerSample: bits, count: count,
                  data: Data(bytes: samples, count: size), baseNote: baseNote,
                  loop: loopEnd > loopStart ? loopStart ..< loopEnd : nil)
    }
}
