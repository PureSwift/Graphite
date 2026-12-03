import Testing
import Foundation
import GraphiteCore
import Graphite2D
import GraphiteWindows

/// The window record and the classic definitions' frames against what Mac OS
/// 9.2.2 gave (ReferenceTests/Retro68, WindowRecordCapture.c).
@Suite struct ClassicWindowTests {

    private static let capture: [String] = {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let data = try! Data(contentsOf: root.appendingPathComponent("ReferenceTests/Retro68/WindowRecord-macos-9.2.2-ppc.txt"))
        return String(decoding: data, as: UTF8.self).split(separator: "\r").map(String.init)
    }()

    private func line(_ label: String) -> String {
        Self.capture.first { $0.hasPrefix(label + " -> ") }!
    }

    private func value(_ text: String, _ key: String) -> Int {
        let start = text.range(of: " \(key) ")!.upperBound
        return Int(text[start...].prefix { $0 != " " })!
    }

    private func box(_ text: String, _ key: String) -> Rect {
        let start = text.range(of: " \(key) ")!.upperBound
        let rest = text[start...]
        let open = rest.firstIndex(of: "(")!, close = rest.firstIndex(of: ")")!
        let n = rest[rest.index(after: open) ..< close].split(separator: ",").map { Int16($0)! }
        return Rect(top: n[0], left: n[1], bottom: n[2], right: n[3])
    }

    @Test func framesAroundTheContent() throws {
        let content = Rect(top: 60, left: 40, bottom: 160, right: 240)
        for procID: Int16 in [0, 1, 2, 3, 4, 5, 8, 12, 16] {
            let text = line("procID \(procID)")
            let definition = try #require(ClassicWindowDefinition(procID: procID))
            let kind = definition.kind(goAway: true)
            let structure = definition.structureBounds(around: content, of: kind)
            #expect(structure == box(text, "strucRgn size \(text.contains("strucRgn size 10 ") ? 10 : procID == 16 ? 124 : 44) box"), "procID \(procID)")
            #expect(definition.contentBounds(within: structure, of: kind, isCollapsed: false) == content)
            #expect(Int(definition.variant) == value(text, "variant"), "procID \(procID)")
            #expect(definition.zooms == (value(text, "spareFlag") == 1), "procID \(procID)")
            #expect(definition.recordsGoAway(true) == (value(text, "goAwayFlag") == 1), "procID \(procID)")
        }
        #expect(ClassicWindowDefinition(procID: 7) == nil)
    }

    @Test func partsOfADocumentWindow() throws {
        let definition = try #require(ClassicWindowDefinition(procID: 8))
        let kind = definition.kind(goAway: true)
        let structure = Rect(top: 38, left: 34, bottom: 167, right: 247)
        func part(_ v: Int16, _ h: Int16) -> WindowDefPart {
            definition.hitTest(Point(v: v, h: h), in: structure, kind: kind, isCollapsed: false, isInStandardState: false)
        }
        #expect(part(49, 120) == .drag)
        #expect(part(49, 40) == .goAway)
        #expect(part(100, 100) == .content)
        #expect(part(155, 235) == .grow)
        #expect(part(100, 36) == .structure)
        #expect(part(10, 10) == .noHit)
    }

    /// The capture's two windows, ordered, hidden and updated as it did.
    @Test func orderingAndUpdatesAsCaptured() throws {
        let manager = WindowManager(quickDraw: QuickDraw(screens: [GraphicsDevice.screen(width: 640, height: 480)]))
        let first = try manager.newWindow(bounds: Rect(top: 60, left: 40, bottom: 160, right: 240),
                                          definition: ClassicWindowDefinition(procID: 0))
        first.show()
        let second = try manager.newWindow(bounds: Rect(top: 100, left: 100, bottom: 220, right: 300),
                                           definition: ClassicWindowDefinition(procID: 4))
        second.show()
        func order() -> [ObjectIdentifier] { manager.windows.map { ObjectIdentifier($0) } }
        let firstThenSecond = [ObjectIdentifier(first), ObjectIdentifier(second)]

        first.select()
        #expect(order() == firstThenSecond && first.isActive)
        first.sendBehind(second)
        #expect(order() == firstThenSecond.reversed())
        #expect(!first.isActive && second.isActive)

        // A move takes the pending update along: MoveWindow 20,50.
        first.select()
        first.move(h: 20, v: 50)
        #expect(first.updateRegion.bounds == box(line("MoveWindow 20,50"), "updateRgn size 10 box"))

        // BeginUpdate narrows visRgn to the invalid part and leaves clipRgn.
        first.validate(first.contentRegion)
        first.invalidate(Rect(top: 55, left: 25, bottom: 70, right: 50))
        let clip = first.port.clipRegion
        first.beginUpdate()
        #expect(first.port.visibleRegion.bounds == box(line("BeginUpdate port"), "visRgn size 10 box"))
        #expect(first.port.clipRegion == clip && first.updateRegion.isEmpty)
        first.endUpdate()

        // HideWindow of the front window: behind the next one.
        first.hide()
        #expect(manager.frontWindow === second && order() == firstThenSecond.reversed())
        // ShowHide: back where it was, not active.
        first.showHide(true)
        #expect(first.isVisible && !first.isActive)
        #expect(manager.frontWindow === second && order() == firstThenSecond.reversed())
        first.showHide(false)
        #expect(!first.isVisible && order() == firstThenSecond.reversed())
    }

    @Test func recordHasTheCapturedLayout() throws {
        func offset(_ field: String) -> Int {
            Int(line("offset \(field)").split(separator: " ").last!)!
        }
        var record = GuestWindowRecord()
        record.kind = 0x0102
        record.isVisible = true
        record.zooms = true
        record.structureRegion = 0x1111_1111
        record.contentRegion = 0x2222_2222
        record.updateRegion = 0x3333_3333
        record.definitionProc = 0x4444_4444
        record.dataHandle = 0x5555_5555
        record.titleHandle = 0x6666_6666
        record.titleWidth = 0x0708
        record.controlList = 0x7777_7777
        record.nextWindow = 0x8888_8888
        record.picture = 0x9999_9999
        record.referenceConstant = 0xAAAA_AAAA
        let bytes = record.bytes
        #expect(bytes.count == 156)
        #expect(Int(line("sizeof(WindowRecord)").split(separator: " ").last!) == 156)
        let expected: [(String, UInt8)] = [
            ("windowKind", 0x01), ("visible", 0xFF), ("hilited", 0), ("goAwayFlag", 0), ("spareFlag", 0xFF),
            ("strucRgn", 0x11), ("contRgn", 0x22), ("updateRgn", 0x33), ("windowDefProc", 0x44), ("dataHandle", 0x55),
            ("titleHandle", 0x66), ("titleWidth", 0x07), ("controlList", 0x77), ("nextWindow", 0x88),
            ("windowPic", 0x99), ("refCon", 0xAA),
        ]
        for (field, first) in expected {
            #expect(bytes[offset(field)] == first, "\(field)")
        }
        #expect(try GuestWindowRecord(bytes: bytes) == record)
        #expect(throws: MacError.parameter) { try GuestWindowRecord(bytes: Array(bytes.prefix(155))) }
    }
}
