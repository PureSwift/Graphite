// ATSUI's direct access (ATSUnicodeDirectAccess.h): the arrays of a line's
// glyphs, which a program reads from a layout, or reads and changes in the
// routine it set for kATSULayoutOperationOverrideTag.

import CQuickDraw
import GraphiteCore
import GraphiteText

/// A line while the program's routine has it: arrays at addresses that stay
/// until the routine is done.
final class DirectLine {

    /// The lines routines have now, by the reference that stands for each.
    nonisolated(unsafe) static var lines: [UInt: DirectLine] = [:]
    /// The layouts whose routine is running.
    nonisolated(unsafe) static var adjusting: Set<UInt> = []
    /// Arrays given from a layout, which are the program's until released.
    nonisolated(unsafe) static var copies: Set<UInt> = []

    private let index: Int
    private let original: [ATSUTypesetter.LayoutRecord]
    private let runs: [UInt16]
    private let firstStyles: Int
    private var arrays: [UInt32: UnsafeMutableRawBufferPointer] = [:]
    /// Each run's style: a style setting is the style itself.
    private(set) var styles: [OpaquePointer?]

    /// The styles the routine added.
    var addedStyles: ArraySlice<OpaquePointer?> { styles[firstStyles...] }

    init(_ set: Typeset, line index: Int) {
        self.index = index
        original = set.typesetter.layoutRecords(line: index)
        runs = set.typesetter.runIndices(line: index).map { UInt16(clamping: $0) }
        styles = set.layout.runs.map { OpaquePointer(bitPattern: $0.style ?? 0) }
        // The typesetter's runs include the ones added for earlier lines.
        while styles.count < set.typesetter.runs.count { styles.append(nil) }
        firstStyles = styles.count
        let records = original.map {
            ATSLayoutRecord(glyphID: $0.glyphID, flags: $0.flags, originalOffset: UInt($0.byteOffset), realPos: fixed($0.x))
        }
        make(UInt32(kATSUDirectDataLayoutRecordATSLayoutRecordCurrent), records)
        make(UInt32(kATSUDirectDataStyleSettingATSUStyleSettingRefArray), styles)
        if styles.count > 1 { make(UInt32(kATSUDirectDataStyleIndexUInt16Array), runs) }
    }

    deinit {
        for array in arrays.values { array.deallocate() }
    }

    @discardableResult
    private func make<Item>(_ selector: UInt32, _ items: [Item]) -> UnsafeMutableRawBufferPointer {
        arrays[selector]?.deallocate()
        let array = UnsafeMutableRawBufferPointer.allocate(byteCount: items.count * MemoryLayout<Item>.stride, alignment: 8)
        items.withUnsafeBytes { array.copyMemory(from: $0) }
        arrays[selector] = array
        return array
    }

    /// An array and how many it holds; none for one that isn't there, all of
    /// whose values are 0, unless it is to be made.
    func array(_ selector: UInt32, create: Bool) throws(ATSUError) -> (bytes: UnsafeMutableRawBufferPointer, count: Int)? {
        switch Int(selector) {
        case Int(kATSUDirectDataLayoutRecordATSLayoutRecordCurrent):
            return arrays[selector].map { ($0, original.count) }
        case Int(kATSUDirectDataStyleSettingATSUStyleSettingRefArray):
            return arrays[selector].map { ($0, styles.count) }
        case Int(kATSUDirectDataAdvanceDeltaFixedArray), Int(kATSUDirectDataBaselineDeltaFixedArray):
            if arrays[selector] == nil, create { make(selector, [Int32](repeating: 0, count: original.count)) }
        case Int(kATSUDirectDataDeviceDeltaSInt16Array), Int(kATSUDirectDataStyleIndexUInt16Array):
            if arrays[selector] == nil, create { make(selector, [UInt16](repeating: 0, count: original.count)) }
        default:
            throw .parameter
        }
        return arrays[selector].map { ($0, original.count) }
    }

    /// The index of a style, added if the line hasn't it.
    func add(_ style: OpaquePointer?) -> Int {
        if let index = styles.firstIndex(of: style) { return index }
        styles.append(style)
        make(UInt32(kATSUDirectDataStyleSettingATSUStyleSettingRefArray), styles)
        return styles.count - 1
    }

    private func values<Item>(_ selector: Int, as type: Item.Type) -> [Item] {
        arrays[UInt32(selector)].map { Array($0.bindMemory(to: type)) } ?? []
    }

