// The Font Manager's calls over GraphiteText's: what QuickDraw asks of it
// (RealFont, FMSwapFont, FontMetrics, OutlineMetrics), its switches, and
// Carbon's calls, which list the fonts installed and read them. The answers
// are Mac OS X 10.5.8's
// (ReferenceTests/Carbon/FontManager-macos-10.5.8-ppc.txt).

import CQuickDraw
import GraphiteCore
import GraphiteText

enum FontCalls {

    static let manager = FontManager(fonts: Fonts.registry)

    static var installed: InstalledFonts { InstalledFonts.shared }

    static let parameter = MacError.parameter.code

    /// The width table FontMetrics gives, and the record FMSwapFont answers
    /// with: each the Font Manager's own, written over by the next call.
    nonisolated(unsafe) static var widths: CHandle?
    nonisolated(unsafe) static var output: UnsafeMutablePointer<FMOutput>?
}

private func style(_ face: Int16) -> TextStyle { TextStyle(rawValue: UInt8(truncatingIfNeeded: face)) }

private func text(of name: UnsafePointer<UInt8>) -> String {
    MacRoman.decode(UnsafeBufferPointer(start: name + 1, count: Int(name.pointee)))
}

/// Writes a Pascal string; empty for a name that has no MacRoman form.
private func store(_ name: String?, in result: UnsafeMutablePointer<UInt8>) {
    let bytes = (name.flatMap(MacRoman.encode) ?? []).prefix(255)
    result.pointee = UInt8(bytes.count)
    for (index, byte) in bytes.enumerated() { result[index + 1] = byte }
}

/// The current port's font, size and style.
private func currentText() -> (family: Int16, size: Int16, style: TextStyle)? {
    guard let record = currentPort() else { return nil }
    let text = enginePort(record).text
    return (text.font, text.size, TextStyle(rawValue: text.face))
}

// MARK: Names

@c @implementation
public func GetFontName(_ familyID: Int16, _ name: UnsafeMutablePointer<UInt8>?) {
    guard let name else { return }
    _ = FontCalls.installed.catalog
    store(Fonts.registry.name(of: familyID), in: name)
}

/// 0, the system font's number, for a name no family has.
@c @implementation
public func GetFNum(_ name: UnsafePointer<UInt8>?, _ familyID: UnsafeMutablePointer<Int16>?) {
    familyID?.pointee = name.flatMap { FontCalls.installed.catalog.number(ofFamilyNamed: text(of: $0)) } ?? 0
}

@c @implementation
public func RealFont(_ fontNum: Int16, _ size: Int16) -> QDBoolean {
    _ = FontCalls.installed.catalog
    return boolean(FontCalls.manager.realFont(family: fontNum, size: size))
}

/// The system font is number 0 here; Mac OS X gave it one of its own.
@c @implementation
public func GetSysFont() -> Int16 { FontRegistry.systemFont }

/// Geneva, which 1 means.
@c @implementation
public func GetAppFont() -> Int16 { 3 }

@c @implementation
public func GetDefFontSize() -> Int16 { 12 }

// MARK: What QuickDraw asks

@c @implementation
public func FMSwapFont(_ inRec: UnsafePointer<FMInput>?) -> UnsafeMutablePointer<FMOutput>? {
    guard let input = inRec?.pointee else { return nil }
    let made = FontCalls.manager.swapFont(family: input.family, size: input.size, style: TextStyle(rawValue: input.face))
    let record = FontCalls.output ?? .allocate(capacity: 1)
    FontCalls.output = record
    var output = FMOutput()
    output.boldPixels = made.boldPixels
    output.italicPixels = made.italicPixels
    output.ulOffset = made.underlineOffset
    output.ulShadow = made.underlineShadow
    output.ulThick = made.underlineThickness
    output.shadowPixels = made.shadowPixels
    output.extra = made.extra
    output.ascent = made.ascent
    output.descent = made.descent
    output.widMax = made.widMax
    output.leading = made.leading
    output.curStyle = Int8(bitPattern: made.curStyle.rawValue)
    output.numer = made.numer.c
    output.denom = made.denom.c
    record.initialize(to: output)
    return record
}

