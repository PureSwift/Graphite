import Testing
import CQuickDraw
import GraphiteCore
import GraphiteText
@testable import GraphiteQuickDrawABI

private typealias CRect = CQuickDraw.Rect
private typealias CPoint = CQuickDraw.Point

/// A world that is the current port while the body runs.
private func withWorld(_ body: (CGrafPtr) throws -> Void) throws {
    var bounds = CRect(top: 0, left: 0, bottom: 20, right: 100)
    var world: GWorldPtr?
    try #require(NewGWorld(&world, 32, &bounds, nil, nil, 0) == 0)
    let port = try #require(world)
    SetGWorld(port, nil)
    defer { DisposeGWorld(port) }
    try body(port)
}

private func pascal(_ text: String) -> [UInt8] { [UInt8(text.utf8.count)] + Array(text.utf8) }

private func string(_ bytes: [UInt8]) -> String { String(decoding: bytes[1 ... Int(bytes[0])], as: UTF8.self) }

private func name(of family: Int16) -> String {
    var name = [UInt8](repeating: 0xFF, count: 256)
    GetFontName(family, &name)
    return string(name)
}

/// A number no family has.
private let unknown: Int16 = 31999

extension QuickDrawTests {

    /// What Mac OS X 10.5.8 answered, but for the numbers of its own fonts
    /// (ReferenceTests/Carbon/FontManager-macos-10.5.8-ppc.txt).
    @Suite struct FontManagerAPITests {

        @Test func familiesHaveNamesAndNumbers() {
            var number: Int16 = -5
            GetFNum(pascal("Times"), &number)
            #expect(number == 20)
            GetFNum(pascal("geneva"), &number)
            #expect(number == 3)
            GetFNum(pascal("No Such Font"), &number)
            #expect(number == 0)
            #expect(name(of: 20) == "Times")
            #expect(name(of: GetAppFont()) == "Geneva")
            #expect(FMGetFontFamilyFromName(pascal("Times")) == 20)
            #expect(FMGetFontFamilyFromName(pascal("No Such Font")) == -1)
            #expect(FMGetFontFamilyFromName(pascal("")) == -1)
            var text = [UInt8](repeating: 0xFF, count: 256)
            #expect(FMGetFontFamilyName(20, &text) == 0 && string(text) == "Times")
            #expect(FMGetFontFamilyName(unknown, &text) == -981 && text[0] == 0)
            var encoding: UInt32 = 9
            #expect(FMGetFontFamilyTextEncoding(20, &encoding) == 0 && encoding == 0)
        }

        @Test func aFamilyHasEverySizeOfAnOutlineFont() {
            #expect(RealFont(unknown, 12) == boolean(false))
        }

        @Test func switchesAreReadBack() {
            defer {
                SetOutlinePreferred(boolean(false))
                SetPreserveGlyph(boolean(false))
            }
            #expect(GetOutlinePreferred() == boolean(false))
            SetOutlinePreferred(boolean(true))
            #expect(GetOutlinePreferred() == boolean(true))
            #expect(GetPreserveGlyph() == boolean(false))
            SetPreserveGlyph(boolean(true))
            #expect(GetPreserveGlyph() == boolean(true))
        }

        @Test func swapsAFontForWhatDrawingItTakes() throws {
            var input = FMInput()
            input.size = 12
            input.numer = CPoint(v: 1, h: 1)
            input.denom = CPoint(v: 1, h: 1)
            let plain = try #require(FMSwapFont(&input)).pointee
            #expect(plain.errNum == 0 && plain.fontHandle == nil)
            #expect(plain.boldPixels == 0 && plain.extra == 0 && plain.curStyle == 0 && plain.ascent > 0)
            #expect(plain.numer.v == 256 && plain.denom.h == 256)
            input.face = 4 | 8 | 16
            let styled = try #require(FMSwapFont(&input)).pointee
            #expect(styled.ulOffset == 1 && styled.ulShadow == 1 && styled.ulThick == 1)
            #expect(styled.shadowPixels == 3 && styled.extra == 3 && styled.curStyle == 28)
            #expect(FMSwapFont(nil) == nil)
        }

