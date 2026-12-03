import Testing
import CQuickDraw
@testable import GraphiteQuickDrawABI

extension QuickDrawTests {

    /// The region handles a C program sees, called as it calls them.
    @Suite struct RegionStorageTests {

        @Test func handlesStayAndBlocksFollowTheRegion() throws {
            let one = try #require(NewRgn()), two = try #require(NewRgn())
            defer {
                DisposeRgn(one)
                DisposeRgn(two)
            }
            #expect(one.pointee?.pointee.rgnSize == 10)
            SetRectRgn(one, 0, 0, 10, 10)
            SetRectRgn(two, 5, 5, 20, 20)
            UnionRgn(one, two, one)
            // Two rectangles' union has scanlines after the header, in host byte order.
            let size = try #require(one.pointee?.pointee.rgnSize)
            #expect(size > 10)
            #expect(one.pointee?.pointee.rgnBBox.right == 20)
            let record = try #require(RegionStorage.load(one))
            #expect(record.rectangles.count == 3)
            #expect(Int(size) == record.record.count)
            #expect(QDError() == 0)
        }

        @Test func nullHandlesAreParameterErrors() {
            SetEmptyRgn(nil)
            #expect(QDError() == -50)
            SetPt(nil, 1, 2)
        }
    }
}
