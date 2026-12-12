import Testing
@testable import GraphiteText

// The answers are Mac OS X 10.5.8's: ReferenceTests/Carbon/ATSUI-macos-10.5.8-ppc.txt.

@Suite struct ATSUStyleTests {

    let format = ATSUValueFormat.classic

    func fixed(_ points: Int32) -> [UInt8] { format.bytes(points << 16) }

    @Test func defaults() {
        let style = ATSUStyle()
        #expect(style.isEmpty)
        #expect(style.attributes.all.isEmpty)
        let size = style.read(262, capacity: 64, format: format, font: 7)
        #expect(size == ATSUReading(status: -8801, size: 4, bytes: [0, 0x0D, 0, 0]))
        #expect(style.read(261, capacity: 64, format: format, font: 7).bytes == [0, 0, 0, 7])
        #expect(style.read(264, capacity: 64, format: format, font: 0).bytes == [0xFF, 0x80])
        #expect(style.read(270, capacity: 64, format: format, font: 0).bytes == [0x80, 0, 0, 0])
        #expect(style.read(275, capacity: 64, format: format, font: 0) == ATSUReading(status: -8801, size: 80))
        #expect(style.read(288, capacity: 64, format: format, font: 0).bytes == [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0x3F, 0x80, 0, 0])
        #expect(style.read(289, capacity: 64, format: format, font: 0).size == 24)
        #expect(style.read(297, capacity: 64, format: format, font: 0).bytes == [0x40, 0x40, 0, 0, 0xC0, 0x40, 0, 0])
        for tag: UInt32 in [1, 255, 299, 300, 40000] {
            #expect(style.read(tag, capacity: 64, format: format, font: 0) == ATSUReading(status: -8799))
        }
        #expect(style.read(262, capacity: nil, format: format, font: 0) == ATSUReading(status: -8801, size: 4))
        #expect(style.read(262, capacity: 2, format: format, font: 0) == ATSUReading(status: -8801, size: 4))
    }

    @Test func setting() throws {
        var style = ATSUStyle()
        try style.set(262, to: fixed(24), format: format)
        try style.set(256, to: [1], format: format)
        try style.set(263, to: [0xFF, 0xFF, 0x11, 0x11, 0x22, 0x22], format: format)
        #expect(style.read(262, capacity: 64, format: format, font: 0) == ATSUReading(status: 0, size: 4, bytes: [0, 0x18, 0, 0]))
        // The RGB-and-alpha color follows the RGB one, and still isn't set.
        let alpha = style.read(288, capacity: 64, format: format, font: 0)
        #expect(alpha.status == -8801)
        #expect(alpha.bytes == [0x3F, 0x80, 0, 0, 0x3D, 0x88, 0x88, 0x89, 0x3E, 0x08, 0x88, 0x89, 0x3F, 0x80, 0, 0])
        #expect(style.attributes.all.map(\.tag) == [256, 262, 263])
        #expect(style.attributes.all.map(\.size) == [1, 4, 6])
        #expect(!style.isEmpty)
        #expect(throws: ATSUError.invalidAttributeSize) { try style.set(262, to: [0, 5], format: self.format) }
        for tag: UInt32 in [0, 1, 300, 40000] {
            #expect(throws: ATSUError.invalidAttributeTag) { try style.set(tag, to: [0, 0, 0, 1], format: self.format) }
        }
        #expect(throws: ATSUError.invalidAttributeTag) { try style.attributes.clear([40001], kinds: ATSUStyle.kinds) }
        try style.attributes.clear([257], kinds: ATSUStyle.kinds)
    }

