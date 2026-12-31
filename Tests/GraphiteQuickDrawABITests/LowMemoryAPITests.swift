import Testing
import CQuickDraw
import GraphiteCore
import Graphite2D
@testable import GraphiteQuickDrawABI

private typealias CRect = CQuickDraw.Rect
private typealias CPoint = CQuickDraw.Point

/// A 32-bit world that is the current port, all white, while the body runs.
private func withWorld(_ body: (CGrafPtr) throws -> Void) throws {
    var bounds = CRect(top: 0, left: 0, bottom: 20, right: 20)
    var world: GWorldPtr?
    try #require(NewGWorld(&world, 32, &bounds, nil, nil, 0) == 0)
    let port = try #require(world)
    SetGWorld(port, nil)
    defer { DisposeGWorld(port) }
    EraseRect(&bounds)
    try body(port)
}

private func color(_ h: Int16, _ v: Int16) -> Graphite2D.RGBColor {
    var color = CQuickDraw.RGBColor()
    GetCPixel(h, v, &color)
    return Graphite2D.RGBColor(color)
}

extension QuickDrawTests {

    @Suite struct LowMemoryAPITests {

        /// Inside Macintosh: Imaging With QuickDraw, "Highlighting".
        @Test func clearingTheBitHighlightsOnce() throws {
            try withWorld { port in
                var red = CQuickDraw.RGBColor(red: 0xFFFF, green: 0, blue: 0)
                HiliteColor(&red)
                var rect = CRect(top: 5, left: 5, bottom: 10, right: 10)
                LMSetHiliteMode(LMGetHiliteMode() & 0x7F)
                InvertRect(&rect)
                #expect(color(6, 6) == Graphite2D.RGBColor(red))
                #expect(color(1, 1) == .white)
                #expect(LMGetHiliteMode() == 0xFF)
                // The bit is set again, so this one inverts.
                InvertRect(&rect)
                #expect(color(6, 6) == Graphite2D.RGBColor(red: 0, green: 0xFFFF, blue: 0xFFFF))
            }
        }

        @Test func aPictureKeepsTheHighlight() throws {
            try withWorld { port in
                var red = CQuickDraw.RGBColor(red: 0xFFFF, green: 0, blue: 0)
                HiliteColor(&red)
                var frame = CRect(top: 0, left: 0, bottom: 20, right: 20), rect = CRect(top: 5, left: 5, bottom: 10, right: 10)
                let picture = OpenPicture(&frame)
                LMSetHiliteMode(0x7F)
                InvertRect(&rect)
                ClosePicture()
                defer { KillPicture(picture) }
                EraseRect(&frame)
                DrawPicture(picture, &frame)
                #expect(color(6, 6) == Graphite2D.RGBColor(red))
                #expect(LMGetHiliteMode() == 0xFF)
            }
        }

        @Test func aNewPortTakesTheHighlightColor() throws {
            var old = CQuickDraw.RGBColor(), blue = CQuickDraw.RGBColor(red: 1, green: 2, blue: 0xFFFF)
            LMGetHiliteRGB(&old)
            LMSetHiliteRGB(&blue)
            defer { LMSetHiliteRGB(&old) }
            let port = try #require(CreateNewPort())
            defer { DisposePort(port) }
            var color = CQuickDraw.RGBColor()
            GetPortHiliteColor(port, &color)
            #expect(color.red == 1 && color.green == 2 && color.blue == 0xFFFF)
        }

        @Test func globalsAgreeWithTheCallsThatSetThem() throws {
            #expect(LMGetScrVRes() == 72 && LMGetScrHRes() == 72)
            #expect(LMGetMainDevice() == GetMainDevice() && LMGetDeviceList() == GetDeviceList())
            #expect(LMGetTheGDevice() == GetGDevice())
            SetFractEnable(boolean(true))
            #expect(LMGetFractEnable() != 0)
            LMSetFractEnable(0)
            #expect(LMGetFractEnable() == 0)
            try withWorld { _ in
                var metrics = FMetricRec()
                FontMetrics(&metrics)
                #expect(LMGetWidthTabHandle() == metrics.wTabHandle)
                #expect(LMGetWidthPtr() == metrics.wTabHandle?.pointee)
            }
        }

        @Test func displaysHaveNumbers() throws {
            let display = QDGetCGDirectDisplayID(GetMainDevice())
            #expect(display != 0 && QDGetCGDirectDisplayID(nil) == 0)
            let port = try #require(CreateNewPortForCGDisplayID(display))
            defer { DisposePort(port) }
            #expect(IsValidPort(port) == boolean(true))
        }

