// ATSUI's objects as a program holds them. A style, a layout or a list of
// font fallbacks is a block whose address stands for it; what it is set to is
// GraphiteText's (ATSUStyle, ATSUTextLayout, ATSUFontFallbacks), whose answers
// are Mac OS X 10.5.8's (ReferenceTests/Carbon/ATSUI-macos-10.5.8-ppc.txt).

import CQuickDraw
#if canImport(Darwin)
import Darwin
#endif
import GraphiteCore
import GraphiteText
import Graphite2D

// The system's points, which Swift sees on Apple's systems only by their
// module's name.
#if canImport(Darwin)
public typealias QDFloatPoint = Darwin.Float32Point
public typealias QDFixedPoint = Darwin.FixedPoint
#else
public typealias QDFloatPoint = Float32Point
public typealias QDFixedPoint = FixedPoint
#endif

enum ATSUI {

    typealias Style = GraphiteText.ATSUStyle
    typealias Layout = GraphiteText.ATSUTextLayout<UInt>

    static let parameter = ATSUError.parameter.status
    static let format = ATSUValueFormat.native
    /// kATSUClearAll.
    static let clearAll = UInt(UInt32.max)
    /// The size of a style's text until it is set.
    static let defaultSize: Int32 = 13 << 16

    nonisolated(unsafe) static var styles: [UInt: Style] = [:]
    nonisolated(unsafe) static var layouts: [UInt: Layout] = [:]
    nonisolated(unsafe) static var fallbacks: [UInt: GraphiteText.ATSUFontFallbacks] = [:]
    /// ATSUSetFontFallbacks': every layout's that has none of its own.
    nonisolated(unsafe) static var globalFallbacks = GraphiteText.ATSUFontFallbacks()
    /// How each layout highlights, when it isn't by inverting.
    nonisolated(unsafe) static var backgrounds: [UInt: Background] = [:]

    /// What ATSUUnhighlightText draws the text on, with kRedrawHighlighting.
    enum Background {
        case color(Graphite2D.RGBColor)
        case routine(RedrawBackgroundUPP)
    }

    static func key(_ object: OpaquePointer?) -> UInt { UInt(bitPattern: object) }

    /// A block for a new object's address.
    static func make() -> OpaquePointer { OpaquePointer(UnsafeMutableRawPointer.allocate(byteCount: 16, alignment: 8)) }

    static func dispose(_ object: OpaquePointer) { UnsafeMutableRawPointer(object).deallocate() }

    // MARK: Reading and changing

    /// The status of a call that an error can end.
    static func status(_ body: () throws(ATSUError) -> Void) -> Int32 {
        do throws(ATSUError) { try body() } catch { return error.status }
        return 0
    }

    static func style(_ object: OpaquePointer?) throws(ATSUError) -> Style {
        guard object != nil else { throw .parameter }
        guard let found = styles[key(object)] else { throw .invalidStyle }
        return found
    }

    static func layout(_ object: OpaquePointer?) throws(ATSUError) -> Layout {
        guard object != nil else { throw .parameter }
        guard let found = layouts[key(object)] else { throw .invalidTextLayout }
        return found
    }

    /// Changes a style; what it changed before an error stays.
    static func change(style object: OpaquePointer?, _ body: (inout Style) throws(ATSUError) -> Void) -> Int32 {
        status { () throws(ATSUError) in
            var found = try style(object)
            defer { styles[key(object)] = found }
            try body(&found)
        }
    }

    static func change(layout object: OpaquePointer?, _ body: (inout Layout) throws(ATSUError) -> Void) -> Int32 {
        status { () throws(ATSUError) in
            var found = try layout(object)
            defer { layouts[key(object)] = found }
            try body(&found)
        }
    }

    // MARK: Fonts

    static var installed: InstalledFonts { InstalledFonts.shared }

    static func isFont(_ font: UInt32) -> Bool { installed.entry(font) != nil }

