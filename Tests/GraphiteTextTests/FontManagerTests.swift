import Testing
import GraphiteCore
import GraphiteText

/// What Mac OS X 10.5.8 and Mac OS 9.2.2 answered
/// (ReferenceTests/Carbon/FontManager-macos-10.5.8-ppc.txt), asked of the
/// built-in font, which every style is made from.
@Suite struct FontManagerTests {

    let manager = FontManager(fonts: FontRegistry())

    @Test func theSwitchesStartOff() {
        #expect(!manager.outlinePreferred)
        #expect(!manager.preserveGlyph)
        manager.outlinePreferred = true
        manager.preserveGlyph = true
        #expect(manager.outlinePreferred)
        #expect(manager.preserveGlyph)
    }

    @Test func textIsAntiAliasedFromTwelvePoints() {
        #expect(manager.antiAliasing == (true, 12))
        manager.setAntiAliasing(enabled: false, minimumSize: 9)
        #expect(manager.antiAliasing == (false, 9))
    }

    @Test func aBitmapFontHasItsStrikesSize() {
        #expect(manager.realFont(family: 0, size: 12))
        #expect(!manager.realFont(family: 0, size: 37))
        #expect(!manager.isOutline(family: 0))
    }

    @Test func aNumberNoFamilyHasIsNoRealFont() {
        #expect(!manager.realFont(family: 12345, size: 12))
        // FMSwapFont and FetchFontInfo answer for one all the same.
        #expect(manager.swapFont(family: 12345, size: 24, style: []).ascent > 0)
        #expect(manager.fontInfo(family: 12345, size: 24).ascent > 0)
    }

    private func swap(_ style: TextStyle) -> [Int] {
        let output = manager.swapFont(family: 0, size: 12, style: style)
        return [Int(output.boldPixels), Int(output.italicPixels), Int(output.underlineOffset), Int(output.underlineShadow),
                Int(output.underlineThickness), Int(output.shadowPixels), Int(output.extra), Int(output.curStyle.rawValue)]
    }

    @Test func swapFontCountsWhatQuickDrawMustMake() {
        //                                       bold italic ulOffset ulShadow ulThick shadow extra curStyle
        #expect(swap([]) ==                      [0, 0, 0, 0, 0, 0, 0, 0])
        #expect(swap(.bold) ==                   [1, 0, 0, 0, 0, 0, 1, 1])
        #expect(swap([.bold, .italic]) ==        [1, 0, 0, 0, 0, 0, 1, 3])
        #expect(swap(.underline) ==              [0, 0, 1, 1, 1, 0, 0, 4])
        #expect(swap(.shadow) ==                 [0, 0, 0, 0, 0, 2, 2, 16])
        #expect(swap(.outline) ==                [0, 0, 0, 0, 0, 1, 2, 8])
        #expect(swap([.outline, .shadow]) ==     [0, 0, 0, 0, 0, 3, 3, 24])
        #expect(swap(.condense) ==               [0, 0, 0, 0, 0, 0, -2, 32])
        #expect(swap(.extend) ==                 [0, 0, 0, 0, 0, 0, 2, 64])
        #expect(swap(TextStyle(rawValue: 124)) == [0, 0, 1, 1, 1, 3, 3, 124])
    }

    @Test func swapFontLeavesNoScale() {
        let output = manager.swapFont(family: 0, size: 12, style: [])
        #expect(output.numer == Point(v: 256, h: 256))
        #expect(output.denom == Point(v: 256, h: 256))
        let bytes = output.classicBytes(fontHandle: 0x1234_5678)
        #expect(bytes.count == 26)
        #expect(Array(bytes[0 ..< 6]) == [0, 0, 0x12, 0x34, 0x56, 0x78])
        #expect(Array(bytes[18...]) == [1, 0, 1, 0, 1, 0, 1, 0])
    }