/// The current port's font's measures, and its width table.
@c @implementation
public func FontMetrics(_ theMetrics: UnsafeMutablePointer<FMetricRec>?) {
    guard let theMetrics, let (family, size, style) = currentText() else { return }
    let metrics = FontCalls.manager.fontInfo(family: family, size: size, style: style)
    func fixed(_ value: Int16) -> CQuickDraw.Fixed { GraphiteCore.Fixed(Int(value)).rawValue }
    let table = FontCalls.manager.widthTable(family: family, size: size, style: style)
    let handle = FontCalls.widths ?? newByteHandle([UInt8](repeating: 0, count: FontManager.WidthTable.handleSize))
    FontCalls.widths = handle
    if let block = handle.pointee { fill(UnsafeMutableRawPointer(block), with: table) }
    theMetrics.pointee = FMetricRec(ascent: fixed(metrics.ascent), descent: fixed(metrics.descent), leading: fixed(metrics.leading),
                                    widMax: fixed(metrics.widMax), wTabHandle: handle)
}

/// Writes a width table as the C record.
private func fill(_ block: UnsafeMutableRawPointer, with table: FontManager.WidthTable) {
    block.initializeMemory(as: UInt8.self, repeating: 0, count: FontManager.WidthTable.handleSize)
    let record = block.assumingMemoryBound(to: WidthTable.self)
    record.pointee.fID = table.family
    record.pointee.fSize = table.size
    record.pointee.face = Int16(table.style.rawValue)
    record.pointee.inNumer = table.numer.c
    record.pointee.inDenom = table.denom.c
    record.pointee.aFID = table.family
    record.pointee.aFace = table.style.rawValue
    // Factors of 1, in 256ths.
    record.pointee.vOutput = 0x100
    record.pointee.hOutput = 0x100
    record.pointee.vFactor = 0x100
    record.pointee.hFactor = 0x100
    record.pointee.aSize = table.size <= 0 ? 12 : table.size
    record.pointee.tabSize = Int16(FontManager.WidthTable.handleSize)
    let widths = block.assumingMemoryBound(to: Int32.self)
    for (index, width) in table.widths.enumerated() { widths[index] = width.rawValue }
}

@c @implementation
public func IsOutline(_ numer: CQuickDraw.Point, _ denom: CQuickDraw.Point) -> QDBoolean {
    boolean(currentText().map { FontCalls.manager.isOutline(family: $0.family) } ?? false)
}

/// Each character's advance, left side bearing and box in the current port's
/// font, and the highest and lowest of them; paramErr for a font that isn't
/// an outline one.
@c @implementation
public func OutlineMetrics(_ byteCount: Int16, _ textPtr: UnsafeRawPointer?, _ numer: CQuickDraw.Point, _ denom: CQuickDraw.Point,
                           _ yMax: UnsafeMutablePointer<Int16>?, _ yMin: UnsafeMutablePointer<Int16>?,
                           _ awArray: UnsafeMutablePointer<CQuickDraw.Fixed>?, _ lsbArray: UnsafeMutablePointer<CQuickDraw.Fixed>?,
                           _ boundsArray: UnsafeMutablePointer<CQuickDraw.Rect>?) -> Int16 {
    guard let textPtr, byteCount >= 0, let (family, size, _) = currentText() else { return Int16(FontCalls.parameter) }
    let characters = MacRoman.decode(UnsafeRawBufferPointer(start: textPtr, count: Int(byteCount))).unicodeScalars
    guard let metrics = FontCalls.manager.outlineMetrics(characters, family: family, size: size, numer: GraphiteCore.Point(numer),
                                                         denom: GraphiteCore.Point(denom)) else { return Int16(FontCalls.parameter) }
    for index in metrics.bounds.indices {
        awArray?[index] = metrics.advances[index].rawValue
        lsbArray?[index] = metrics.leftSideBearings[index].rawValue
        boundsArray?[index] = metrics.bounds[index].c
    }
    yMax?.pointee = metrics.yMax
    yMin?.pointee = metrics.yMin
    return 0
}

