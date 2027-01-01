import Testing
import GraphiteCore
import Graphite2D

/// The System file's cursors, against what Mac OS 9.2.2's 'CURS' 1 to 4 hold.
@Suite struct SystemCursorTests {

    @Test func theFourAreFoundByID() {
        #expect(Cursor.system(id: 1) == .iBeam)
        #expect(Cursor.system(id: 2) == .cross)
        #expect(Cursor.system(id: 3) == .plus)
        #expect(Cursor.system(id: 4) == .watch)
        #expect(Cursor.system(id: 0) == nil)
        #expect(Cursor.system(id: 5) == nil)
    }

    @Test func theirHotSpotsAreWhereTheyPoint() {
        #expect(Cursor.iBeam.hotSpot == Point(v: 4, h: 7))
        #expect(Cursor.cross.hotSpot == Point(v: 5, h: 5))
        #expect(Cursor.plus.hotSpot == Point(v: 8, h: 8))
        #expect(Cursor.watch.hotSpot == Point(v: 8, h: 8))
    }

    @Test func theIBeamAndCrossHaveNoMask() {
        #expect(Cursor.iBeam.mask.allSatisfy { $0 == 0 })
        #expect(Cursor.cross.mask.allSatisfy { $0 == 0 })
        // The I-beam's stem is one pixel, in the hot spot's column.
        #expect(Cursor.iBeam.data[4] == 0x8000 >> 7)
        // The cross's bar is eleven pixels on the hot spot's row.
        #expect(Cursor.cross.data[5] == 0xFFE0)
    }

    @Test func eachIsA68ByteResource() throws {
        for id in 1 ... 4 as ClosedRange<Int16> {
            let cursor = try #require(Cursor.system(id: id))
            #expect(cursor.curs.count == 68)
            #expect(try Cursor(curs: cursor.curs) == cursor)
        }
    }
}