        @Test func aPortKeepsItsTransferProcedure() throws {
            try withWorld { port in
                var proc: CustomXFerProcPtr? = { _ in }, flags: UInt32 = 9, refCon: UInt32 = 9
                #expect(GetPortCustomXFerProc(port, &proc, &flags, &refCon) == 0)
                #expect(proc == nil && flags == 0 && refCon == 0)
                #expect(SetPortCustomXFerProc(port, { _ in }, 2, 77) == 0)
                #expect(GetPortCustomXFerProc(port, &proc, &flags, &refCon) == 0)
                #expect(proc != nil && flags == 2 && refCon == 77)
            }
            #expect(SetPortCustomXFerProc(nil, nil, 0, 0) == -50)
        }
    }

    @Suite struct NamedCursorAPITests {

        @Test func registersSetsAndForgetsACursor() throws {
            try withWorld { port in
                var red = CQuickDraw.RGBColor(red: 0xFFFF, green: 0, blue: 0)
                RGBForeColor(&red)
                var rect = CRect(top: 0, left: 0, bottom: 20, right: 10)
                PaintRect(&rect)
                let data = GetGWorldPixMap(port)
                #expect(QDSetNamedPixMapCursor("test") == -3953)
                #expect(QDIsNamedPixMapCursorRegistered("test") == boolean(false))
                // The world's own pixels as a mask: red is a third as dark as black.
                #expect(QDRegisterNamedPixMapCursor(data, data, CPoint(v: 3, h: 4), "test") == 0)
                #expect(QDRegisterNamedPixMapCursor(data, nil, CPoint(v: 3, h: 4), "test") == -3952)
                #expect(QDIsNamedPixMapCursorRegistered("test") == boolean(true))
                #expect(QDSetNamedPixMapCursor("test") == 0)

                var map: PixMapHandle?, spot = CPoint()
                #expect(QDGetCursorData(boolean(true), &map, &spot) == 0)
                #expect(spot.v == 3 && spot.h == 4)
                let record = try #require(map?.pointee)
                #expect(record.pointee.pixelSize == 32 && record.pointee.bounds.right == 20 && record.pointee.bounds.bottom == 20)
                let pixels = UnsafeMutableRawPointer(try #require(record.pointee.baseAddr)).assumingMemoryBound(to: UInt8.self)
                #expect(Array(UnsafeBufferPointer(start: pixels, count: 4)) == [0xAA, 0xFF, 0, 0])
                #expect(pixels[19 * 4] == 0)
                // What it gives can be registered as it is.
                #expect(QDRegisterNamedPixMapCursor(map, nil, spot, "copy") == 0)
                record.pointee.baseAddr?.deallocate()
                DisposePixMap(map)

                #expect(QDUnregisterNamedPixMapCursor("copy") == 0)
                #expect(QDUnregisterNamedPixMapCursur("test") == 0)
                #expect(QDUnregisterNamedPixMapCursor("test") == -3953)
                InitCursor()
            }
        }

        @Test func refusesWhatIsNoCursor() throws {
            try withWorld { port in
                let data = GetGWorldPixMap(port)
                #expect(QDRegisterNamedPixMapCursor(nil, nil, CPoint(), "x") == -50)
                #expect(QDRegisterNamedPixMapCursor(data, nil, CPoint(), nil) == -50)
                #expect(QDRegisterNamedPixMapCursor(data, nil, CPoint(), "") == -50)
                #expect(QDRegisterNamedPixMapCursor(data, nil, CPoint(), String(repeating: "x", count: 128)) == -50)
            }
        }

        @Test func theSystemsCursorsHaveNames() throws {
            for cursor in 0 ..< UInt32(kQDXNumberOfSystemCursors) {
                let name = try #require(QDGetCursorNameForSystemCursor(cursor))
                #expect(QDIsNamedPixMapCursorRegistered(name) == boolean(true))
                #expect(QDSetNamedPixMapCursor(name) == 0)
            }
            #expect(QDGetCursorNameForSystemCursor(UInt32(kQDXNumberOfSystemCursors)) == nil)
            InitCursor()
        }

        @Test func scaleIsAtLeastAHalf() {
            var scale: Float = 0
            #expect(QDGetCursorScale(&scale) == 0 && scale == 1)
            #expect(QDSetCursorScale(0.25) == -50)
            #expect(QDSetCursorScale(2) == 0)
            #expect(QDGetCursorScale(&scale) == 0 && scale == 2)
            #expect(QDSetCursorScale(1) == 0)
            #expect(QDGetCursorScale(nil) == -50)
        }

        @Test func thereAreNoCursorComponents() {
            var instance: ComponentInstance?
            #expect(OpenCursorComponent(nil, &instance) == -4 && instance == nil)
            #expect(CloseCursorComponent(nil) == -4)
        }
    }
}