@c @implementation
public func FetchFontInfo(_ fontID: Int16, _ fontSize: Int16, _ fontStyle: Int16, _ info: UnsafeMutablePointer<CQuickDraw.FontInfo>?) -> Int16 {
    guard let info else { return Int16(FontCalls.parameter) }
    let metrics = FontCalls.manager.fontInfo(family: fontID, size: fontSize, style: style(fontStyle))
    info.pointee = CQuickDraw.FontInfo(ascent: metrics.ascent, descent: metrics.descent, widMax: metrics.widMax, leading: metrics.leading)
    return 0
}

// MARK: Switches

/// These are kept for a program to read back: every font but the built-in
/// one is an outline font, and text is measured in whole pixels.
@c @implementation
public func SetOutlinePreferred(_ outlinePreferred: QDBoolean) { FontCalls.manager.outlinePreferred = outlinePreferred != boolean(false) }

@c @implementation
public func GetOutlinePreferred() -> QDBoolean { boolean(FontCalls.manager.outlinePreferred) }

@c @implementation
public func SetPreserveGlyph(_ preserveGlyph: QDBoolean) { FontCalls.manager.preserveGlyph = preserveGlyph != boolean(false) }

@c @implementation
public func GetPreserveGlyph() -> QDBoolean { boolean(FontCalls.manager.preserveGlyph) }

@c @implementation
public func SetFractEnable(_ fractEnable: QDBoolean) { FontCalls.manager.fractionalWidths = fractEnable != boolean(false) }

@c @implementation
public func SetFScaleDisable(_ fscaleDisable: QDBoolean) { FontCalls.manager.scalingDisabled = fscaleDisable != boolean(false) }

// MARK: Iterators

/// What each iterator a program holds goes over. An iterator's first word is
/// a mark, and its second which of these it is.
private enum Iterations {
    enum Kind {
        case families(FontIterator<Int16>)
        case fonts(FontIterator<UInt32>)
        case instances(FontIterator<(font: UInt32, style: Int16)>)
    }

    static let mark: UInt32 = 0x464D_6974                                // 'FMit'
    nonisolated(unsafe) static var open: [UInt32: Kind] = [:]
    nonisolated(unsafe) static var last: UInt32 = 0

    static func begin(_ iterator: UnsafeMutableRawPointer?, _ kind: Kind) -> Int32 {
        guard let words = iterator?.assumingMemoryBound(to: UInt32.self) else { return FontCalls.parameter }
        last &+= 1
        open[last] = kind
        words[0] = mark
        words[1] = last
        return 0
    }

    static func number(_ iterator: UnsafeMutableRawPointer?) -> UInt32? {
        guard let words = iterator?.assumingMemoryBound(to: UInt32.self), words[0] == mark, open[words[1]] != nil else { return nil }
        return words[1]
    }

    static func end(_ iterator: UnsafeMutableRawPointer?) -> Int32 {
        guard let number = number(iterator) else { return FontCalls.parameter }
        open[number] = nil
        iterator?.storeBytes(of: 0, as: UInt32.self)
        return 0
    }

    static func restart(_ iterator: UnsafeMutableRawPointer?, _ kind: Kind) -> Int32 {
        guard let number = number(iterator) else { return FontCalls.parameter }
        open[number] = kind
        return 0
    }
}

/// What a filter leaves of what it is given, or the error for one that
/// doesn't go with the iteration. The container and directory filters aren't
/// followed: they get paramErr too.
private func filtered<Item>(_ items: [Item], _ filter: UnsafePointer<FMFilter>?,
                            _ keep: (FMFilter) -> ((Item) -> Bool)?) -> [Item]? {
    guard let filter = filter?.pointee else { return items }
    guard filter.format == 0, let keep = keep(filter) else { return nil }
    return items.filter(keep)
}

