import Testing
import Foundation
import GraphiteCore
import GraphiteControls

/// The control record and a scroll bar's values against what Mac OS 9.2.2 gave
/// (ReferenceTests/Retro68, ControlRecordCapture.c).
@Suite struct GuestControlRecordTests {

    private static let capture: [String] = {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let data = try! Data(contentsOf: root.appendingPathComponent("ReferenceTests/Retro68/ControlRecord-macos-9.2.2-ppc.txt"))
        return String(decoding: data, as: UTF8.self).split(separator: "\r").map(String.init)
    }()

    private func line(_ label: String) -> String {
        Self.capture.first { $0.hasPrefix(label + " -> ") }!
    }

    private func value(_ text: String, _ key: String) -> Int {
        // The label before the arrow may use the same words.
        let fields = text.range(of: " -> ")!.upperBound
        let start = text.range(of: " \(key) ", range: fields ..< text.endIndex)!.upperBound
        return Int(text[start...].prefix { $0 != " " })!
    }

    private func range(_ control: Control) -> [Int] {
        [Int(control.value), Int(control.minimum), Int(control.maximum)]
    }

    private func range(_ label: String) -> [Int] {
        let text = line(label)
        return [value(text, "value"), value(text, "min"), value(text, "max")]
    }

    @Test func fieldsAreWhereMacOSHasThem() throws {
        var record = GuestControlRecord()
        record.nextControl = 0x01020304
        record.owner = 0x05060708
        record.bounds = Rect(top: 10, left: 20, bottom: 210, right: 36)
        record.isVisible = true
        record.hilite = 254
        (record.value, record.minimum, record.maximum) = (5, -1, 10)
        record.definitionProc = 0x11121314
        record.dataHandle = 0x15161718
        record.actionProc = 0x191A1B1C
        record.referenceConstant = 1234
        record.title = "Title"
        let bytes = record.bytes
        #expect(bytes.count == value(line("NewControl second"), "handleSize"))
        func offset(_ field: String) -> Int { Int(line("offset \(field)").split(separator: " ").last!)! }
        func at(_ field: String, _ count: Int) -> [UInt8] { Array(bytes[offset(field) ..< offset(field) + count]) }
        #expect(at("nextControl", 4) == [1, 2, 3, 4])
        #expect(at("contrlOwner", 4) == [5, 6, 7, 8])
        #expect(at("contrlRect", 8) == [0, 10, 0, 20, 0, 210, 0, 36])
        #expect(at("contrlVis", 1) == [255])
        #expect(at("contrlHilite", 1) == [254])
        #expect(at("contrlValue", 2) == [0, 5])
        #expect(at("contrlMin", 2) == [255, 255])
        #expect(at("contrlMax", 2) == [0, 10])
        #expect(at("contrlDefProc", 4) == [0x11, 0x12, 0x13, 0x14])
        #expect(at("contrlData", 4) == [0x15, 0x16, 0x17, 0x18])
        #expect(at("contrlAction", 4) == [0x19, 0x1A, 0x1B, 0x1C])
        #expect(at("contrlRfCon", 4) == [0, 0, 4, 210])
        #expect(at("contrlTitle", 6) == [5] + Array("Title".utf8))
        #expect(try GuestControlRecord(bytes: bytes) == record)
        #expect(throws: MacError.parameter) { try GuestControlRecord(bytes: Array(bytes.dropLast())) }
    }

    /// The capture's second scroll bar, its values and ranges changed in its order.
    @Test func valuesMoveWithTheRangeAsCaptured() {
        let bar = Control(kind: .scrollBar, bounds: Rect(top: 10, left: 20, bottom: 210, right: 36))
        bar.maximum = 10
        bar.value = 5
        #expect(range(bar) == range("NewControl second"))
        bar.maximum = 100
        #expect(range(bar) == range("SetControlMaximum 100"))
        bar.setValue(50)
        #expect(range(bar) == range("SetControlValue 50"))
        bar.setValue(200)
        #expect(range(bar) == range("SetControlValue 200"))
        bar.setValue(-5)
        #expect(range(bar) == range("SetControlValue -5"))
        bar.setValue(20)
        bar.minimum = 30
        #expect(range(bar) == range("SetControlMinimum 30 above the value"))
        bar.maximum = 25
        #expect(range(bar) == range("SetControlMaximum 25 below the minimum"))
        bar.maximum = 30
        #expect(range(bar) == range("SetControlMaximum 30 at the minimum"))
        bar.minimum = 0
        #expect(range(bar) == range("SetControlMinimum 0"))
    }

    @Test func movingAndSizingAsCaptured() {
        let bar = Control(kind: .scrollBar, bounds: .zero)
        bar.move(h: 50, v: 60)
        #expect(line("MoveControl 50,60 invisible").contains("rect (60,50,60,50)"))
        #expect(bar.bounds == Rect(top: 60, left: 50, bottom: 60, right: 50))
        bar.size(width: 16, height: 120)
        #expect(line("SizeControl 16,120 invisible").contains("rect (60,50,180,66)"))
        #expect(bar.bounds == Rect(top: 60, left: 50, bottom: 180, right: 66))
    }
}
