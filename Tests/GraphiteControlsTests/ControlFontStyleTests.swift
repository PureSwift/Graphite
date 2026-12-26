import Testing
import GraphiteCore
import Graphite2D
@testable import GraphiteControls

// Control font styles. Which fields the flags bring in, what a meta font
// ignores and that only static text has colors are documented; the fonts'
// sizes are the theme's.

@Suite struct ControlFontStyleTests {

    private func settings(_ flags: ControlFontStyle.Flags, font: Int16 = 0, size: Int16 = 0, face: UInt8 = 0) -> TextSettings {
        ControlFontStyle(flags: flags, font: font, size: size, face: face).textSettings
    }

    @Test func onlyFlaggedFieldsCount() {
        #expect(settings([], font: 3, size: 24, face: 1) == TextSettings(mode: .srcOr))
        #expect(settings([.font, .size, .face], font: 3, size: 24, face: 1) == TextSettings(font: 3, face: 1, size: 24, mode: .srcOr))
        #expect(settings(.addsSize, size: 3).size == 15)
        #expect(ControlFontStyle(flags: .mode, mode: 0).textSettings.mode == .srcCopy)
        #expect(ControlFontStyle(justification: 1).alignment == .flushDefault)
        #expect(ControlFontStyle(flags: .justification, justification: -1).alignment == .flushRight)
    }

    @Test func aMetaFontBringsItsSizeAndFace() {
        #expect(settings([.font, .size, .face], font: -1, size: 24, face: 2) == TextSettings(mode: .srcOr))
        #expect(settings([.font, .size], font: -2, size: 24).size == 11)
        #expect(settings(.font, font: -3).face == 1 && settings(.font, font: -5).size == 9)
        let added = settings([.font, .face, .addsSize, .addsToMetaFont], font: -3, size: 2, face: 2)
        #expect(added.size == 13 && added.face == 3)
        #expect(settings(.themeFont, font: 109).size == 9)
        // kControlUseAllMask flags a family as a theme font too.
        #expect(settings(ControlFontStyle.Flags(rawValue: 0xFF), font: 4, size: 10).font == 4)
    }

    private let area = Rect(top: 0, left: 0, bottom: 40, right: 120)

    /// The columns with ink, and the colors there are.
    private func drawn(_ kind: ControlKind, _ style: ControlFontStyle) -> (columns: [Int16], colors: Set<RGBColor>) {
        let pixels = PixelBuffer(bounds: area, format: .argb32)
        pixels.fill(area, with: pixels.value(for: .white))
        let control = Control(kind: kind, bounds: area.insetBy(dh: 4, dv: 4))
        control.text = Array("ab".utf8)
        control.fontStyle = style
        control.draw(in: Port(pixels: pixels))
        var columns: Set<Int16> = [], colors: Set<RGBColor> = []
        for v in Int16(6) ..< 34 {
            for h in Int16(6) ..< 114 {
                guard let color = pixels.color(at: Point(v: v, h: h)), color != .white else { continue }
                columns.insert(h)
                colors.insert(color)
            }
        }
        return (columns.sorted(), colors)
    }

    @Test(arguments: [ControlKind.staticText, .editText(isPassword: false), .scrollingText(autoScrolls: true)])
    func textIsSetAsAsked(_ kind: ControlKind) throws {
        let left = try #require(drawn(kind, ControlFontStyle()).columns.first)
        let center = try #require(drawn(kind, ControlFontStyle(flags: .justification, justification: 1)).columns.first)
        let right = drawn(kind, ControlFontStyle(flags: .justification, justification: -1)).columns
        #expect(left < 20 && center > 40 && center < 70 && (right.first ?? 0) > 80)
        let large = drawn(kind, ControlFontStyle(flags: .size, size: 24)).columns, plain = drawn(kind, ControlFontStyle()).columns
        #expect(try #require(large.last) > #require(plain.last))
    }

    @Test func theOwnersFontIsUsedWithoutAStyle() {
        let port = Port(portRect: area)
        port.text = TextSettings(font: 4, face: 1, size: 18, mode: .srcCopy)
        let control = Control(kind: .checkBox, bounds: area)
        #expect(control.textSettings(in: port) == TextSettings(mode: .srcOr))
        control.usesOwnersFont = true
        #expect(control.textSettings(in: port) == port.text)
        control.fontStyle = ControlFontStyle(flags: .size, size: 9)
        #expect(control.textSettings(in: port).size == 9 && control.textSettings(in: port).font == 0)
    }

    @Test func onlyStaticTextIsColored() {
        let red = RGBColor(red: 0xFFFF, green: 0, blue: 0), blue = RGBColor(red: 0, green: 0, blue: 0xFFFF)
        let style = ControlFontStyle(flags: [.foreColor, .backColor], foreColor: red, backColor: blue)
        let colors = drawn(.staticText, style).colors
        #expect(colors.contains(red) && colors.contains(blue))
        let others = drawn(.editText(isPassword: false), style).colors
        #expect(!others.contains(red) && !others.contains(blue))
    }
}