private func families(_ filter: UnsafePointer<FMFilter>?, _ refCon: UnsafeMutableRawPointer?) -> Iterations.Kind? {
    filtered(FontCalls.installed.catalog.families, filter) { filter in
        switch Int(filter.selector) {
        case Int(kFMGenerationFilterSelector): return { filter.filter.generationFilter == generation(ofFamily: $0) }
        case Int(kFMFontFamilyCallbackFilterSelector):
            guard let callback = filter.filter.fontFamilyCallbackFilter else { return nil }
            return { callback($0, refCon) == 0 }
        default: return nil
        }
    }.map { .families(FontIterator($0)) }
}

private func fonts(_ filter: UnsafePointer<FMFilter>?, _ refCon: UnsafeMutableRawPointer?) -> Iterations.Kind? {
    let installed = FontCalls.installed
    return filtered(installed.catalog.fonts.map(installed.reference), filter) { filter in
        switch Int(filter.selector) {
        case Int(kFMFontTechnologyFilterSelector):
            let technology = FourCharCode(filter.filter.fontTechnologyFilter)
            return { installed.format($0) == technology }
        case Int(kFMFontCallbackFilterSelector):
            guard let callback = filter.filter.fontCallbackFilter else { return nil }
            return { callback($0, refCon) == 0 }
        default: return nil
        }
    }.map { .fonts(FontIterator($0)) }
}

private func instances(of family: Int16) -> [(font: UInt32, style: Int16)] {
    let installed = FontCalls.installed
    return installed.catalog.instances(of: family).map { (installed.reference($0.font), Int16($0.style.rawValue)) }
}

@c @implementation
public func FMCreateFontFamilyIterator(_ iFilter: UnsafePointer<FMFilter>?, _ iRefCon: UnsafeMutableRawPointer?, _ iOptions: UInt32,
                                       _ ioIterator: UnsafeMutablePointer<FMFontFamilyIterator>?) -> Int32 {
    families(iFilter, iRefCon).map { Iterations.begin(ioIterator, $0) } ?? FontCalls.parameter
}

@c @implementation
public func FMDisposeFontFamilyIterator(_ ioIterator: UnsafeMutablePointer<FMFontFamilyIterator>?) -> Int32 { Iterations.end(ioIterator) }

@c @implementation
public func FMResetFontFamilyIterator(_ iFilter: UnsafePointer<FMFilter>?, _ iRefCon: UnsafeMutableRawPointer?, _ iOptions: UInt32,
                                      _ ioIterator: UnsafeMutablePointer<FMFontFamilyIterator>?) -> Int32 {
    families(iFilter, iRefCon).map { Iterations.restart(ioIterator, $0) } ?? FontCalls.parameter
}

@c @implementation
public func FMGetNextFontFamily(_ ioIterator: UnsafeMutablePointer<FMFontFamilyIterator>?, _ oFontFamily: UnsafeMutablePointer<Int16>?) -> Int32 {
    guard let number = Iterations.number(ioIterator), case .families(var families)? = Iterations.open[number] else { return FontCalls.parameter }
    guard let family = families.next() else { return FontManager.iterationCompleted }
    Iterations.open[number] = .families(families)
    oFontFamily?.pointee = family
    return 0
}

@c @implementation
public func FMCreateFontIterator(_ iFilter: UnsafePointer<FMFilter>?, _ iRefCon: UnsafeMutableRawPointer?, _ iOptions: UInt32,
                                 _ ioIterator: UnsafeMutablePointer<FMFontIterator>?) -> Int32 {
    fonts(iFilter, iRefCon).map { Iterations.begin(ioIterator, $0) } ?? FontCalls.parameter
}

@c @implementation
public func FMDisposeFontIterator(_ ioIterator: UnsafeMutablePointer<FMFontIterator>?) -> Int32 { Iterations.end(ioIterator) }

