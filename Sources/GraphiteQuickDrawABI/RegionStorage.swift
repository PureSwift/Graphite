// A RgnHandle as a C program sees it: a master pointer to rgnSize, rgnBBox and,
// for a region that isn't a rectangle, its scanlines' inversion points, all in
// the host's byte order. The block moves when the region changes size; the
// handle doesn't. NewRgn makes them and only DisposeRgn frees them.
//
// Graphite's Region is the engine; its record is big-endian, so the words are
// swapped on the way in and out.

import CQuickDraw
import GraphiteCore
import Graphite2D

typealias CRgnHandle = UnsafeMutablePointer<UnsafeMutablePointer<CRegion>?>

enum RegionStorage {

    /// A handle to an empty region.
    static func make() -> CRgnHandle {
        let handle = CRgnHandle.allocate(capacity: 1)
        handle.initialize(to: block(Graphite2D.Region()))
        return handle
    }

    static func dispose(_ handle: CRgnHandle) {
        if let block = handle.pointee { UnsafeMutableRawPointer(block).deallocate() }
        handle.deallocate()
    }

    /// The region a handle holds; nil for a record that isn't one.
    static func load(_ handle: CRgnHandle) -> Graphite2D.Region? {
        guard let block = handle.pointee else { return nil }
        // rgnSize counts bytes; a rectangular region's is 10, the header alone.
        let size = max(10, Int(UInt16(bitPattern: block.pointee.rgnSize)))
        let words = UnsafeRawPointer(block).bindMemory(to: UInt16.self, capacity: size / 2)
        var bytes: [UInt8] = []
        bytes.reserveCapacity(size)
        for index in 0 ..< size / 2 {
            bytes.append(UInt8(words[index] >> 8))
            bytes.append(UInt8(words[index] & 0xFF))
        }
        return try? Graphite2D.Region(record: bytes)
    }

    static func store(_ region: Graphite2D.Region, in handle: CRgnHandle) {
        let old = handle.pointee
        handle.pointee = block(region)
        if let old { UnsafeMutableRawPointer(old).deallocate() }
    }

    private static func block(_ region: Graphite2D.Region) -> UnsafeMutablePointer<CRegion> {
        let record = region.record
        let memory = UnsafeMutableRawPointer.allocate(byteCount: max(record.count, MemoryLayout<CRegion>.size),
                                                      alignment: MemoryLayout<CRegion>.alignment)
        let words = memory.bindMemory(to: UInt16.self, capacity: record.count / 2)
        for index in 0 ..< record.count / 2 {
            words[index] = UInt16(record[index * 2]) << 8 | UInt16(record[index * 2 + 1])
        }
        return memory.assumingMemoryBound(to: CRegion.self)
    }
}