    @Test func theWidthTableHasEachCharactersWidth() {
        let table = manager.widthTable(family: 0, size: 12)
        #expect(table.widths.count == 256)
        #expect(table.widths[0x41].rawValue > 0)
        #expect(table.widths[0x41].rawValue & 0xFFFF == 0)
        let bytes = table.classicBytes()
        #expect(bytes.count == 2048)
        // The record is 1072 bytes: fSize is at 1038, aSize at 1068 and tabSize at 1070.
        #expect(Array(bytes[1038 ..< 1040]) == [0, 12])
        #expect(Array(bytes[1068 ..< 1072]) == [0, 12, 8, 0])
        #expect(Array(bytes[0x41 * 4 ..< 0x41 * 4 + 2]) == [UInt8(table.widths[0x41].rawValue >> 24), UInt8(table.widths[0x41].rawValue >> 16 & 0xFF)])
    }

    @Test func outlineMetricsNeedOutlines() {
        #expect(manager.outlineMetrics("Ag".unicodeScalars, family: 0, size: 12) == nil)
    }

    @Test func textWithNoInkHasNoBounds() {
        #expect(manager.textBounds("".unicodeScalars, family: 0, size: 12) == .zero)
        #expect(manager.textBounds(" ".unicodeScalars, family: 0, size: 12) == .zero)
        let bounds = manager.textBounds("Ag".unicodeScalars, family: 0, size: 12)
        #expect(bounds.top < 0)
        #expect(bounds.bottom > 0)
        #expect(bounds.right > bounds.left)
    }

    @Test func aTablesBytesMustAllBeInIt() throws {
        // 'head' is 54 bytes.
        #expect(try FontManager.tableRange(size: 54, offset: 12, length: 4) == 12 ..< 16)
        #expect(try FontManager.tableRange(size: 54, offset: 0, length: 54) == 0 ..< 54)
        #expect(throws: MacError.parameter) { try FontManager.tableRange(size: 54, offset: 0, length: 64) }
        #expect(throws: MacError.parameter) { try FontManager.tableRange(size: 54, offset: 50, length: 20) }
        #expect(throws: MacError.parameter) { try FontManager.tableRange(size: 54, offset: 500, length: 20) }
    }

    @Test func theFormatIsTheOutlines() {
        #expect(FontManager.format(scalerType: "OTTO") == "typ1")
        #expect(FontManager.format(scalerType: "true") == "true")
        #expect(FontManager.format(scalerType: FourCharCode(rawValue: 0x0001_0000)) == "true")
    }

    #if FreeType
    static let finder = FontFinder()
    static let outline = finder.fonts.first { $0.index == 0 && $0.path.lowercased().hasSuffix(".ttf") && TextStyle(styleName: $0.style).isEmpty }

    /// Needs a font on the machine.
    @Test(.enabled(if: Self.outline != nil)) func outlineBoxesAreMeasuredUpFromTheBaseline() throws {
        let entry = try #require(Self.outline)
        let registry = FontRegistry()
        let family = registry.register(try FreeTypeFace(path: entry.path, index: entry.index))
        let manager = FontManager(fonts: registry)
        #expect(manager.isOutline(family: family))
        #expect(manager.realFont(family: family, size: 37))
        let metrics = try #require(manager.outlineMetrics("Ag".unicodeScalars, family: family, size: 24))
        #expect(metrics.bounds.count == 2)
        for box in metrics.bounds {
            #expect(box.left == 0)
            #expect(box.top <= box.bottom)
            #expect(box.right >= 0)
        }
        #expect(metrics.yMax == metrics.bounds.map(\.bottom).max())
        #expect(metrics.yMin == metrics.bounds.map(\.top).min())
        #expect(metrics.leftSideBearings.allSatisfy { $0.rawValue & 0xFFFF == 0 })
        // Twice the size by numer over denom is the size doubled.
        let doubled = try #require(manager.outlineMetrics("A".unicodeScalars, family: family, size: 12, numer: Point(v: 2, h: 2)))
        #expect(doubled.bounds[0] == metrics.bounds[0])
    }
    #endif
}