@c @implementation
public func FMResetFontIterator(_ iFilter: UnsafePointer<FMFilter>?, _ iRefCon: UnsafeMutableRawPointer?, _ iOptions: UInt32,
                                _ ioIterator: UnsafeMutablePointer<FMFontIterator>?) -> Int32 {
    fonts(iFilter, iRefCon).map { Iterations.restart(ioIterator, $0) } ?? FontCalls.parameter
}

@c @implementation
public func FMGetNextFont(_ ioIterator: UnsafeMutablePointer<FMFontIterator>?, _ oFont: UnsafeMutablePointer<UInt32>?) -> Int32 {
    guard let number = Iterations.number(ioIterator), case .fonts(var fonts)? = Iterations.open[number] else { return FontCalls.parameter }
    guard let font = fonts.next() else { return FontManager.iterationCompleted }
    Iterations.open[number] = .fonts(fonts)
    oFont?.pointee = font
    return 0
}

@c @implementation
public func FMCreateFontFamilyInstanceIterator(_ iFontFamily: Int16, _ ioIterator: UnsafeMutablePointer<FMFontFamilyInstanceIterator>?) -> Int32 {
    guard FontCalls.installed.catalog.isFamily(iFontFamily) else { return FontManager.invalidFontFamily }
    return Iterations.begin(ioIterator, .instances(FontIterator(instances(of: iFontFamily))))
}

@c @implementation
public func FMDisposeFontFamilyInstanceIterator(_ ioIterator: UnsafeMutablePointer<FMFontFamilyInstanceIterator>?) -> Int32 {
    Iterations.end(ioIterator)
}

@c @implementation
public func FMResetFontFamilyInstanceIterator(_ iFontFamily: Int16, _ ioIterator: UnsafeMutablePointer<FMFontFamilyInstanceIterator>?) -> Int32 {
    guard FontCalls.installed.catalog.isFamily(iFontFamily) else { return FontManager.invalidFontFamily }
    return Iterations.restart(ioIterator, .instances(FontIterator(instances(of: iFontFamily))))
}

/// An outline font's size is 0: it has them all.
@c @implementation
public func FMGetNextFontFamilyInstance(_ ioIterator: UnsafeMutablePointer<FMFontFamilyInstanceIterator>?, _ oFont: UnsafeMutablePointer<UInt32>?,
                                        _ oStyle: UnsafeMutablePointer<Int16>?, _ oSize: UnsafeMutablePointer<Int16>?) -> Int32 {
    guard let number = Iterations.number(ioIterator), case .instances(var instances)? = Iterations.open[number] else { return FontCalls.parameter }
    guard let instance = instances.next() else { return FontManager.iterationCompleted }
    Iterations.open[number] = .instances(instances)
    oFont?.pointee = instance.font
    oStyle?.pointee = instance.style
    oSize?.pointee = 0
    return 0
}

// MARK: Families

/// The fonts have one generation until some are activated or deactivated.
private var generation: UInt32 { FontCalls.installed.generation }

/// A family's generation: the latest of its fonts', and 1 for a family with no font file.
private func generation(ofFamily family: Int16) -> UInt32 {
    let installed = FontCalls.installed
    return installed.catalog.instances(of: family).compactMap { installed.generation(of: installed.reference($0.font)) }.max() ?? 1
}

@c @implementation
public func FMGetGeneration() -> UInt32 { generation }

@c @implementation
public func FMGetFontFamilyFromName(_ iName: UnsafePointer<UInt8>?) -> Int16 {
    guard let iName, iName.pointee > 0 else { return -1 }
    return FontCalls.installed.catalog.number(ofFamilyNamed: text(of: iName)) ?? -1
}

@c @implementation
public func FMGetFontFamilyName(_ iFontFamily: Int16, _ oName: UnsafeMutablePointer<UInt8>?) -> Int32 {
    guard let oName else { return FontCalls.parameter }
    GetFontName(iFontFamily, oName)
    return FontCalls.installed.catalog.isFamily(iFontFamily) ? 0 : FontManager.invalidFontFamily
}