        @Test func aPortsFontHasMeasuresAndWidths() throws {
            try withWorld { port in
                SetPortTextSize(port, 24)
                var metrics = FMetricRec()
                FontMetrics(&metrics)
                var info = CQuickDraw.FontInfo()
                GetFontInfo(&info)
                #expect(metrics.ascent == Int32(info.ascent) << 16 && metrics.widMax == Int32(info.widMax) << 16)
                let table = UnsafeMutableRawPointer(try #require(metrics.wTabHandle?.pointee))
                let widths = table.assumingMemoryBound(to: Int32.self)
                #expect(widths[65] == Int32(CharWidth(65)) << 16)
                let record = table.assumingMemoryBound(to: WidthTable.self)
                #expect(record.pointee.fSize == 24 && record.pointee.aSize == 24 && record.pointee.tabSize == 2048)
                #expect(record.pointee.inNumer.v == 1 && record.pointee.inDenom.h == 1)
                let handle = metrics.wTabHandle
                FontMetrics(&metrics)
                #expect(metrics.wTabHandle == handle)
                var fetched = CQuickDraw.FontInfo()
                #expect(FetchFontInfo(0, 24, 0, &fetched) == 0)
                #expect(fetched.ascent == info.ascent && fetched.descent == info.descent)
            }
        }

        @Test func iteratesOverFamilies() {
            var iterator = FMFontFamilyIterator()
            #expect(FMCreateFontFamilyIterator(nil, nil, 0, &iterator) == 0)
            var family: Int16 = 0, found: [Int16] = []
            while FMGetNextFontFamily(&iterator, &family) == 0 { found.append(family) }
            #expect(found.contains(20) && Set(found).count == found.count)
            #expect(found.allSatisfy { !name(of: $0).isEmpty })
            #expect(FMGetNextFontFamily(&iterator, &family) == -980)
            #expect(FMResetFontFamilyIterator(nil, nil, 0, &iterator) == 0)
            #expect(FMGetNextFontFamily(&iterator, &family) == 0 && family == found.first)
            #expect(FMDisposeFontFamilyIterator(&iterator) == 0)
            #expect(FMDisposeFontFamilyIterator(&iterator) == -50)
            #expect(FMGetNextFontFamily(&iterator, &family) == -50)
        }

        @Test func aProgramsFilterChoosesFamilies() {
            var filter = FMFilter()
            filter.selector = UInt32(kFMFontFamilyCallbackFilterSelector)
            filter.filter.fontFamilyCallbackFilter = { family, wanted in
                family == wanted?.load(as: Int16.self) ? 0 : -1
            }
            var wanted: Int16 = 22, family: Int16 = 0
            var iterator = FMFontFamilyIterator()
            #expect(FMCreateFontFamilyIterator(&filter, &wanted, 0, &iterator) == 0)
            #expect(FMGetNextFontFamily(&iterator, &family) == 0 && family == 22)
            #expect(FMGetNextFontFamily(&iterator, &family) == -980)
            #expect(FMDisposeFontFamilyIterator(&iterator) == 0)
            // A filter for fonts doesn't go with families.
            filter.selector = UInt32(kFMFontTechnologyFilterSelector)
            #expect(FMCreateFontFamilyIterator(&filter, nil, 0, &iterator) == -50)
        }

        @Test func everyFontIsReadThroughTheCalls() {
            var iterator = FMFontIterator(), font: UInt32 = 0, count = 0
            #expect(FMCreateFontIterator(nil, nil, 0, &iterator) == 0)
            while count < 50, FMGetNextFont(&iterator, &font) == 0 {
                count += 1
                var family: Int16 = 0, style: Int16 = 0, format: UInt32 = 0, size: UInt = 0, generation: UInt32 = 0
                #expect(FMGetFontFamilyInstanceFromFont(font, &family, &style) == 0)
                #expect(FMGetFontGeneration(font, &generation) == 0 && generation == FMGetGeneration())
                #expect(FMGetFontFromATSFontRef(FMGetATSFontRefFromFont(font)) == font)
                guard FMGetFontFormat(font, &format) == 0 else { continue }         // not an sfnt
                #expect(FMGetFontTableDirectory(font, 0, nil, &size) == 0 && size > 12 && size % 16 == 12)
                let head: UInt32 = 0x6865_6164
                guard FMGetFontTable(font, head, 0, 0, nil, &size) == 0 else { continue }
                #expect(size >= 54)
                var magic = [UInt8](repeating: 0, count: 4)
                #expect(FMGetFontTable(font, head, 12, 4, &magic, nil) == 0 && magic == [0x5F, 0x0F, 0x3C, 0xF5])
                #expect(FMGetFontTable(font, head, 52, 4, &magic, &size) == -50 && size >= 54)
                #expect(FMGetFontTable(font, 0x7A7A_7A7A, 0, 0, nil, &size) == -984 && size == 0)
            }
            #expect(FMDisposeFontIterator(&iterator) == 0)
        }

        @Test func aFamilysFontsAreListed() {
            var iterator = FMFontFamilyInstanceIterator(), font: UInt32 = 0, style: Int16 = 0, size: Int16 = 9
            #expect(FMCreateFontFamilyInstanceIterator(20, &iterator) == 0)
            var plain: UInt32 = 0
            while FMGetNextFontFamilyInstance(&iterator, &font, &style, &size) == 0 {
                #expect(font > 0 && size == 0)
                if style == 0 { plain = font }
            }
            #expect(FMDisposeFontFamilyInstanceIterator(&iterator) == 0)
            if plain > 0 {
                #expect(FMGetFontFromFontFamilyInstance(20, 0, &font, &style) == 0 && font == plain && style == 0)
            } else {
                #expect(FMGetFontFromFontFamilyInstance(20, 0, &font, &style) != -981)
            }
            #expect(FMCreateFontFamilyInstanceIterator(unknown, &iterator) == -981)
            #expect(FMGetFontFromFontFamilyInstance(unknown, 0, &font, &style) == -981)
        }

        @Test func noFontIsAnError() {
            var size: UInt = 7, word: UInt32 = 0, family: Int16 = 0, style: Int16 = 0
            #expect(FMGetFontFormat(0, &word) == -50)
            #expect(FMGetFontGeneration(0, &word) == -50)
            #expect(FMGetFontTableDirectory(0, 0, nil, &size) == -50 && size == 0)
            #expect(FMGetFontTable(0, 0x6865_6164, 0, 0, nil, &size) == -50)
            #expect(FMGetFontFamilyInstanceFromFont(0, &family, &style) == -50)
            #expect(FMGetFontFamilyGeneration(unknown, &word) == -981)
            #expect(FMGetFontFamilyGeneration(20, &word) == 0 && word == FMGetGeneration())
            #expect(FMGetATSFontRefFromFont(0) == 0)
            #expect(FMGetFontFamilyFromATSFontFamilyRef(FMGetATSFontFamilyRefFromFontFamily(20)) == 20)
            #expect(FMGetATSFontFamilyRefFromFontFamily(unknown) == 0)
            #expect(FMGetFontFamilyFromATSFontFamilyRef(0) == -1)
        }

        @Test func aFontsFileIsGivenByItsPath() throws {
            let installed = InstalledFonts.shared
            // A machine with no fonts has none to ask about.
            guard let member = installed.catalog.members.first else { return }
            let font = installed.reference(member.font)
            var path = [CChar](repeating: 0x7F, count: 4096)
            #expect(GraphiteFontFilePath(font, &path, UInt(path.count)) == 0)
            #expect(String(cString: path) == member.font.path)
            // A buffer with no room for the path's end is left an empty string.
            var short = [CChar](repeating: 0x7F, count: member.font.path.utf8.count)
            #expect(GraphiteFontFilePath(font, &short, UInt(short.count)) == -985 && short[0] == 0)
            #expect(GraphiteFontFilePath(0, &path, UInt(path.count)) == -50 && path[0] == 0)
            #expect(GraphiteFontFilePath(font, nil, 64) == -50)
            #expect(GraphiteFontFilePath(font, &path, 0) == -50)
        }

        @Test func aPathWithNoFontActivatesNone() {
            #expect(GraphiteFontsActivate(nil) == -50 && GraphiteFontsDeactivate(nil) == -50)
            #expect(GraphiteFontsActivate("/no/such/font/file") == -985)
            #expect(GraphiteFontsDeactivate("/no/such/font/file") == -985)
        }
    }
}
