import Testing
import CQuickDraw
import GraphiteCore
import GraphiteText
@testable import GraphiteQuickDrawABI

private typealias CRect = CQuickDraw.Rect

/// A world that is the current port while the body runs, erased to white.
private func withWorld(_ body: () throws -> Void) throws {
    var bounds = CRect(top: 0, left: 0, bottom: 40, right: 200)
    var world: GWorldPtr?
    try #require(NewGWorld(&world, 32, &bounds, nil, nil, 0) == 0)
    let port = try #require(world)
    SetGWorld(port, nil)
    defer { DisposeGWorld(port) }
    EraseRect(&bounds)
    try body()
}

private func style() throws -> OpaquePointer {
    var made: OpaquePointer?
    try #require(ATSUCreateStyle(&made) == 0)
    return try #require(made)
}

private func set<Value>(_ style: OpaquePointer?, _ tag: UInt32, _ value: Value, size: Int = MemoryLayout<Value>.size) -> Int32 {
    withUnsafePointer(to: value) { value in
        var tag = tag, size = UInt(size), pointer: UnsafeRawPointer? = UnsafeRawPointer(value)
        return ATSUSetAttributes(style, 1, &tag, &size, &pointer)
    }
}

private func all(_ style: OpaquePointer?) -> [String] {
    var info = [ATSUAttributeInfo](repeating: ATSUAttributeInfo(), count: 80), count: UInt = 77
    guard ATSUGetAllAttributes(style, &info, 80, &count) == 0 else { return ["error"] }
    return info.prefix(Int(count)).map { "\($0.fTag)/\($0.fValueSize)" }
}

/// What a layout's routine was given and answered.
private nonisolated(unsafe) var reentered: (layout: OpaquePointer?, status: Int32, refCon: UInt32) = (nil, 0, 0)