/// Mac Roman, which is all the text drawn here is in.
@c @implementation
public func FMGetFontFamilyTextEncoding(_ iFontFamily: Int16, _ oTextEncoding: UnsafeMutablePointer<UInt32>?) -> Int32 {
    guard FontCalls.installed.catalog.isFamily(iFontFamily) else { return FontManager.invalidFontFamily }
    oTextEncoding?.pointee = 0
    return 0
}

@c @implementation
public func FMGetFontFamilyGeneration(_ iFontFamily: Int16, _ oGeneration: UnsafeMutablePointer<UInt32>?) -> Int32 {
    guard FontCalls.installed.catalog.isFamily(iFontFamily) else { return FontManager.invalidFontFamily }
    oGeneration?.pointee = generation(ofFamily: iFontFamily)
    return 0
}

/// A family's 'FOND' resource, which font files don't have.
@c @implementation
public func FMGetFontFamilyResource(_ iFontFamily: Int16, _ iFontStyle: Int16, _ iFontSize: Int16, _ iBufferSize: UInt,
                                    _ ioBuffer: UnsafeMutableRawPointer?, _ oSize: UnsafeMutablePointer<UInt>?) -> Int32 {
    oSize?.pointee = 0
    guard FontCalls.installed.catalog.isFamily(iFontFamily) else { return FontManager.invalidFontFamily }
    return MacError.resourceNotFound.code
}

/// The font of a family nearest a style, and the style it has.
@c @implementation
public func FMGetFontFromFontFamilyInstance(_ iFontFamily: Int16, _ iStyle: Int16, _ oFont: UnsafeMutablePointer<UInt32>?,
                                            _ oIntrinsicStyle: UnsafeMutablePointer<Int16>?) -> Int32 {
    let installed = FontCalls.installed
    guard installed.catalog.isFamily(iFontFamily) else { return FontManager.invalidFontFamily }
    guard let found = installed.catalog.instance(of: iFontFamily, style: style(iStyle)) else { return FontManager.invalidFont }
    oFont?.pointee = installed.reference(found.font)
    oIntrinsicStyle?.pointee = Int16(found.style.rawValue)
    return 0
}

@c @implementation
public func FMGetFontFamilyInstanceFromFont(_ iFont: UInt32, _ oFontFamily: UnsafeMutablePointer<Int16>?, _ oStyle: UnsafeMutablePointer<Int16>?) -> Int32 {
    let installed = FontCalls.installed
    guard let entry = installed.entry(iFont), let instance = installed.catalog.instance(of: entry) else { return FontCalls.parameter }
    oFontFamily?.pointee = instance.family
    oStyle?.pointee = Int16(instance.style.rawValue)
    return 0
}

// MARK: Fonts

@c @implementation
public func FMGetFontGeneration(_ iFont: UInt32, _ oGeneration: UnsafeMutablePointer<UInt32>?) -> Int32 {
    guard let arrived = FontCalls.installed.generation(of: iFont) else { return FontCalls.parameter }
    oGeneration?.pointee = arrived
    return 0
}

@c @implementation
public func FMGetFontFormat(_ iFont: UInt32, _ oFormat: UnsafeMutablePointer<UInt32>?) -> Int32 {
    guard let format = FontCalls.installed.format(iFont) else { return FontCalls.parameter }
    oFormat?.pointee = format.rawValue
    return 0
}

/// As much of the directory as fits, and its whole size.
@c @implementation
public func FMGetFontTableDirectory(_ iFont: UInt32, _ iLength: UInt, _ iBuffer: UnsafeMutableRawPointer?,
                                    _ oActualLength: UnsafeMutablePointer<UInt>?) -> Int32 {
    oActualLength?.pointee = 0
    guard let directory = FontCalls.installed.tableDirectory(iFont) else { return FontCalls.parameter }
    oActualLength?.pointee = UInt(directory.count)
    if let iBuffer { UnsafeMutableRawBufferPointer(start: iBuffer, count: min(directory.count, Int(clamping: iLength))).copyBytes(from: directory.prefix(Int(clamping: iLength))) }
    return 0
}

