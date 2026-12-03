// A PolyHandle as a C program sees it: a master pointer to polySize, polyBBox
// and the points, in the host's byte order, as a RgnHandle's block is. OpenPoly
// makes them and only KillPoly frees them.
//
// Graphite's Polygon is the engine; its record is big-endian, so the words are
// swapped on the way in and out.

import CQuickDraw
import GraphiteCore
import Graphite2D

typealias CPolygon = CQuickDraw.Polygon
typealias CPolyHandle = UnsafeMutablePointer<UnsafeMutablePointer<CPolygon>?>

enum PolygonStorage {

    /// A handle to a polygon with no points.
    static func make() -> CPolyHandle {
        let handle = CPolyHandle.allocate(capacity: 1)
        handle.initialize(to: block(Graphite2D.Polygon(points: [])))
        return handle
    }

    static func dispose(_ handle: CPolyHandle) {
        if let block = handle.pointee { UnsafeMutableRawPointer(block).deallocate() }
        handle.deallocate()
    }

    /// The polygon a handle holds; nil for a record that isn't one.
    static func load(_ handle: CPolyHandle) -> Graphite2D.Polygon? {
        guard let block = handle.pointee else { return nil }
        // polySize counts bytes; the header alone is 10.
        let size = max(10, Int(UInt16(bitPattern: block.pointee.polySize)))
        let words = UnsafeRawPointer(block).bindMemory(to: UInt16.self, capacity: size / 2)
        var bytes: [UInt8] = []
        bytes.reserveCapacity(size)
        for index in 0 ..< size / 2 {
            bytes.append(UInt8(words[index] >> 8))
            bytes.append(UInt8(words[index] & 0xFF))
        }
        return try? Graphite2D.Polygon(record: bytes)
    }

    static func store(_ polygon: Graphite2D.Polygon, in handle: CPolyHandle) {
        let old = handle.pointee
        handle.pointee = block(polygon)
        if let old { UnsafeMutableRawPointer(old).deallocate() }
    }

    private static func block(_ polygon: Graphite2D.Polygon) -> UnsafeMutablePointer<CPolygon> {
        let record = polygon.record
        let memory = UnsafeMutableRawPointer.allocate(byteCount: max(record.count, MemoryLayout<CPolygon>.size),
                                                      alignment: MemoryLayout<CPolygon>.alignment)
        let words = memory.bindMemory(to: UInt16.self, capacity: record.count / 2)
        for index in 0 ..< record.count / 2 {
            words[index] = UInt16(record[index * 2]) << 8 | UInt16(record[index * 2 + 1])
        }
        return memory.assumingMemoryBound(to: CPolygon.self)
    }
}