    /// Lays the line out as the arrays now have it: a glyph is at its
    /// record's position, moved by its advance and device deltas, and up by
    /// its baseline delta.
    func apply(to typesetter: inout ATSUTypesetter) {
        let records = values(Int(kATSUDirectDataLayoutRecordATSLayoutRecordCurrent), as: ATSLayoutRecord.self)
        let advances = values(Int(kATSUDirectDataAdvanceDeltaFixedArray), as: Int32.self)
        let pixels = values(Int(kATSUDirectDataDeviceDeltaSInt16Array), as: Int16.self)
        let changed = zip(original, records).enumerated().map { index, pair in
            var record = pair.0
            record.glyphID = pair.1.glyphID
            // One that isn't moved keeps what a Fixed rounds off.
            if pair.1.realPos != fixed(record.x) { record.x = points(pair.1.realPos) }
            if !advances.isEmpty { record.x += points(advances[index]) }
            if !pixels.isEmpty { record.x += Double(pixels[index]) }
            return record
        }
        typesetter.setLayoutRecords(changed, line: index, rises: values(Int(kATSUDirectDataBaselineDeltaFixedArray), as: Int32.self).map(points),
                                    runs: values(Int(kATSUDirectDataStyleIndexUInt16Array), as: UInt16.self).map(Int.init))
    }

    static func line(_ reference: OpaquePointer?) throws(ATSUError) -> DirectLine {
        guard let line = lines[ATSUI.key(reference)] else { throw .parameter }
        return line
    }
}

/// Only for a line reference a routine has been given.
@c @implementation
public func ATSUDirectGetLayoutDataArrayPtrFromLineRef(_ iLineRef: OpaquePointer?, _ iDataSelector: UInt32, _ iCreate: QDBoolean,
                                                       _ oLayoutDataArrayPtr: UnsafeMutablePointer<UnsafeMutableRawPointer?>?,
                                                       _ oLayoutDataCount: UnsafeMutablePointer<UInt>?) -> Int32 {
    oLayoutDataArrayPtr?.pointee = nil
    oLayoutDataCount?.pointee = 0
    return ATSUI.status { () throws(ATSUError) in
        guard let found = try DirectLine.line(iLineRef).array(iDataSelector, create: iCreate != boolean(false)) else { return }
        oLayoutDataArrayPtr?.pointee = found.bytes.baseAddress
        oLayoutDataCount?.pointee = UInt(found.count)
    }
}

/// A copy, of the line an offset is on.
@c @implementation
public func ATSUDirectGetLayoutDataArrayPtrFromTextLayout(_ iTextLayout: OpaquePointer?, _ iLineOffset: UInt, _ iDataSelector: UInt32,
                                                          _ oLayoutDataArrayPtr: UnsafeMutablePointer<UnsafeMutableRawPointer?>?,
                                                          _ oLayoutDataCount: UnsafeMutablePointer<UInt>?) -> Int32 {
    oLayoutDataArrayPtr?.pointee = nil
    oLayoutDataCount?.pointee = 0
    return ATSUI.status { () throws(ATSUError) in
        let set = try Typeset(iTextLayout)
        let line = DirectLine(set, line: set.typesetter.lineIndex(of: try set.offset(iLineOffset)))
        guard let found = try line.array(iDataSelector, create: false) else { return }
        oLayoutDataCount?.pointee = UInt(found.count)
        guard let oLayoutDataArrayPtr else { return }
        let copy = UnsafeMutableRawBufferPointer.allocate(byteCount: max(1, found.bytes.count), alignment: 8)
        copy.copyMemory(from: UnsafeRawBufferPointer(found.bytes))
        DirectLine.copies.insert(UInt(bitPattern: copy.baseAddress))
        oLayoutDataArrayPtr.pointee = copy.baseAddress
    }
}

/// Frees a copy; a line's own arrays are its until its routine returns.
@c @implementation
public func ATSUDirectReleaseLayoutDataArrayPtr(_ iLineRef: OpaquePointer?, _ iDataSelector: UInt32,
                                                _ iLayoutDataArrayPtr: UnsafeMutablePointer<UnsafeMutableRawPointer?>?) -> Int32 {
    ATSUI.status { () throws(ATSUError) in
        if iLineRef != nil {
            _ = try DirectLine.line(iLineRef)
        } else if let array = iLayoutDataArrayPtr?.pointee {
            guard DirectLine.copies.remove(UInt(bitPattern: array)) != nil else { throw .parameter }
            array.deallocate()
        }
        iLayoutDataArrayPtr?.pointee = nil
    }
}

@c @implementation
public func ATSUDirectAddStyleSettingRef(_ iLineRef: OpaquePointer?, _ iStyleSettingRef: OpaquePointer?, _ oStyleIndex: UnsafeMutablePointer<UInt16>?) -> Int32 {
    ATSUI.status { () throws(ATSUError) in
        let line = try DirectLine.line(iLineRef)
        _ = try ATSUI.style(iStyleSettingRef)
        oStyleIndex?.pointee = UInt16(clamping: line.add(iStyleSettingRef))
    }
}