    /// A style's value, as the program gave it.
    static func value<Value>(_ tag: UInt32, of style: Style, as type: Value.Type) -> Value? {
        guard let bytes = style.attributes[tag], bytes.count == MemoryLayout<Value>.size else { return nil }
        return bytes.withUnsafeBytes { $0.loadUnaligned(as: Value.self) }
    }

    /// A style's face and size in points. The face is the one of its font's
    /// family nearest to the QuickDraw styles set; the built-in system font
    /// on a machine that has no fonts.
    static func font(of style: Style) -> (face: any FontFace, size: Double) {
        let size = max(1, Double(value(Style.Tag.size, of: style, as: Int32.self) ?? defaultSize) / 65536)
        var font = value(Style.Tag.font, of: style, as: UInt32.self) ?? 0
        if !isFont(font) { font = installed.defaultFont ?? 0 }
        var traits: TextStyle = []
        if value(Style.Tag.boldface, of: style, as: UInt8.self) ?? 0 != 0 { traits.insert(.bold) }
        if value(Style.Tag.italic, of: style, as: UInt8.self) ?? 0 != 0 { traits.insert(.italic) }
        if !traits.isEmpty, let entry = installed.entry(font), let own = installed.catalog.instance(of: entry),
           let nearest = installed.catalog.instance(of: own.family, style: own.style.union(traits)) {
            font = installed.reference(nearest.font)
        }
        return (installed.face(font) ?? SystemFont.shared, size)
    }

    /// A style's color: the one with an opacity, or the plain one, or black.
    static func ink(of style: Style) -> ATSUTypesetter.Ink {
        func whole(_ value: Float) -> UInt16 { UInt16((min(1, max(0, value)) * 65535).rounded()) }
        if let color = value(Style.Tag.rgbAlphaColor, of: style, as: ATSURGBAlphaColor.self) {
            return .init(color: .init(red: whole(color.red), green: whole(color.green), blue: whole(color.blue)), alpha: Double(color.alpha))
        }
        guard let color = value(Style.Tag.color, of: style, as: CQuickDraw.RGBColor.self) else { return .init(color: .black) }
        return .init(color: .init(color))
    }
}

/// A Fixed of a measurement, and back.
func fixed(_ value: Double) -> Int32 { Int32(clamping: Int((value * 65536).rounded())) }
func points(_ value: Int32) -> Double { Double(value) / 65536 }

/// The first `count` items of a C array; none for no array.
func items<Item>(_ array: UnsafePointer<Item>?, _ count: UInt) -> [Item] {
    guard let array else { return [] }
    return Array(UnsafeBufferPointer(start: array, count: Int(clamping: count)))
}

/// Writes as many items as the array holds.
func fill<Item>(_ array: UnsafeMutablePointer<Item>?, _ capacity: UInt, with items: some Collection<Item>) {
    guard let array else { return }
    for (index, item) in items.prefix(Int(clamping: capacity)).enumerated() { array[index] = item }
}

// MARK: - Typesetting

/// A layout with its text set in lines, for a call that measures or draws it.
struct Typeset {

    let layout: ATSUI.Layout
    let text: ATSUI.Layout.Text
    private(set) var typesetter: ATSUTypesetter
    /// The color of each of the typesetter's runs.
    private(set) var inks: [ATSUTypesetter.Ink]

    init(_ object: OpaquePointer?) throws(ATSUError) {
        layout = try ATSUI.layout(object)
        guard !DirectLine.adjusting.contains(ATSUI.key(object)) else { throw ATSUError(status: Int32(kATSUInvalidCallInsideCallbackErr)) }
        guard let text = layout.text else { throw .invalidTextLayout }
        self.text = text
        let range = text.offset ..< text.end
        var runs = layout.runs.map { (range: $0.start ..< $0.end, style: $0.style.flatMap { ATSUI.styles[$0] } ?? ATSUI.Style()) }
        if runs.isEmpty { runs = [(range, ATSUI.Style())] }
        typesetter = ATSUTypesetter(characters: Self.characters(text), range: range,
                                    runs: runs.map { .init(range: $0.range, font: Self.font(of: $0.style)) },
                                    softBreaks: layout.softBreaks, tabs: layout.tabs.map { points($0.position) })
        inks = runs.map { ATSUI.ink(of: $0.style) }
        adjust(object)
    }