    @Test func comparing() throws {
        var style = ATSUStyle(), other = ATSUStyle()
        try style.set(262, to: fixed(24), format: format)
        style.refCon = 5
        let copy = style.copy()
        #expect(copy.refCon == 0)
        #expect(style.compare(to: copy) == .equals)
        #expect(style.compare(to: other) == .contains)
        #expect(other.compare(to: style) == .containedBy)
        #expect(other.compare(to: ATSUStyle()) == .equals)
        // A value set to its default is set.
        var explicit = ATSUStyle()
        try explicit.set(262, to: fixed(13), format: format)
        #expect(ATSUStyle().compare(to: explicit) == .containedBy)
        try other.set(257, to: [1], format: format)
        #expect(other.compare(to: explicit) == .unequal)
    }

    @Test func overwriting() throws {
        var a = ATSUStyle(), b = ATSUStyle()
        try a.set(262, to: fixed(10), format: format)
        try a.set(256, to: [1], format: format)
        try b.set(262, to: fixed(20), format: format)
        try b.set(257, to: [1], format: format)
        b.refCon = 222
        var over = b
        over.attributes.overwrite(with: a.attributes)
        #expect(over.attributes.all.map(\.tag) == [256, 257, 262])
        #expect(over.attributes[262] == fixed(10))
        var under = b
        under.attributes.underwrite(with: a.attributes)
        #expect(under.attributes.all.map(\.tag) == [256, 257, 262])
        #expect(under.attributes[262] == fixed(20))
        b.copyAttributes(from: a)
        #expect(b.attributes.all.map(\.tag) == [256, 262])
        #expect(b.refCon == 222)
        b.setFeatures([.init(type: 1, selector: 2)])
        #expect(!b.isEmpty)
        b.clear()
        #expect(b.isEmpty)
        #expect(b.refCon == 222)
    }

    @Test func featuresAndVariations() throws {
        var style = ATSUStyle()
        style.setFeatures([.init(type: 1, selector: 2), .init(type: 3, selector: 4), .init(type: 1, selector: 6)])
        #expect(style.features.map { [$0.type, $0.selector] } == [[1, 2], [1, 6], [3, 4]])
        style.setFeatures([.init(type: 1, selector: 2)])
        #expect(style.features.count == 3)
        #expect(try style.feature(at: 1) == .init(type: 1, selector: 6))
        #expect(throws: ATSUError.parameter) { try style.feature(at: 9) }
        // Features aren't attributes, but a style with them isn't empty.
        #expect(style.attributes.all.isEmpty)
        #expect(!style.isEmpty)
        style.clearFeatures([.init(type: 3, selector: 4)])
        style.clearFeatures([.init(type: 3, selector: 4)])
        #expect(style.features.count == 2)
        style.clearAllFeatures()
        style.setVariation(axis: 0x7767_6874, to: 2 << 16)
        style.setVariation(axis: 0x7764_7468, to: 1 << 16)
        #expect(style.allVariations.map(\.axis) == [0x7764_7468, 0x7767_6874])
        #expect(try style.variation(axis: 0x7767_6874) == 2 << 16)
        #expect(throws: ATSUError.notSet) { try style.variation(axis: 0x736C_6E74) }
        #expect(!style.isEmpty)
        #expect(style.compare(to: style.copy()) == .equals)
        style.clearVariations([0x7767_6874, 0x7767_6874])
        style.clearAllVariations()
        #expect(style.isEmpty)
    }

    @Test func fallbacks() throws {
        var fallbacks = ATSUFontFallbacks()
        #expect(fallbacks.method == 0 && fallbacks.fonts.isEmpty)
        #expect(throws: ATSUError.invalidFont) { try fallbacks.set(fonts: [1234, 5678], method: 2) { _ in false } }
        #expect(fallbacks.fonts.isEmpty)
        try fallbacks.set(fonts: [3, 4], method: 2) { _ in true }
        #expect(fallbacks.fonts == [3, 4] && fallbacks.method == 2)
    }
}

@Suite struct ATSUTextLayoutTests {

    typealias Layout = ATSUTextLayout<String>
    let format = ATSUValueFormat.classic

    func described(_ layout: Layout, at offset: UInt32) throws -> String {
        let run = try layout.run(at: offset)
        return "\(run.style ?? "null") \(run.start) \(run.length)"
    }