/// A layout of text in one style while the body runs.
private func withLayout(_ text: String, _ style: OpaquePointer, _ body: (OpaquePointer, Int) throws -> Void) throws {
    let characters = Array(text.utf16)
    try characters.withUnsafeBufferPointer { buffer in
        var layout: OpaquePointer?, length = UInt(buffer.count), styles: OpaquePointer? = style
        try #require(ATSUCreateTextLayoutWithTextPtr(buffer.baseAddress, 0, length, length, 1, &length, &styles, &layout) == 0)
        defer { #expect(ATSUDisposeTextLayout(layout) == 0) }
        try body(try #require(layout), buffer.count)
    }
}

/// The world's pixels that aren't white, and their bounds.
private func ink() -> (count: Int, top: Int, left: Int, bottom: Int, right: Int) {
    var found = (count: 0, top: 99, left: 999, bottom: 0, right: 0), color = CQuickDraw.RGBColor()
    for y in 0 ..< 40 {
        for x in 0 ..< 200 {
            GetCPixel(Int16(x), Int16(y), &color)
            guard (color.red, color.green, color.blue) != (0xFFFF, 0xFFFF, 0xFFFF) else { continue }
            found = (found.count + 1, min(found.top, y), min(found.left, x), max(found.bottom, y + 1), max(found.right, x + 1))
        }
    }
    return found
}

private let textStart = UInt(UInt32.max), textEnd = UInt(UInt32.max)

extension QuickDrawTests {

    /// The statuses and values of objects are Mac OS X 10.5.8's
    /// (ReferenceTests/Carbon/ATSUI-macos-10.5.8-ppc.txt).
    @Suite struct ATSUIAPITests {

        @Test func styles() throws {
            #expect(ATSUCreateStyle(nil) == -50)
            #expect(ATSUDisposeStyle(nil) == -50)
            let one = try style(), two = try style()
            var isEmpty = QDStoredBoolean(false)
            #expect(ATSUStyleIsEmpty(one, &isEmpty) == 0 && boolean(isEmpty) == boolean(true))

            var size: Int32 = 0, actual: UInt = 77
            #expect(ATSUGetAttribute(one, 262, 4, &size, &actual) == -8801 && size == 13 << 16 && actual == 4)
            #expect(ATSUGetAttribute(one, 40000, 4, &size, &actual) == -8799)
            #expect(set(one, 262, Int32(24 << 16)) == 0)
            #expect(set(one, 256, UInt8(1)) == 0)
            #expect(set(one, 262, Int16(1)) == -8798)
            #expect(set(one, 300, Int32(1)) == -8799)
            #expect(ATSUSetAttributes(one, 0, nil, nil, nil) == -50)
            #expect(all(one) == ["256/1", "262/4"])

            var comparison: UInt16 = 77
            #expect(ATSUCompareStyles(one, two, &comparison) == 0 && comparison == 1)
            #expect(ATSUCompareStyles(two, one, &comparison) == 0 && comparison == 3)
            #expect(ATSUSetStyleRefCon(two, 222) == 0)
            #expect(ATSUCopyAttributes(one, two) == 0 && all(two) == ["256/1", "262/4"])
            var refCon: UInt = 0
            #expect(ATSUGetStyleRefCon(two, &refCon) == 0 && refCon == 222)

            var tag: UInt32 = 256
            #expect(ATSUClearAttributes(two, 1, &tag) == 0 && all(two) == ["262/4"])
            #expect(ATSUClearAttributes(two, 0xFFFF_FFFF, nil) == 0 && all(two).isEmpty)

            #expect(ATSUDisposeStyle(one) == 0 && ATSUDisposeStyle(two) == 0)
            #expect(ATSUDisposeStyle(one) == -8791)
        }

        @Test func featuresAndVariations() throws {
            let style = try style()
            defer { ATSUDisposeStyle(style) }
            let types: [UInt16] = [3, 1, 1], selectors: [UInt16] = [4, 2, 6]
            #expect(ATSUSetFontFeatures(style, 3, types, selectors) == 0)
            var found = [UInt16](repeating: 0, count: 2), count: UInt = 0
            #expect(ATSUGetAllFontFeatures(style, 2, &found, nil, &count) == 0 && count == 3 && found == [1, 1])
            var type: UInt16 = 77, selector: UInt16 = 77
            #expect(ATSUGetFontFeature(style, 9, &type, &selector) == -50 && selector == 77)
            #expect(ATSUClearFontFeatures(style, 0xFFFF_FFFF, nil, nil) == 0)
            #expect(ATSUGetAllFontFeatures(style, 0, nil, nil, &count) == 0 && count == 0)

            let axes: [UInt32] = [0x7767_6874, 0x7764_7468], values: [Int32] = [2 << 16, 1 << 16]
            #expect(ATSUSetVariations(style, 2, axes, values) == 0)
            var value: Int32 = 0
            #expect(ATSUGetFontVariationValue(style, 0x7767_6874, &value) == 0 && value == 2 << 16)
            #expect(ATSUGetFontVariationValue(style, 1, &value) == -8801)
        }

        @Test func layoutsAndRuns() throws {
            let one = try style(), two = try style()
            defer { ATSUDisposeStyle(one); ATSUDisposeStyle(two) }
            var layout: OpaquePointer?
            #expect(ATSUCreateTextLayout(&layout) == 0)
            #expect(ATSUSetRunStyle(layout, one, textStart, textEnd) == -8790)
            let characters = [UInt16](repeating: 0x41, count: 20)
            characters.withUnsafeBufferPointer { text in
                #expect(ATSUSetTextPointerLocation(layout, text.baseAddress, 2, 16, 20) == 0)
                var found: OpaquePointer?, start: UInt = 77, length: UInt = 77
                #expect(ATSUSetRunStyle(layout, one, textStart, textEnd) == 0)
                #expect(ATSUSetRunStyle(layout, two, 6, 4) == 0)
                #expect(ATSUGetRunStyle(layout, 7, &found, &start, &length) == 0 && found == two && start == 6 && length == 4)
                #expect(ATSUGetRunStyle(layout, 10, &found, &start, &length) == 0 && found == one && start == 10 && length == 8)
                #expect(ATSUGetRunStyle(layout, 0, &found, &start, &length) == -8792)
                #expect(ATSUSetRunStyle(layout, nil, 2, 4) == -8791)
                #expect(ATSUSetRunStyle(layout, one, 0, 4) == -8792)

                var address: UnsafeMutableRawPointer?, total: UInt = 0, isHandle = QDStoredBoolean(true)
                #expect(ATSUGetTextLocation(layout, &address, &isHandle, &start, &length, &total) == 0)
                #expect(UnsafeRawPointer(address) == UnsafeRawPointer(text.baseAddress) && boolean(isHandle) == boolean(false))
                #expect(start == 2 && length == 16 && total == 20)

                // Run lengths past the text's end give a layout and an error.
                var past: OpaquePointer?, runLength: UInt = 30, style: OpaquePointer? = one
                #expect(ATSUCreateTextLayoutWithTextPtr(text.baseAddress, 0, 20, 20, 1, &runLength, &style, &past) != 0)
                #expect(past != nil && ATSUDisposeTextLayout(past) == 0)
            }
            #expect(ATSUDisposeTextLayout(layout) == 0)
            #expect(ATSUDisposeTextLayout(layout) == -8790)
        }

        @Test func controlsAndTabs() throws {
            let style = try style()
            defer { ATSUDisposeStyle(style) }
            try withLayout("Some text", style) { layout, _ in
                var width: Int32 = 100 << 16, size: UInt = 4, tag: UInt32 = 1, actual: UInt = 0
                withUnsafePointer(to: width) { value in
                    var pointer: UnsafeRawPointer? = UnsafeRawPointer(value)
                    #expect(ATSUSetLayoutControls(layout, 1, &tag, &size, &pointer) == 0)
                }
                width = 0
                #expect(ATSUGetLayoutControl(layout, 1, 4, &width, &actual) == 0 && width == 100 << 16)
                #expect(ATSUGetLineControl(layout, 0, 1, 4, &width, &actual) == -8801 && width == 100 << 16)
                #expect(ATSUClearLayoutControls(layout, 0xFFFF_FFFF, nil) == 0)
                #expect(ATSUGetLayoutControl(layout, 1, 4, &width, &actual) == -8801 && width == 0)

                let tabs = [ATSUTab(tabPosition: 50 << 16, tabType: 0), ATSUTab(tabPosition: 90 << 16, tabType: 0)]
                #expect(ATSUSetTabArray(layout, tabs, 2) == 0)
                var found = [ATSUTab(tabPosition: 0, tabType: 0)], count: UInt = 0
                #expect(ATSUGetTabArray(layout, 1, &found, &count) == 0 && count == 2 && found[0].tabPosition == 50 << 16)
            }
        }

        @Test func fallbacks() {
            var made: OpaquePointer?, font: UInt32 = 0xFFFF, method: UInt16 = 77, count: UInt = 77
            #expect(ATSUCreateFontFallbacks(&made) == 0)
            #expect(ATSUSetObjFontFallbacks(made, 1, &font, 1) == -8796)
            #expect(ATSUGetObjFontFallbacks(made, 0, nil, &method, &count) == 0 && count == 0)
            #expect(ATSUDisposeFontFallbacks(made) == 0)
            #expect(ATSUDisposeFontFallbacks(made) == -50)
            #expect(ATSUSetFontFallbacks(1, &font, 1) == 0)
            #expect(ATSUGetFontFallbacks(0, nil, &method, &count) == 0 && count == 0)
        }

        @Test func installedFontsAreFoundByNameAndFamily() {
            var count: UInt = 0, font: UInt32 = 0
            #expect(ATSUFontCount(nil) == -50)
            #expect(ATSUFontCount(&count) == 0)
            #expect(ATSUCountFontNames(0xFFFF, &count) == -8796)
            #expect(ATSUFindFontFromName("No Such Font", 12, 4, 1, 0xFFFF_FFFF, 0xFFFF_FFFF, &font) == -8796 && font == 0)
            guard ATSUGetFontIDs(&font, 1, &count) == 0, count > 0 else { return }

            var family: Int16 = 0, style: UInt8 = 0, same: UInt32 = 0
            #expect(ATSUFontIDtoFOND(font, &family, &style) == 0)
            #expect(ATSUFONDtoFontID(family, style, &same) == 0 && same != 0)
            // The full name finds a font that has it.
            var name = [CChar](repeating: 0, count: 256), length: UInt = 0, index: UInt = 0
            guard ATSUFindFontName(font, 4, 3, 0xFFFF_FFFF, 0xFFFF_FFFF, 256, &name, &length, &index) == 0 else { return }
            if ATSUFindFontFromName(name, length, 4, 3, 0xFFFF_FFFF, 0xFFFF_FFFF, &same) == 0 {
                var other = [CChar](repeating: 0, count: 256), otherLength: UInt = 0
                #expect(ATSUFindFontName(same, 4, 3, 0xFFFF_FFFF, 0xFFFF_FFFF, 256, &other, &otherLength, nil) == 0)
            }
        }

        @Test func drawsWhatItMeasures() throws {
            let style = try style()
            defer { ATSUDisposeStyle(style) }
            #expect(set(style, 262, Int32(20 << 16)) == 0)
            try withWorld {
                try withLayout("Hilt", style) { layout, count in
                    var before: Int32 = 0, after: Int32 = 0, ascent: Int32 = 0, descent: Int32 = 0
                    #expect(ATSUGetUnjustifiedBounds(layout, textStart, textEnd, &before, &after, &ascent, &descent) == 0)
                    #expect(after > 0 && ascent > 0)

                    #expect(ATSUDrawText(layout, textStart, textEnd, 10 << 16, 30 << 16) == 0)
                    let drawn = ink()
                    #expect(drawn.count > 20)
                    var image = CRect()
                    #expect(ATSUMeasureTextImage(layout, textStart, textEnd, 10 << 16, 30 << 16, &image) == 0)
                    #expect(drawn.top >= Int(image.top) && drawn.left >= Int(image.left))
                    #expect(drawn.bottom <= Int(image.bottom) && drawn.right <= Int(image.right))
                    #expect(ATSUDrawText(layout, 0, 9, 0, 0) == -8792)

                    // At the pen, the same pixels again.
                    var all = CRect(top: 0, left: 0, bottom: 40, right: 200)
                    EraseRect(&all)
                    MoveTo(10, 30)
                    #expect(ATSUDrawText(layout, textStart, textEnd, -1, -1) == 0)
                    #expect(ink() == drawn)
                    // And the two halves of the line make the whole.
                    EraseRect(&all)
                    #expect(ATSUDrawText(layout, 0, 2, 10 << 16, 30 << 16) == 0 && ATSUDrawText(layout, 2, 2, 10 << 16, 30 << 16) == 0)
                    #expect(ink() == drawn)
                }
            }
        }

        @Test func drawsInTheStylesColor() throws {
            let style = try style()
            defer { ATSUDisposeStyle(style) }
            #expect(set(style, 262, Int32(24 << 16)) == 0)
            #expect(set(style, 263, CQuickDraw.RGBColor(red: 0xFFFF, green: 0, blue: 0)) == 0)
            try withWorld {
                try withLayout("HHH", style) { layout, _ in
                    #expect(ATSUDrawText(layout, textStart, textEnd, 5 << 16, 30 << 16) == 0)
                    var color = CQuickDraw.RGBColor(), solid = 0, others = 0
                    for y in 0 ..< Int16(40) {
                        for x in 0 ..< Int16(200) {
                            GetCPixel(x, y, &color)
                            if (color.red, color.green, color.blue) == (0xFFFF, 0, 0) { solid += 1 }
                            if color.red != 0xFFFF || color.green != color.blue { others += 1 }
                        }
                    }
                    #expect(solid > 0 && others == 0)
                }
            }
        }

        @Test func highlightingInvertsAndUnhighlightingUndoesIt() throws {
            let style = try style()
            defer { ATSUDisposeStyle(style) }
            try withWorld {
                try withLayout("Text", style) { layout, _ in
                    #expect(ATSUDrawText(layout, textStart, textEnd, 10 << 16, 30 << 16) == 0)
                    let drawn = ink()
                    #expect(ATSUHighlightText(layout, 10 << 16, 30 << 16, textStart, textEnd) == 0)
                    #expect(ink().count > drawn.count)
                    #expect(ATSUUnhighlightText(layout, 10 << 16, 30 << 16, textStart, textEnd) == 0)
                    #expect(ink() == drawn)

                    // Drawn anew on a color.
                    #expect(ATSUSetHighlightingMethod(layout, 1, nil) == -50)
                    var data = ATSUUnhighlightData()
                    data.dataType = 0
                    data.unhighlightData.backgroundColor = ATSURGBAlphaColor(red: 1, green: 1, blue: 1, alpha: 1)
                    #expect(ATSUSetHighlightingMethod(layout, 1, &data) == 0)
                    #expect(ATSUHighlightText(layout, 10 << 16, 30 << 16, textStart, textEnd) == 0)
                    #expect(ATSUUnhighlightText(layout, 10 << 16, 30 << 16, textStart, textEnd) == 0)
                    #expect(ink() == drawn)

                    let region = NewRgn()
                    defer { DisposeRgn(region) }
                    #expect(ATSUGetTextHighlight(layout, 10 << 16, 30 << 16, textStart, 0, region) == 0)
                    #expect(EmptyRgn(region) == boolean(true))
                    #expect(ATSUGetTextHighlight(layout, 10 << 16, 30 << 16, textStart, textEnd, region) == 0)
                    #expect(EmptyRgn(region) == boolean(false))
                }
            }
        }

        @Test func breaksLinesAndMovesCarets() throws {
            let style = try style()
            defer { ATSUDisposeStyle(style) }
            try withLayout("one two three", style) { layout, count in
                var first: Int32 = 0
                #expect(ATSUGetUnjustifiedBounds(layout, 0, 7, nil, &first, nil, nil) == 0)
                var lineBreak: UInt = 0
                #expect(ATSUBreakLine(layout, 0, first + (2 << 16), boolean(true), &lineBreak) == 0 && lineBreak == 8)
                var breaks = [UInt](repeating: 0, count: 4), found: UInt = 0
                #expect(ATSUGetSoftLineBreaks(layout, textStart, textEnd, 4, &breaks, &found) == 0 && found == 1 && breaks[0] == 8)
                #expect(ATSUClearSoftLineBreaks(layout, textStart, textEnd) == 0)
                #expect(ATSUGetSoftLineBreaks(layout, textStart, textEnd, 4, &breaks, &found) == 0 && found == 0)
                #expect(ATSUBatchBreakLines(layout, textStart, textEnd, first + (2 << 16), &found) == 0 && found == 1)
                #expect(ATSUClearSoftLineBreaks(layout, textStart, textEnd) == 0)

                var next: UInt = 0
                #expect(ATSUNextCursorPosition(layout, 0, 0, &next) == 0 && next == 1)
                #expect(ATSUPreviousCursorPosition(layout, 1, 0, &next) == 0 && next == 0)
                #expect(ATSUNextCursorPosition(layout, 0, 9, &next) == -50)

                var caret = ATSUCaret(), second = ATSUCaret(), isSplit = QDStoredBoolean(true)
                #expect(ATSUOffsetToPosition(layout, 4, boolean(true), &caret, &second, &isSplit) == 0)
                #expect(boolean(isSplit) == boolean(false) && caret.fX == second.fX && caret.fX > 0)
                // A point just right of an offset's caret is at it.
                var offset: UInt = 0, isLeading = QDStoredBoolean(false), other: UInt = 0
                #expect(ATSUPositionToOffset(layout, caret.fX + (1 << 16), 0, &offset, &isLeading, &other) == 0)
                #expect(offset == 4 && boolean(isLeading) == boolean(true) && other == 5)
            }
        }

        @Test func glyphsOfALayout() throws {
            let style = try style()
            defer { ATSUDisposeStyle(style) }
            try withLayout("abc", style) { layout, _ in
                var size: UInt = 0
                #expect(ATSUGetGlyphInfo(layout, textStart, textEnd, &size, nil) == 0)
                let word = MemoryLayout<UInt>.size
                #expect(Int(size) == 2 * word + 3 * (20 + 2 * word))
                let memory = UnsafeMutableRawPointer.allocate(byteCount: Int(size), alignment: 8)
                defer { memory.deallocate() }
                let info = memory.assumingMemoryBound(to: ATSUGlyphInfoArray.self)
                var small = size - 1
                #expect(ATSUGetGlyphInfo(layout, textStart, textEnd, &small, info) == -210)
                #expect(ATSUGetGlyphInfo(layout, textStart, textEnd, &size, info) == 0)
                #expect(info.pointee.layout == layout && info.pointee.numGlyphs == 3)
                #expect(info.pointee.glyphs.style == style && info.pointee.glyphs.charIndex == 0)
                try withWorld {
                    #expect(ATSUDrawText(layout, textStart, textEnd, 10 << 16, 30 << 16) == 0)
                    let drawn = ink()
                    var all = CRect(top: 0, left: 0, bottom: 40, right: 200)
                    EraseRect(&all)
                    #expect(ATSUDrawGlyphInfo(info, QDFloatPoint(x: 10, y: 30)) == 0)
                    #expect(ink() == drawn && drawn.count > 0)
                }
            }
        }

        @Test func glyphRecordsOfALayout() throws {
            let style = try style()
            defer { ATSUDisposeStyle(style) }
            try withLayout("abc", style) { layout, _ in
                var array: UnsafeMutableRawPointer?, count: UInt = 9
                #expect(ATSUDirectGetLayoutDataArrayPtrFromTextLayout(layout, 0, 100, &array, &count) == 0 && count == 4)
                let records = try #require(array).assumingMemoryBound(to: ATSLayoutRecord.self)
                #expect((0 ..< 4).map { records[$0].originalOffset } == [0, 2, 4, 6])
                #expect(records[0].realPos == 0 && records[1].realPos > 0 && records[3].glyphID == 0xFFFF)
                var wrong: UnsafeMutableRawPointer? = UnsafeMutableRawPointer(layout)
                #expect(ATSUDirectReleaseLayoutDataArrayPtr(nil, 100, &wrong) == -50)
                #expect(ATSUDirectReleaseLayoutDataArrayPtr(nil, 100, &array) == 0 && array == nil)
                // The one style, and nothing that would be all 0.
                #expect(ATSUDirectGetLayoutDataArrayPtrFromTextLayout(layout, 0, 4, &array, &count) == 0 && count == 1)
                #expect(array?.load(as: OpaquePointer?.self) == style)
                #expect(ATSUDirectReleaseLayoutDataArrayPtr(nil, 4, &array) == 0)
                for selector: UInt32 in 0 ... 3 {
                    #expect(ATSUDirectGetLayoutDataArrayPtrFromTextLayout(layout, 0, selector, &array, &count) == 0 && array == nil && count == 0)
                }
                #expect(ATSUDirectGetLayoutDataArrayPtrFromTextLayout(layout, 0, 50, nil, &count) == -50)
                #expect(ATSUDirectGetLayoutDataArrayPtrFromTextLayout(layout, 9, 100, nil, &count) == -8792)
                #expect(ATSUDirectGetLayoutDataArrayPtrFromLineRef(layout, 100, boolean(false), nil, &count) == -50)
            }
        }

        @Test func aRoutineMovesGlyphs() throws {
            let style = try style()
            defer { ATSUDisposeStyle(style) }
            try withLayout("ab c", style) { layout, _ in
                var before: Int32 = 0, after: Int32 = 0
                #expect(ATSUGetUnjustifiedBounds(layout, textStart, textEnd, nil, &before, nil, nil) == 0)
                // Spreads the glyphs by 5.
                let routine: ATSUDirectLayoutOperationOverrideProcPtr = { operation, line, _, parameter, status in
                    guard operation == 0x20, parameter == nil else { return -1 }
                    var array: UnsafeMutableRawPointer?, count: UInt = 0
                    guard ATSUDirectGetLayoutDataArrayPtrFromLineRef(line, 100, boolean(false), &array, &count) == 0, let array else { return -1 }
                    let records = array.assumingMemoryBound(to: ATSLayoutRecord.self)
                    for index in 0 ..< Int(count) { records[index].realPos += Int32(index * 5) << 16 }
                    var deltas: UnsafeMutableRawPointer?
                    guard ATSUDirectGetLayoutDataArrayPtrFromLineRef(line, 1, boolean(false), &deltas, nil) == 0, deltas == nil else { return -1 }
                    guard ATSUDirectGetLayoutDataArrayPtrFromLineRef(line, 1, boolean(true), &deltas, nil) == 0, let deltas else { return -1 }
                    deltas.storeBytes(of: 3 << 16, as: Int32.self)
                    var settings: UnsafeMutableRawPointer?, index: UInt16 = 9
                    ATSUDirectGetLayoutDataArrayPtrFromLineRef(line, 4, boolean(false), &settings, nil)
                    guard ATSUDirectAddStyleSettingRef(line, settings?.load(as: OpaquePointer?.self), &index) == 0, index == 0 else { return -1 }
                    status?.pointee = 0
                    return 0
                }
                var specifier = ATSULayoutOperationOverrideSpecifier(operationSelector: 0x20, overrideUPP: routine)
                var tag: UInt32 = 15, size = UInt(MemoryLayout<ATSULayoutOperationOverrideSpecifier>.size)
                try withWorld {
                    #expect(ATSUDrawText(layout, textStart, textEnd, 10 << 16, 30 << 16) == 0)
                    let plain = ink()
                    withUnsafePointer(to: &specifier) { value in
                        var pointer: UnsafeRawPointer? = UnsafeRawPointer(value)
                        #expect(ATSUSetLayoutControls(layout, 1, &tag, &size, &pointer) == 0)
                    }
                    #expect(ATSUGetUnjustifiedBounds(layout, textStart, textEnd, nil, &after, nil, nil) == 0)
                    #expect(after == before + 20 << 16)
                    var all = CRect(top: 0, left: 0, bottom: 40, right: 200)
                    EraseRect(&all)
                    #expect(ATSUDrawText(layout, textStart, textEnd, 10 << 16, 30 << 16) == 0)
                    let spread = ink()
                    #expect(spread.left == plain.left && spread.right == plain.right + 15)
                }
            }
        }

        @Test func aRoutineMayNotLayOutAgain() throws {
            let style = try style()
            defer { ATSUDisposeStyle(style) }
            try withLayout("abc", style) { layout, _ in
                let routine: ATSUDirectLayoutOperationOverrideProcPtr = { _, line, refCon, _, _ in
                    var array: UnsafeMutableRawPointer?
                    ATSUDirectGetLayoutDataArrayPtrFromLineRef(line, 100, boolean(false), &array, nil)
                    let layout = reentered.layout
                    reentered.status = ATSUDrawText(layout, textStart, textEnd, 0, 0)
                    reentered.refCon = refCon
                    return 0
                }
                var specifier = ATSULayoutOperationOverrideSpecifier(operationSelector: 0x20, overrideUPP: routine)
                var tag: UInt32 = 15, size = UInt(MemoryLayout<ATSULayoutOperationOverrideSpecifier>.size)
                withUnsafePointer(to: &specifier) { value in
                    var pointer: UnsafeRawPointer? = UnsafeRawPointer(value)
                    #expect(ATSUSetLayoutControls(layout, 1, &tag, &size, &pointer) == 0)
                }
                ATSUSetTextLayoutRefCon(layout, 77)
                reentered.layout = layout
                #expect(ATSUGetUnjustifiedBounds(layout, textStart, textEnd, nil, nil, nil, nil) == 0)
                #expect(reentered.status == -8904 && reentered.refCon == 77)
            }
        }

        @Test func stylesGoThroughAHandlesBytes() throws {
            let one = try style(), two = try style()
            defer { ATSUDisposeStyle(one); ATSUDisposeStyle(two) }
            #expect(set(one, 262, Int32(30 << 16)) == 0)
            var size: UInt = 0
            #expect(GraphiteATSUCopyStyleData(one, nil, 0, &size) == 0 && size > 20)
            var bytes = [UInt8](repeating: 0, count: Int(size))
            #expect(GraphiteATSUCopyStyleData(one, &bytes, size - 1, nil) == -210)
            #expect(GraphiteATSUCopyStyleData(one, &bytes, size, nil) == 0)
            #expect(GraphiteATSUPasteStyleData(two, bytes, size) == 0)
            var points: Int32 = 0
            #expect(ATSUGetAttribute(two, 262, 4, &points, nil) == 0 && points == 30 << 16)
            #expect(GraphiteATSUPasteStyleData(two, bytes, 10) != 0)
            #expect(GraphiteATSUPasteStyleData(two, nil, 0) == -50)
            #expect(GraphiteATSUCopyStyleData(nil, nil, 0, &size) == -50)
        }

        @Test func stylesGoThroughAStream() throws {
            let one = try style(), two = try style()
            defer { ATSUDisposeStyle(one); ATSUDisposeStyle(two) }
            #expect(set(one, 262, Int32(30 << 16)) == 0)
            let format: UInt32 = ATSUStyledText.format
            var run = ATSUStyleRunInfo(runLength: 5, styleObjectIndex: 0), size: UInt = 0, styles: OpaquePointer? = one
            #expect(ATSUFlattenStyleRunsToStream(1, 0, 1, &run, 1, &styles, 0, nil, &size) == -8901)
            #expect(ATSUFlattenStyleRunsToStream(format, 0, 1, &run, 1, &styles, 0, nil, &size) == 0 && size > 0)
            var stream = [UInt8](repeating: 0, count: Int(size))
            #expect(ATSUFlattenStyleRunsToStream(format, 0, 1, &run, 1, &styles, size - 1, &stream, &size) == -8903)
            #expect(ATSUFlattenStyleRunsToStream(format, 0, 1, &run, 1, &styles, size, &stream, &size) == 0)

            var runs: UInt = 0, count: UInt = 0
            run = ATSUStyleRunInfo()
            styles = two
            #expect(ATSUUnflattenStyleRunsFromStream(format, 0, size, stream, 1, 1, &run, &styles, &runs, &count) == 0)
            #expect(runs == 1 && count == 1 && run.runLength == 5)
            var points: Int32 = 0
            #expect(ATSUGetAttribute(two, 262, 4, &points, nil) == 0 && points == 30 << 16)
        }

        @Test func routinesAreTheirOwnAddresses() {
            let close = NewATSQuadraticClosePathUPP { $0?.assumingMemoryBound(to: Int32.self).pointee = 5; return 7 }
            var value: Int32 = 0
            #expect(InvokeATSQuadraticClosePathUPP(&value, close) == 7 && value == 5)
            DisposeATSQuadraticClosePathUPP(close)
        }
    }
}
