// A palette read from a 'pltt' resource, as GetNewPalette read it, and
// written as one.

import Foundation
import GraphiteCore

public extension Palette {

    /// The length of the resource's header, and of each entry after it.
    static let resourceHeaderLength = 16, resourceEntryLength = 16

    /// A 'pltt' resource: the number of entries and fourteen bytes the
    /// Palette Manager keeps for itself, then for each entry its color, its
    /// usage and its tolerance, and six bytes more of the Palette Manager's.
    /// A Palette record in memory is laid out the same way.
    convenience init(pltt bytes: some ContiguousBytes) throws(MacError) {
        var reader = BigEndianReader(bytes)
        do {
            let count = Int(try reader.read(Int16.self))
            guard count >= 0 else { throw MacError.mapRead }
            try reader.skip(Self.resourceHeaderLength - 2)
            self.init(count: count)
            for index in 0 ..< count {
                let color = RGBColor(red: try reader.read(UInt16.self), green: try reader.read(UInt16.self),
                                     blue: try reader.read(UInt16.self))
                let usage = PaletteUsage(rawValue: try reader.read(Int16.self))
                let tolerance = try reader.read(Int16.self)
                try reader.skip(Self.resourceEntryLength - 10)
                try setColor(color, at: index)
                try setUsage(usage, tolerance: tolerance, at: index)
            }
        } catch {
            throw .mapRead
        }
    }

    /// The palette as a 'pltt' resource, the Palette Manager's own bytes
    /// zero.
    var pltt: [UInt8] {
        var writer = BigEndianWriter()
        writer.write(Int16(truncatingIfNeeded: count))
        writer.writeZeros(Self.resourceHeaderLength - 2)
        for entry in entries {
            writer.write(entry.color.red)
            writer.write(entry.color.green)
            writer.write(entry.color.blue)
            writer.write(entry.usage.rawValue)
            writer.write(entry.tolerance)
            writer.writeZeros(Self.resourceEntryLength - 10)
        }
        return writer.bytes
    }
}