    /// The probe's layout: characters 2 to 18 of 20.
    func layout() throws -> Layout {
        var layout = Layout()
        try layout.setText(address: 1, isHandle: false, offset: 2, length: 16, total: 20)
        return layout
    }

    @Test func withoutText() {
        var layout = Layout()
        #expect(layout.text == nil)
        #expect(throws: ATSUError.invalidTextLayout) { try layout.run(at: 0) }
        #expect(throws: ATSUError.invalidTextLayout) { try layout.setRunStyle("a", offset: 0, length: 5) }
        #expect(throws: ATSUError.invalidTextLayout) { try layout.transientFontMatching() }
        layout.refCon = 99
        #expect(layout.refCon == 99)
    }

    @Test func controlDefaults() {
        let layout = Layout()
        #expect(layout.controls.all.isEmpty)
        #expect(layout.readControl(1, capacity: 64, format: format) == ATSUReading(status: -8801, size: 4, bytes: [0, 0, 0, 0]))
        #expect(layout.readControl(3, capacity: 64, format: format) == ATSUReading(status: -8801, size: 1, bytes: [0]))
        // The baselines don't fit the probe's 64 bytes.
        #expect(layout.readControl(6, capacity: 64, format: format) == ATSUReading(status: -8798, size: 128))
        #expect(layout.readControl(8, capacity: 64, format: format).bytes == [0x7F, 0xFF, 0xFF, 0xFF])
        #expect(layout.readControl(10, capacity: 64, format: format).bytes == [0xFF, 0x80])
        #expect(layout.readControl(15, capacity: 64, format: format).size == 8)
        #expect(layout.readControl(16, capacity: 64, format: format).size == 4)
        #expect(layout.readControl(32767, capacity: 64, format: format).size == 4)
        for tag: UInt32 in [0, 18, 256, 40000] {
            #expect(layout.readControl(tag, capacity: 64, format: format) == ATSUReading(status: -8799))
        }
    }