    /// Lets the routine set for kATSULayoutOperationOverrideTag change each
    /// line once it is laid out. The other operations it can be for aren't
    /// ones these layouts have.
    private mutating func adjust(_ object: OpaquePointer?) {
        guard let bytes = layout.controls[ATSULayoutControl.operationOverride] else { return }
        let specifier = bytes.withUnsafeBytes { $0.loadUnaligned(as: ATSULayoutOperationOverrideSpecifier.self) }
        let operation = UInt32(kATSULayoutOperationPostLayoutAdjustment)
        guard specifier.operationSelector & operation != 0, let routine = specifier.overrideUPP else { return }
        DirectLine.adjusting.insert(ATSUI.key(object))
        defer { DirectLine.adjusting.remove(ATSUI.key(object)) }
        for index in typesetter.lines.indices {
            let line = DirectLine(self, line: index), reference = ATSUI.make()
            DirectLine.lines[ATSUI.key(reference)] = line
            defer {
                DirectLine.lines[ATSUI.key(reference)] = nil
                ATSUI.dispose(reference)
            }
            var status = UInt32(kATSULayoutOperationCallbackStatusContinue)
            _ = routine(operation, reference, UInt32(truncatingIfNeeded: layout.refCon), nil, &status)
            for style in line.addedStyles {
                let style = ATSUI.styles[ATSUI.key(style)] ?? ATSUI.Style()
                typesetter.addFont(Self.font(of: style))
                inks.append(ATSUI.ink(of: style))
            }
            line.apply(to: &typesetter)
        }
    }

    /// The program's characters, all `total` of them.
    private static func characters(_ text: ATSUI.Layout.Text) -> [UInt16] {
        var base = UnsafeRawPointer(bitPattern: text.address)
        if text.isHandle { base = base?.load(as: UnsafeRawPointer?.self) }
        guard let base, text.total > 0 else { return [] }
        return Array(UnsafeBufferPointer(start: base.assumingMemoryBound(to: UInt16.self), count: text.total))
    }

    private static func font(of style: ATSUI.Style) -> ATSUTypesetter.Font {
        let found = ATSUI.font(of: style)
        return ATSUTypesetter.Font(face: found.face, size: found.size)
    }

    func characters(_ offset: UInt, _ length: UInt) throws(ATSUError) -> Range<Int> {
        try typesetter.characters(offset: UInt32(truncatingIfNeeded: offset), length: UInt32(truncatingIfNeeded: length))
    }

    /// An offset in the text, its end included.
    func offset(_ offset: UInt) throws(ATSUError) -> Int {
        let value = offset == ATSUI.clearAll ? text.offset : Int(clamping: offset)
        guard value >= text.offset, value <= text.end else { throw .invalidTextRange }
        return value
    }

    /// The baseline of the line an offset is on, from the first line's.
    func baseline(of offset: Int) -> Double {
        typesetter.lines[typesetter.lineIndex(of: min(max(offset, text.offset), text.end))].baseline
    }

    /// A line's width: kATSUUseLineControlWidth is the width its control, or
    /// the layout's, has; none, or 0, is no limit.
    func width(_ width: Int32, line start: Int) -> Double? {
        var value = width
        if width == Int32(kATSUUseLineControlWidth) {
            let bytes = layout.lineControls[start]?[ATSULayoutControl.lineWidth] ?? layout.controls[ATSULayoutControl.lineWidth]
            value = bytes.map { $0.withUnsafeBytes { $0.loadUnaligned(as: Int32.self) } } ?? 0
        }
        return value > 0 ? points(value) : nil
    }
}

/// Where a program puts text: kATSUUseGrafPortPenLoc is the current port's pen.
func place(_ x: Int32, _ y: Int32) -> (x: Double, y: Double) {
    let pen = currentPort()?.pnLoc
    func value(_ given: Int32, _ location: Int16?) -> Double { given == -1 ? Double(location ?? 0) : points(given) }
    return (value(x, pen?.h), value(y, pen?.v))
}
