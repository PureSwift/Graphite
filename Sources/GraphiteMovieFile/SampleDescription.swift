// Sample descriptions ('stsd'): what a sample is coded as. Each is kept whole,
// with its extensions, and read as a video's or a sound's when asked.

import struct Foundation.Data
import GraphiteCore

/// One entry of a media's sample descriptions.
public struct SampleDescription: Hashable, Sendable {

    /// The data format, such as 'cvid', 'jpeg' or 'twos'.
    public var format: FourCharCode
    /// Which of the media's data references holds the samples, from 1.
    public var dataReferenceIndex: UInt16
    /// What follows the reference index: the media type's fields and extensions.
    public var fields: Data

    public init(format: FourCharCode, dataReferenceIndex: UInt16 = 1, fields: Data = Data()) {
        self.format = format
        self.dataReferenceIndex = dataReferenceIndex
        self.fields = fields
    }

    /// An image description's fields.
    public struct Video: Hashable, Sendable {
        public var version: UInt16
        public var vendor: FourCharCode
        public var temporalQuality: UInt32
        public var spatialQuality: UInt32
        public var width: UInt16
        public var height: UInt16
        public var horizontalResolution: Fixed
        public var verticalResolution: Fixed
        public var framesPerSample: UInt16
        public var name: PascalString
        public var depth: Int16
        public var colorTableID: Int16
        /// The atoms and tables after the fixed fields.
        public var extensions: Data
    }

    public var video: Video? {
        var reader = BigEndianReader(fields)
        do {
            let version = try reader.read(UInt16.self)
            try reader.skip(2)
            let vendor = try reader.readFourCharCode()
            let temporal = try reader.read(UInt32.self)
            let spatial = try reader.read(UInt32.self)
            let width = try reader.read(UInt16.self)
            let height = try reader.read(UInt16.self)
            let horizontal = try reader.readFixed()
            let vertical = try reader.readFixed()
            try reader.skip(4)
            let frames = try reader.read(UInt16.self)
            let name = try reader.readPascalString(capacity: 31)
            let depth = try reader.read(Int16.self)
            let table = try reader.read(Int16.self)
            return Video(version: version, vendor: vendor, temporalQuality: temporal, spatialQuality: spatial,
                         width: width, height: height, horizontalResolution: horizontal, verticalResolution: vertical,
                         framesPerSample: frames, name: name, depth: depth, colorTableID: table,
                         extensions: try reader.readBytes(reader.remaining))
        } catch {
            return nil
        }
    }

    /// A sound description's fields, of versions 0 and 1.
    public struct Sound: Hashable, Sendable {
        public var version: UInt16
        public var channels: UInt16
        public var bitsPerSample: UInt16
        public var compressionID: Int16
        /// Samples a second, in 16.16.
        public var sampleRate: UInt32
        /// Version 1's: how compressed sound packs.
        public var samplesPerPacket: UInt32?
        public var bytesPerPacket: UInt32?
        public var bytesPerFrame: UInt32?
        public var bytesPerSample: UInt32?
        public var extensions: Data
    }

    public var sound: Sound? {
        var reader = BigEndianReader(fields)
        do {
            let version = try reader.read(UInt16.self)
            guard version <= 1 else { return nil }
            try reader.skip(6) // revision and vendor
            var sound = Sound(version: version, channels: try reader.read(), bitsPerSample: try reader.read(),
                              compressionID: try reader.read(), sampleRate: 0, extensions: Data())
            try reader.skip(2) // packet size
            sound.sampleRate = try reader.read()
            if version == 1 {
                sound.samplesPerPacket = try reader.read()
                sound.bytesPerPacket = try reader.read()
                sound.bytesPerFrame = try reader.read()
                sound.bytesPerSample = try reader.read()
            }
            sound.extensions = try reader.readBytes(reader.remaining)
            return sound
        } catch {
            return nil
        }
    }

    /// The bytes that `samples` sound samples take, where the description says: the chunk of a sound whose
    /// sample table counts samples of size 1. nil for a compression whose packing it doesn't give.
    public func soundByteCount(samples: Int) -> UInt64? {
        guard samples >= 0, let sound else { return nil }
        if let perPacket = sound.samplesPerPacket, perPacket > 0, let bytes = sound.bytesPerFrame, bytes > 0 {
            return UInt64(samples) / UInt64(perPacket) * UInt64(bytes)
        }
        // The formats version 0 has no packing for.
        let channels = UInt64(sound.channels), count = UInt64(samples)
        switch format {
        case "raw ", "NONE", "twos", "sowt": return count * channels * UInt64((sound.bitsPerSample + 7) / 8)
        case "ulaw", "alaw": return count * channels
        case "ima4": return count / 64 * 34 * channels
        case "MAC3": return count / 6 * 2 * channels
        case "MAC6": return count / 6 * channels
        default: return nil
        }
    }

    // MARK: Atoms

    static func list(_ stsd: Atom) throws(MovieFileError) -> [SampleDescription] {
        var fields = FieldReader(stsd)
        _ = try fields.versionAndFlags()
        var descriptions: [SampleDescription] = []
        for _ in 0 ..< (try fields.count(entrySize: 16)) {
            let size = Int(try fields.read(UInt32.self))
            let format = try fields.code()
            guard size >= 16 else { throw .truncated(stsd.type) }
            try fields.skip(6)
            let reference: UInt16 = try fields.read()
            descriptions.append(SampleDescription(format: format, dataReferenceIndex: reference,
                                                  fields: try fields.bytes(size - 16)))
        }
        return descriptions
    }

    static func atom(of descriptions: [SampleDescription]) -> Atom {
        GraphiteMovieFile.atom("stsd") { writer in
            writer.write(versionAndFlags: 0)
            writer.write(UInt32(descriptions.count))
            for description in descriptions {
                writer.write(UInt32(truncatingIfNeeded: description.fields.count + 16))
                writer.write(description.format)
                writer.writeZeros(6)
                writer.write(description.dataReferenceIndex)
                writer.write(bytes: description.fields)
            }
        }
    }
}