    @Test func runs() throws {
        var layout = try layout()
        #expect(try described(layout, at: 2) == "null 2 16")
        try layout.setRunStyle("a", offset: Layout.fromTextBeginning, length: Layout.toTextEnd)
        for offset: UInt32 in [2, 10, 17, 18] { #expect(try described(layout, at: offset) == "a 2 16") }
        for offset: UInt32 in [0, 1, 19] {
            #expect(throws: ATSUError.invalidTextRange) { try layout.run(at: offset) }
        }
        try layout.setRunStyle("b", offset: 6, length: 4)
        #expect(try described(layout, at: 5) == "a 2 4")
        #expect(try described(layout, at: 9) == "b 6 4")
        #expect(try described(layout, at: 10) == "a 10 8")
        try layout.setRunStyle("c", offset: 8, length: 4)
        #expect(try described(layout, at: 6) == "b 6 2")
        #expect(try described(layout, at: 8) == "c 8 4")
        #expect(try described(layout, at: 12) == "a 12 6")
        try layout.setRunStyle("a", offset: 4, length: 2)
        #expect(try described(layout, at: 2) == "a 2 4")
        #expect(throws: ATSUError.invalidTextRange) { try layout.setRunStyle("a", offset: 0, length: 3) }
        #expect(throws: ATSUError.invalidTextRange) { try layout.setRunStyle("a", offset: 16, length: 4) }
        #expect(throws: ATSUError.invalidTextRange) { try layout.setRunStyle("a", offset: 5, length: 0) }

        // Editing.
        try layout.insertText(at: 7, count: 3)
        #expect(layout.text?.length == 19 && layout.text?.total == 23)
        #expect(try described(layout, at: 2) == "a 2 4")
        #expect(try described(layout, at: 9) == "b 6 5")
        #expect(try described(layout, at: 11) == "c 11 4")
        #expect(try described(layout, at: 15) == "a 15 6")
        try layout.deleteText(at: 5, count: 4)
        #expect(layout.text?.length == 15 && layout.text?.total == 19)
        #expect(try described(layout, at: 2) == "a 2 3")
        #expect(try described(layout, at: 6) == "b 5 2")
        #expect(try described(layout, at: 7) == "c 7 4")
        #expect(try described(layout, at: 11) == "a 11 6")
        try layout.insertText(at: 2, count: 1)
        #expect(layout.text?.length == 16 && layout.text?.total == 20)
        #expect(try described(layout, at: 2) == "a 2 4")
        #expect(throws: ATSUError.invalidTextRange) { try layout.insertText(at: 40, count: 1) }
        #expect(throws: ATSUError.invalidTextRange) { try layout.deleteText(at: 0, count: 1) }
        #expect(throws: ATSUError.invalidTextRange) { try layout.deleteText(at: 10, count: 100) }
        try layout.moveText(to: 9)
        #expect(layout.text?.address == 9)

        let copy = layout.copy()
        #expect(try described(copy, at: 2) == "a 2 4")
        #expect(copy.text == layout.text)
    }

    @Test func createdWithRuns() throws {
        func made(_ lengths: [UInt32]) throws -> Layout {
            var layout = Layout()
            try layout.setText(address: 1, isHandle: false, offset: 0, length: 20, total: 20)
            try layout.setRuns(lengths, styles: Array(["a", "b", "c"].prefix(lengths.count)))
            return layout
        }
        var layout = try made([4, 6, 10])
        #expect(try described(layout, at: 0) == "a 0 4")
        #expect(try described(layout, at: 4) == "b 4 6")
        #expect(try described(layout, at: 10) == "c 10 10")
        // Short lengths: the rest is the last style's, as its own run.
        layout = try made([4, 6, 4])
        #expect(try described(layout, at: 10) == "c 10 4")
        #expect(try described(layout, at: 19) == "c 14 6")
        // Long ones: an error, with the runs before set.
        layout = Layout()
        try layout.setText(address: 1, isHandle: false, offset: 0, length: 20, total: 20)
        #expect(throws: ATSUError.invalidTextRange) { try layout.setRuns([4, 6, 30], styles: ["a", "b", "c"]) }
        #expect(try described(layout, at: 19) == "null 10 10")
        layout = try made([4, 6, Layout.toTextEnd])
        #expect(try described(layout, at: 19) == "c 9 11")
        layout = try made([])
        #expect(try described(layout, at: 0) == "null 0 20")

        var whole = Layout()
        try whole.setText(address: 1, isHandle: true, offset: Layout.fromTextBeginning, length: Layout.toTextEnd, total: 20)
        #expect(whole.text == Layout.Text(address: 1, isHandle: true, offset: 0, length: 20, total: 20))
        #expect(throws: ATSUError.parameter) { try whole.setText(address: 1, isHandle: false, offset: 5, length: 30, total: 20) }
    }

    @Test func continuousAttributes() throws {
        var a = ATSUStyle(), b = ATSUStyle(), c = ATSUStyle()
        try a.set(262, to: format.bytes(Int32(24 << 16)), format: format)
        try a.set(256, to: [1], format: format)
        try b.set(262, to: format.bytes(Int32(24 << 16)), format: format)
        try b.set(257, to: [1], format: format)
        try c.set(262, to: format.bytes(Int32(10 << 16)), format: format)
        try c.set(256, to: [1], format: format)
        let styles = ["a": a, "b": b, "c": c]
        var layout = Layout()
        try layout.setText(address: 1, isHandle: false, offset: 0, length: 20, total: 20)
        try layout.setRuns([20], styles: ["a"])
        try layout.setRunStyle("b", offset: 5, length: 5)
        try layout.setRunStyle("c", offset: 10, length: 5)
        func tags(_ offset: UInt32, _ length: UInt32) throws -> [UInt32] {
            try layout.continuousStyle(offset: offset, length: length) { styles[$0] }.attributes.all.map(\.tag)
        }
        #expect(try tags(0, 10) == [262])
        #expect(try tags(0, 5) == [256, 262])
        #expect(try tags(0, 15) == [])
        #expect(try tags(0, 0) == [256, 262])
        #expect(throws: ATSUError.invalidTextRange) { try tags(18, 10) }
    }

    @Test func controls() throws {
        var layout = try layout()
        try layout.setControl(1, to: format.bytes(Int32(200 << 16)), format: format)
        try layout.setControl(5, to: format.bytes(Int32(0x2000_0000)), format: format)
        #expect(layout.readControl(1, capacity: 64, format: format) == ATSUReading(status: 0, size: 4, bytes: [0, 0xC8, 0, 0]))
        #expect(throws: ATSUError.invalidAttributeSize) { try layout.setControl(1, to: [0, 3], format: self.format) }
        #expect(throws: ATSUError.invalidAttributeTag) { try layout.setControl(40000, to: [0, 0, 0, 7], format: self.format) }
        #expect(throws: ATSUError.invalidAttributeTag) { try layout.setControl(262, to: [0, 0, 0, 7], format: self.format) }
        #expect(layout.controls.all.map(\.tag) == [1, 5])

        // A line with no controls of its own lists the layout's.
        #expect(try layout.allLineControls(line: 2).count == 2)
        try layout.setLineControl(1, to: format.bytes(Int32(100 << 16)), line: 2, format: format)
        #expect(try layout.readLineControl(1, line: 2, capacity: 4, format: format) == ATSUReading(status: 0, size: 4, bytes: [0, 0x64, 0, 0]))
        #expect(try layout.readLineControl(5, line: 2, capacity: 4, format: format) == ATSUReading(status: -8801, size: 4, bytes: [0x20, 0, 0, 0]))
        // No breaks: any offset is in the one line.
        #expect(try layout.readLineControl(1, line: 9, capacity: 4, format: format).status == 0)
        #expect(try layout.readLineControl(2, line: 2, capacity: 4, format: format) == ATSUReading(status: -8801, size: 4, bytes: [0, 0, 0, 0]))
        #expect(layout.readControl(1, capacity: 64, format: format).bytes == [0, 0xC8, 0, 0])
        #expect(try layout.allLineControls(line: 2).count == 2)
        #expect(throws: ATSUError.invalidTextRange) { try layout.setLineControl(1, to: [0, 0, 0, 0], line: 50, format: self.format) }

        var other = try self.layout()
        other.copyControls(from: layout)
        #expect(other.controls.all.map(\.tag) == [1, 5])
        try other.copyLineControls(from: layout, line: 2, to: 4)
        #expect(try other.readLineControl(1, line: 4, capacity: 4, format: format).status == 0)

        try layout.clearLineControls([1], line: 2)
        try layout.clearLineControls([1], line: 2)
        try layout.clearLineControls(nil, line: 2)
        try layout.clearControls([5])
        try layout.clearControls([5])
        #expect(layout.controls.all.map(\.tag) == [1])
        try layout.clearControls(nil)
        #expect(layout.controls.isEmpty)
    }

    @Test func tabsAndMatching() throws {
        var layout = try layout()
        #expect(layout.tabs.isEmpty)
        layout.setTabs([.init(position: 50 << 16, type: 0), .init(position: 120 << 16, type: 2), .init(position: 80 << 16, type: 1)])
        #expect(layout.tabs.map { [$0.position >> 16, Int32($0.type)] } == [[50, 0], [80, 1], [120, 2]])
        #expect(try layout.transientFontMatching() == false)
        try layout.setTransientFontMatching(true)
        layout.refCon = 31
        #expect(try layout.transientFontMatching())
        let copy = layout.copy()
        #expect(copy.refCon == 0)
        #expect(try copy.transientFontMatching() == false)
        #expect(copy.tabs == layout.tabs)
    }
}