/// A table's bytes from an offset, and its whole size; paramErr, and nothing
/// copied, for more bytes than it has there.
@c @implementation
public func FMGetFontTable(_ iFont: UInt32, _ iTag: UInt32, _ iOffset: UInt, _ iLength: UInt, _ iBuffer: UnsafeMutableRawPointer?,
                           _ oActualLength: UnsafeMutablePointer<UInt>?) -> Int32 {
    oActualLength?.pointee = 0
    guard let face = FontCalls.installed.face(iFont) else { return FontCalls.parameter }
    guard let table = face.table(FourCharCode(iTag)) else { return FontManager.fontTableAccess }
    oActualLength?.pointee = UInt(table.count)
    guard let iBuffer else { return 0 }
    guard let range = try? FontManager.tableRange(size: table.count, offset: Int(clamping: iOffset), length: Int(clamping: iLength)) else {
        return FontCalls.parameter
    }
    UnsafeMutableRawBufferPointer(start: iBuffer, count: range.count).copyBytes(from: table[range])
    return 0
}

// MARK: ATS's names for them

@c @implementation
public func FMGetATSFontRefFromFont(_ iFont: UInt32) -> UInt32 { FontCalls.installed.entry(iFont) == nil ? 0 : iFont }

@c @implementation
public func FMGetFontFromATSFontRef(_ iFont: UInt32) -> UInt32 { FontCalls.installed.entry(iFont) == nil ? 0 : iFont }

/// A family's number and one, as ATS's 0 is no family and QuickDraw's isn't.
@c @implementation
public func FMGetATSFontFamilyRefFromFontFamily(_ iFamily: Int16) -> UInt32 {
    FontCalls.installed.catalog.isFamily(iFamily) ? UInt32(UInt16(bitPattern: iFamily)) + 1 : 0
}

@c @implementation
public func FMGetFontFamilyFromATSFontFamilyRef(_ iFamily: UInt32) -> Int16 {
    guard iFamily > 0, iFamily <= 0x1_0000 else { return -1 }
    let family = Int16(bitPattern: UInt16(iFamily - 1))
    return FontCalls.installed.catalog.isFamily(family) ? family : -1
}

// MARK: Font files

// The Font Manager's calls that take or give a font's file work with the
// File Manager's records, which QuickDraw doesn't have: a library that has
// both builds them on these three, which work with paths.

/// The path of the file an FMFont's face is in, as a C string: paramErr for
/// a number that is no font's or with no buffer, and
/// kFMFontContainerAccessErr, with an empty string, for a buffer the path
/// doesn't fit.
@c @implementation
public func GraphiteFontFilePath(_ font: UInt32, _ buffer: UnsafeMutablePointer<CChar>?, _ size: UInt) -> Int32 {
    guard let buffer, size > 0 else { return FontCalls.parameter }
    buffer.pointee = 0
    guard let entry = FontCalls.installed.entry(font) else { return FontCalls.parameter }
    let path = Array(entry.path.utf8)
    guard path.count < Int(clamping: size) else { return FontManager.fontContainerAccess }
    for (index, byte) in path.enumerated() { buffer[index] = CChar(bitPattern: byte) }
    buffer[path.count] = 0
    return 0
}

/// Activates the fonts of a file, or of the font files in a folder, for
/// this process: kFMFontContainerAccessErr for a path that adds no font,
/// those whose fonts are listed already among them.
@c @implementation
public func GraphiteFontsActivate(_ path: UnsafePointer<CChar>?) -> Int32 {
    guard let path else { return FontCalls.parameter }
    return FontCalls.installed.activate(path: String(cString: path)) ? 0 : FontManager.fontContainerAccess
}

/// Deactivates the fonts activated from a file or a folder:
/// kFMFontContainerAccessErr for a path none was activated from.
@c @implementation
public func GraphiteFontsDeactivate(_ path: UnsafePointer<CChar>?) -> Int32 {
    guard let path else { return FontCalls.parameter }
    return FontCalls.installed.deactivate(path: String(cString: path)) ? 0 : FontManager.fontContainerAccess
}
