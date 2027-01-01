// The start of an AIFF or AIFF-C file, written before its samples are: what
// SetupAIFFHeader puts in a file a program then records into.

import GraphiteCore

public enum AIFFHeader {

    /// AIFF-C's format version, the one there is.
    static let formatVersion: UInt32 = 0xA280_5140

    /// The chunks a sound's file begins with, up to where its samples go: the
    /// form, AIFF-C's format version, the common chunk, and the sound data
    /// chunk's header, with no offset or block size. Samples that are signed
    /// and big-endian make an AIFF file, and any other encoding an AIFF-C
    /// file that names it, with an empty compression name.
    ///
    /// `byteCount` is the bytes of samples that will follow, which the form's
    /// and the sound data chunk's sizes count, with a pad byte for an odd
    /// count. `frames` is the common chunk's count of sample frames; nil
    /// works it out from the bytes: a frame for each channel's sample of an
    /// uncompressed sound, and a packet's worth for each channel's packet of
    /// a compressed one. `bitsPerSample` is the common chunk's sample size.
    public static func bytes(
        encoding: SoundEncoding, channels: Int, sampleRate: Double, bitsPerSample: Int, byteCount: Int, frames: Int? = nil
    ) -> [UInt8] {
        let isCompact = encoding != .signedBigEndian
        let byteCount = max(0, byteCount), channels = max(0, channels)
        let frameCount: Int
        if let frames {
            frameCount = max(0, frames)
        } else if let packet = encoding.packet {
            frameCount = channels > 0 ? byteCount / (channels * packet.bytes) * packet.frames : 0
        } else {
            let width = channels * ((max(0, bitsPerSample) + 7) / 8)
            frameCount = width > 0 ? byteCount / width : 0
        }

        var common = BigEndianWriter()
        common.write(UInt16(clamping: channels))
        common.write(UInt32(clamping: frameCount))
        common.write(UInt16(clamping: bitsPerSample))
        common.write(bytes: Extended80(sampleRate).bytes)
        if isCompact {
            common.write(encoding.compressionType.rawValue)
            common.writeZeros(2)                                        // an empty name, padded to an even length
        }

        let padded = UInt64(byteCount) + UInt64(byteCount % 2)
        let versionSize = isCompact ? 12 : 0
        var writer = BigEndianWriter()
        writer.write(FourCharCode("FORM").rawValue)
        writer.write(UInt32(clamping: UInt64(4 + versionSize + 8 + common.count + 16) + padded))
        writer.write((isCompact ? "AIFC" as FourCharCode : "AIFF").rawValue)
        if isCompact {
            writer.write(FourCharCode("FVER").rawValue)
            writer.write(UInt32(4))
            writer.write(formatVersion)
        }
        writer.write(FourCharCode("COMM").rawValue)
        writer.write(UInt32(common.count))
        writer.write(bytes: common.bytes)
        writer.write(FourCharCode("SSND").rawValue)
        writer.write(UInt32(clamping: UInt64(8) + UInt64(byteCount)))
        writer.writeZeros(8)                                            // offset, blockSize
        return writer.bytes
    }
}
