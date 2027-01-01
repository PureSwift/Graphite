// ATSUI's styles, text layouts and font fallbacks (ATSUnicodeObjects.h): each
// call checks what it is given and changes or reads the object in
// ATSUIStorage.swift.

import CQuickDraw
import GraphiteCore
import GraphiteText

/// Tags with their values' bytes, as the calls that set them are given them.
private func set(_ count: UInt, _ tags: UnsafePointer<UInt32>?, _ sizes: UnsafePointer<UInt>?,
                 _ values: UnsafePointer<UnsafeRawPointer?>?, _ body: (UInt32, [UInt8]) throws(ATSUError) -> Void) throws(ATSUError) {
    guard count > 0, let tags, let sizes, let values else { throw .parameter }
    for index in 0 ..< Int(clamping: count) {
        guard let value = values[index] else { throw .invalidAttributeValue }
        try body(tags[index], Array(UnsafeRawBufferPointer(start: value, count: Int(clamping: sizes[index]))))
    }
}

/// Writes what was read of a value, and gives the reading's status.
private func give(_ reading: ATSUReading, _ value: UnsafeMutableRawPointer?, _ size: UnsafeMutablePointer<UInt>?) throws(ATSUError) {
    if let found = reading.size { size?.pointee = UInt(found) }
    if let bytes = reading.bytes, let value { value.copyMemory(from: bytes, byteCount: bytes.count) }
    if reading.status != 0 { throw ATSUError(status: reading.status) }
}

private func give(_ all: [(tag: UInt32, size: Int)], _ info: UnsafeMutablePointer<ATSUAttributeInfo>?, _ capacity: UInt,
                  _ count: UnsafeMutablePointer<UInt>?) {
    fill(info, capacity, with: all.map { ATSUAttributeInfo(fTag: $0.tag, fValueSize: UInt($0.size)) })
    count?.pointee = UInt(all.count)
}

/// The tags to clear; nil for all of them.
private func tags(_ count: UInt, _ tags: UnsafePointer<UInt32>?) -> [UInt32]? {
    count == ATSUI.clearAll ? nil : items(tags, count)
}

/// An offset or a length, of which ATSUI's constants use 32 bits.
private func short(_ value: UInt) -> UInt32 { UInt32(truncatingIfNeeded: value) }

// MARK: Styles

@c @implementation
public func ATSUCreateStyle(_ oStyle: UnsafeMutablePointer<OpaquePointer?>?) -> Int32 {
    guard let oStyle else { return ATSUI.parameter }
    let made = ATSUI.make()
    ATSUI.styles[ATSUI.key(made)] = ATSUI.Style()
    oStyle.pointee = made
    return 0
}

/// All but the reference constant.
@c @implementation
public func ATSUCreateAndCopyStyle(_ iStyle: OpaquePointer?, _ oStyle: UnsafeMutablePointer<OpaquePointer?>?) -> Int32 {
    ATSUI.status { () throws(ATSUError) in
        guard let oStyle else { throw .parameter }
        let copy = try ATSUI.style(iStyle).copy()
        let made = ATSUI.make()
        ATSUI.styles[ATSUI.key(made)] = copy
        oStyle.pointee = made
    }
}

@c @implementation
public func ATSUDisposeStyle(_ iStyle: OpaquePointer?) -> Int32 {
    guard let iStyle else { return ATSUI.parameter }
    guard ATSUI.styles.removeValue(forKey: ATSUI.key(iStyle)) != nil else { return ATSUError.invalidStyle.status }
    ATSUI.dispose(iStyle)
    return 0
}

@c @implementation
public func ATSUSetStyleRefCon(_ iStyle: OpaquePointer?, _ iRefCon: UInt) -> Int32 {
    ATSUI.change(style: iStyle) { $0.refCon = iRefCon }
}

@c @implementation
public func ATSUGetStyleRefCon(_ iStyle: OpaquePointer?, _ oRefCon: UnsafeMutablePointer<UInt>?) -> Int32 {
    ATSUI.status { () throws(ATSUError) in
        guard let oRefCon else { throw .parameter }
        oRefCon.pointee = try ATSUI.style(iStyle).refCon
    }
}

@c @implementation
public func ATSUCompareStyles(_ iFirstStyle: OpaquePointer?, _ iSecondStyle: OpaquePointer?,
                              _ oComparison: UnsafeMutablePointer<UInt16>?) -> Int32 {
    ATSUI.status { () throws(ATSUError) in
        guard iFirstStyle != nil, iSecondStyle != nil, let oComparison else { throw .parameter }
        let first = try ATSUI.style(iFirstStyle), second = try ATSUI.style(iSecondStyle)
        oComparison.pointee = first.compare(to: second).rawValue
    }
}

private func combine(_ source: OpaquePointer?, _ destination: OpaquePointer?, _ body: (inout ATSUI.Style, ATSUI.Style) -> Void) -> Int32 {
    ATSUI.status { () throws(ATSUError) in
        guard source != nil, destination != nil else { throw .parameter }
        let from = try ATSUI.style(source)
        let status = ATSUI.change(style: destination) { body(&$0, from) }
        if status != 0 { throw ATSUError(status: status) }
    }
}

@c @implementation
public func ATSUCopyAttributes(_ iSourceStyle: OpaquePointer?, _ iDestinationStyle: OpaquePointer?) -> Int32 {
    combine(iSourceStyle, iDestinationStyle) { $0.copyAttributes(from: $1) }
}

@c @implementation
public func ATSUOverwriteAttributes(_ iSourceStyle: OpaquePointer?, _ iDestinationStyle: OpaquePointer?) -> Int32 {
    combine(iSourceStyle, iDestinationStyle) { $0.attributes.overwrite(with: $1.attributes) }
}

@c @implementation
public func ATSUUnderwriteAttributes(_ iSourceStyle: OpaquePointer?, _ iDestinationStyle: OpaquePointer?) -> Int32 {
    combine(iSourceStyle, iDestinationStyle) { $0.attributes.underwrite(with: $1.attributes) }
}

@c @implementation
public func ATSUClearStyle(_ iStyle: OpaquePointer?) -> Int32 { ATSUI.change(style: iStyle) { $0.clear() } }

@c @implementation
public func ATSUStyleIsEmpty(_ iStyle: OpaquePointer?, _ oIsClear: UnsafeMutablePointer<QDStoredBoolean>?) -> Int32 {
    ATSUI.status { () throws(ATSUError) in
        guard let oIsClear else { throw .parameter }
        oIsClear.pointee = QDStoredBoolean(try ATSUI.style(iStyle).isEmpty)
    }
}

/// Every baseline is the Roman one here, so none is away from another.
@c @implementation
public func ATSUCalculateBaselineDeltas(_ iStyle: OpaquePointer?, _ iBaselineClass: UInt32, _ oBaselineDeltas: UnsafeMutablePointer<Int32>?) -> Int32 {
    ATSUI.status { () throws(ATSUError) in
        guard let oBaselineDeltas else { throw .parameter }
        _ = try ATSUI.style(iStyle)
        oBaselineDeltas.update(repeating: 0, count: 32)
    }
}

// MARK: Attributes

@c @implementation
public func ATSUSetAttributes(_ iStyle: OpaquePointer?, _ iAttributeCount: UInt, _ iTag: UnsafePointer<UInt32>?, _ iValueSize: UnsafePointer<UInt>?,
                              _ iValue: UnsafePointer<UnsafeRawPointer?>?) -> Int32 {
    ATSUI.change(style: iStyle) { style throws(ATSUError) in
        try set(iAttributeCount, iTag, iValueSize, iValue) { tag, bytes throws(ATSUError) in
            try style.set(tag, to: bytes, format: ATSUI.format)
        }
    }
}

/// A tag that isn't set gives its value all the same, and kATSUNotSetErr.
@c @implementation
public func ATSUGetAttribute(_ iStyle: OpaquePointer?, _ iTag: UInt32, _ iExpectedValueSize: UInt, _ oValue: UnsafeMutableRawPointer?,
                             _ oActualValueSize: UnsafeMutablePointer<UInt>?) -> Int32 {
    ATSUI.status { () throws(ATSUError) in
        let reading = try ATSUI.style(iStyle).read(iTag, capacity: oValue == nil ? nil : Int(clamping: iExpectedValueSize), format: ATSUI.format,
                                                   font: ATSUI.installed.defaultFont ?? 0)
        try give(reading, oValue, oActualValueSize)
    }
}

@c @implementation
public func ATSUGetAllAttributes(_ iStyle: OpaquePointer?, _ oAttributeInfoArray: UnsafeMutablePointer<ATSUAttributeInfo>?,
                                 _ iTagValuePairArraySize: UInt, _ oTagValuePairCount: UnsafeMutablePointer<UInt>?) -> Int32 {
    ATSUI.status { () throws(ATSUError) in
        give(try ATSUI.style(iStyle).attributes.all, oAttributeInfoArray, iTagValuePairArraySize, oTagValuePairCount)
    }
}

@c @implementation
public func ATSUClearAttributes(_ iStyle: OpaquePointer?, _ iTagCount: UInt, _ iTag: UnsafePointer<UInt32>?) -> Int32 {
    ATSUI.change(style: iStyle) { style throws(ATSUError) in
        guard let tags = tags(iTagCount, iTag) else { return style.attributes.clearAll() }
        try style.attributes.clear(tags, kinds: ATSUI.Style.kinds)
    }
}

// MARK: Font features and variations of a style

/// The features are kept and given back; the text is set without them.
@c @implementation
public func ATSUSetFontFeatures(_ iStyle: OpaquePointer?, _ iFeatureCount: UInt, _ iType: UnsafePointer<UInt16>?,
                                _ iSelector: UnsafePointer<UInt16>?) -> Int32 {
    ATSUI.change(style: iStyle) { $0.setFeatures(features(iFeatureCount, iType, iSelector)) }
}

private func features(_ count: UInt, _ types: UnsafePointer<UInt16>?, _ selectors: UnsafePointer<UInt16>?) -> [ATSUI.Style.Feature] {
    zip(items(types, count), items(selectors, count)).map { .init(type: $0, selector: $1) }
}

@c @implementation
public func ATSUGetFontFeature(_ iStyle: OpaquePointer?, _ iFeatureIndex: UInt, _ oFeatureType: UnsafeMutablePointer<UInt16>?,
                               _ oFeatureSelector: UnsafeMutablePointer<UInt16>?) -> Int32 {
    ATSUI.status { () throws(ATSUError) in
        let feature = try ATSUI.style(iStyle).feature(at: Int(clamping: iFeatureIndex))
        oFeatureType?.pointee = feature.type
        oFeatureSelector?.pointee = feature.selector
    }
}

@c @implementation
public func ATSUGetAllFontFeatures(_ iStyle: OpaquePointer?, _ iMaximumFeatureCount: UInt, _ oFeatureType: UnsafeMutablePointer<UInt16>?,
                                   _ oFeatureSelector: UnsafeMutablePointer<UInt16>?, _ oActualFeatureCount: UnsafeMutablePointer<UInt>?) -> Int32 {
    ATSUI.status { () throws(ATSUError) in
        let found = try ATSUI.style(iStyle).features
        fill(oFeatureType, iMaximumFeatureCount, with: found.map(\.type))
        fill(oFeatureSelector, iMaximumFeatureCount, with: found.map(\.selector))
        oActualFeatureCount?.pointee = UInt(found.count)
    }
}

@c @implementation
public func ATSUClearFontFeatures(_ iStyle: OpaquePointer?, _ iFeatureCount: UInt, _ iType: UnsafePointer<UInt16>?,
                                  _ iSelector: UnsafePointer<UInt16>?) -> Int32 {
    ATSUI.change(style: iStyle) { style in
        if iFeatureCount == ATSUI.clearAll { style.clearAllFeatures() } else { style.clearFeatures(features(iFeatureCount, iType, iSelector)) }
    }
}

@c @implementation
public func ATSUSetVariations(_ iStyle: OpaquePointer?, _ iVariationCount: UInt, _ iAxes: UnsafePointer<UInt32>?, _ iValue: UnsafePointer<Int32>?) -> Int32 {
    ATSUI.change(style: iStyle) { style in
        for (axis, value) in zip(items(iAxes, iVariationCount), items(iValue, iVariationCount)) { style.setVariation(axis: axis, to: value) }
    }
}

@c @implementation
public func ATSUGetFontVariationValue(_ iStyle: OpaquePointer?, _ iFontVariationAxis: UInt32, _ oFontVariationValue: UnsafeMutablePointer<Int32>?) -> Int32 {
    ATSUI.status { () throws(ATSUError) in
        let value = try ATSUI.style(iStyle).variation(axis: iFontVariationAxis)
        oFontVariationValue?.pointee = value
    }
}

@c @implementation
public func ATSUGetAllFontVariations(_ iStyle: OpaquePointer?, _ iVariationCount: UInt, _ oVariationAxes: UnsafeMutablePointer<UInt32>?,
                                     _ oFontVariationValues: UnsafeMutablePointer<Int32>?, _ oActualVariationCount: UnsafeMutablePointer<UInt>?) -> Int32 {
    ATSUI.status { () throws(ATSUError) in
        let found = try ATSUI.style(iStyle).allVariations
        fill(oVariationAxes, iVariationCount, with: found.map(\.axis))
        fill(oFontVariationValues, iVariationCount, with: found.map(\.value))
        oActualVariationCount?.pointee = UInt(found.count)
    }
}

@c @implementation
public func ATSUClearFontVariations(_ iStyle: OpaquePointer?, _ iAxisCount: UInt, _ iAxis: UnsafePointer<UInt32>?) -> Int32 {
    ATSUI.change(style: iStyle) { style in
        if let axes = tags(iAxisCount, iAxis) { style.clearVariations(axes) } else { style.clearAllVariations() }
    }
}

// MARK: Layouts

@c @implementation
public func ATSUCreateTextLayout(_ oTextLayout: UnsafeMutablePointer<OpaquePointer?>?) -> Int32 {
    guard let oTextLayout else { return ATSUI.parameter }
    let made = ATSUI.make()
    ATSUI.layouts[ATSUI.key(made)] = ATSUI.Layout()
    oTextLayout.pointee = made
    return 0
}

@c @implementation
public func ATSUCreateAndCopyTextLayout(_ iTextLayout: OpaquePointer?, _ oTextLayout: UnsafeMutablePointer<OpaquePointer?>?) -> Int32 {
    ATSUI.status { () throws(ATSUError) in
        guard let oTextLayout else { throw .parameter }
        let copy = try ATSUI.layout(iTextLayout).copy()
        let made = ATSUI.make()
        ATSUI.layouts[ATSUI.key(made)] = copy
        oTextLayout.pointee = made
    }
}

@c @implementation
public func ATSUDisposeTextLayout(_ iTextLayout: OpaquePointer?) -> Int32 {
    guard let iTextLayout else { return ATSUI.parameter }
    let key = ATSUI.key(iTextLayout)
    guard ATSUI.layouts.removeValue(forKey: key) != nil else { return ATSUError.invalidTextLayout.status }
    ATSUI.backgrounds[key] = nil
    ATSUI.dispose(iTextLayout)
    return 0
}

private func setText(_ layout: OpaquePointer?, _ text: UnsafeRawPointer?, isHandle: Bool, _ offset: UInt, _ length: UInt, _ total: UInt) -> Int32 {
    ATSUI.change(layout: layout) { layout throws(ATSUError) in
        try layout.setText(address: UInt(bitPattern: text), isHandle: isHandle, offset: short(offset), length: short(length), total: Int(clamping: total))
    }
}

/// Run lengths that go past the text are an error, and give a layout too.
private func create(_ text: UnsafeRawPointer?, isHandle: Bool, _ offset: UInt, _ length: UInt, _ total: UInt, _ runCount: UInt,
                    _ runLengths: UnsafePointer<UInt>?, _ styles: UnsafePointer<OpaquePointer?>?,
                    _ result: UnsafeMutablePointer<OpaquePointer?>?) -> Int32 {
    guard let result else { return ATSUI.parameter }
    result.pointee = nil
    let lengths = items(runLengths, runCount).map(short), keys = items(styles, runCount).map { ATSUI.key($0) }
    var made: OpaquePointer?
    _ = ATSUCreateTextLayout(&made)
    var status = setText(made, text, isHandle: isHandle, offset, length, total)
    if status == 0, lengths.count != keys.count || !keys.allSatisfy({ ATSUI.styles[$0] != nil }) { status = ATSUError.invalidStyle.status }
    guard status == 0 else {
        _ = ATSUDisposeTextLayout(made)
        return status
    }
    result.pointee = made
    return ATSUI.change(layout: made) { layout throws(ATSUError) in try layout.setRuns(lengths, styles: keys) }
}

@c @implementation
public func ATSUCreateTextLayoutWithTextPtr(_ iText: UnsafePointer<UInt16>?, _ iTextOffset: UInt, _ iTextLength: UInt, _ iTextTotalLength: UInt,
                                            _ iNumberOfRuns: UInt, _ iRunLengths: UnsafePointer<UInt>?, _ iStyles: UnsafePointer<OpaquePointer?>?,
                                            _ oTextLayout: UnsafeMutablePointer<OpaquePointer?>?) -> Int32 {
    create(iText, isHandle: false, iTextOffset, iTextLength, iTextTotalLength, iNumberOfRuns, iRunLengths, iStyles, oTextLayout)
}

@c @implementation
public func ATSUCreateTextLayoutWithTextHandle(_ iText: UnsafeMutablePointer<UnsafeMutablePointer<UInt16>?>?, _ iTextOffset: UInt, _ iTextLength: UInt,
                                               _ iTextTotalLength: UInt, _ iNumberOfRuns: UInt, _ iRunLengths: UnsafePointer<UInt>?,
                                               _ iStyles: UnsafePointer<OpaquePointer?>?, _ oTextLayout: UnsafeMutablePointer<OpaquePointer?>?) -> Int32 {
    create(iText, isHandle: true, iTextOffset, iTextLength, iTextTotalLength, iNumberOfRuns, iRunLengths, iStyles, oTextLayout)
}

@c @implementation
public func ATSUSetTextPointerLocation(_ iTextLayout: OpaquePointer?, _ iText: UnsafePointer<UInt16>?, _ iTextOffset: UInt, _ iTextLength: UInt,
                                       _ iTextTotalLength: UInt) -> Int32 {
    setText(iTextLayout, iText, isHandle: false, iTextOffset, iTextLength, iTextTotalLength)
}

@c @implementation
public func ATSUSetTextHandleLocation(_ iTextLayout: OpaquePointer?, _ iText: UnsafeMutablePointer<UnsafeMutablePointer<UInt16>?>?, _ iTextOffset: UInt,
                                      _ iTextLength: UInt, _ iTextTotalLength: UInt) -> Int32 {
    setText(iTextLayout, iText, isHandle: true, iTextOffset, iTextLength, iTextTotalLength)
}

@c @implementation
public func ATSUGetTextLocation(_ iTextLayout: OpaquePointer?, _ oText: UnsafeMutablePointer<UnsafeMutableRawPointer?>?,
                                _ oTextIsStoredInHandle: UnsafeMutablePointer<QDStoredBoolean>?, _ oOffset: UnsafeMutablePointer<UInt>?,
                                _ oTextLength: UnsafeMutablePointer<UInt>?, _ oTextTotalLength: UnsafeMutablePointer<UInt>?) -> Int32 {
    ATSUI.status { () throws(ATSUError) in
        guard let text = try ATSUI.layout(iTextLayout).text else { throw .invalidTextLayout }
        oText?.pointee = UnsafeMutableRawPointer(bitPattern: text.address)
        oTextIsStoredInHandle?.pointee = QDStoredBoolean(text.isHandle)
        oOffset?.pointee = UInt(text.offset)
        oTextLength?.pointee = UInt(text.length)
        oTextTotalLength?.pointee = UInt(text.total)
    }
}

@c @implementation
public func ATSUTextDeleted(_ iTextLayout: OpaquePointer?, _ iDeletedRangeStart: UInt, _ iDeletedRangeLength: UInt) -> Int32 {
    ATSUI.change(layout: iTextLayout) { layout throws(ATSUError) in
        try layout.deleteText(at: Int(clamping: iDeletedRangeStart), count: Int(clamping: short(iDeletedRangeLength)))
    }
}

@c @implementation
public func ATSUTextInserted(_ iTextLayout: OpaquePointer?, _ iInsertionLocation: UInt, _ iInsertionLength: UInt) -> Int32 {
    ATSUI.change(layout: iTextLayout) { layout throws(ATSUError) in
        try layout.insertText(at: Int(clamping: iInsertionLocation), count: Int(clamping: iInsertionLength))
    }
}

@c @implementation
public func ATSUTextMoved(_ iTextLayout: OpaquePointer?, _ iNewLocation: UnsafePointer<UInt16>?) -> Int32 {
    ATSUI.change(layout: iTextLayout) { layout throws(ATSUError) in try layout.moveText(to: UInt(bitPattern: iNewLocation)) }
}

@c @implementation
public func ATSUSetTextLayoutRefCon(_ iTextLayout: OpaquePointer?, _ iRefCon: UInt) -> Int32 {
    ATSUI.change(layout: iTextLayout) { $0.refCon = iRefCon }
}

@c @implementation
public func ATSUGetTextLayoutRefCon(_ iTextLayout: OpaquePointer?, _ oRefCon: UnsafeMutablePointer<UInt>?) -> Int32 {
    ATSUI.status { () throws(ATSUError) in
        guard let oRefCon else { throw .parameter }
        oRefCon.pointee = try ATSUI.layout(iTextLayout).refCon
    }
}

/// Nothing is kept from one call to the next that could be out of date.
@c @implementation
public func ATSUClearLayoutCache(_ iTextLayout: OpaquePointer?, _ iLineStart: UInt) -> Int32 {
    ATSUI.status { () throws(ATSUError) in _ = try ATSUI.layout(iTextLayout) }
}

@c @implementation
public func ATSUIdle(_ iTextLayout: OpaquePointer?) -> Int32 {
    ATSUI.status { () throws(ATSUError) in _ = try ATSUI.layout(iTextLayout) }
}

// MARK: Runs

/// A layout without a text is the first thing wrong, before its style.
@c @implementation
public func ATSUSetRunStyle(_ iTextLayout: OpaquePointer?, _ iStyle: OpaquePointer?, _ iRunStart: UInt, _ iRunLength: UInt) -> Int32 {
    ATSUI.change(layout: iTextLayout) { layout throws(ATSUError) in
        guard layout.text != nil else { throw .invalidTextLayout }
        guard iStyle != nil else { throw .invalidStyle }
        try layout.setRunStyle(ATSUI.key(iStyle), offset: short(iRunStart), length: short(iRunLength))
    }
}

@c @implementation
public func ATSUGetRunStyle(_ iTextLayout: OpaquePointer?, _ iOffset: UInt, _ oStyle: UnsafeMutablePointer<OpaquePointer?>?,
                            _ oRunStart: UnsafeMutablePointer<UInt>?, _ oRunLength: UnsafeMutablePointer<UInt>?) -> Int32 {
    ATSUI.status { () throws(ATSUError) in
        let run = try ATSUI.layout(iTextLayout).run(at: short(iOffset))
        oStyle?.pointee = OpaquePointer(bitPattern: run.style ?? 0)
        oRunStart?.pointee = UInt(run.start)
        oRunLength?.pointee = UInt(run.length)
    }
}

/// The style becomes what every style of the range has set the same.
@c @implementation
public func ATSUGetContinuousAttributes(_ iTextLayout: OpaquePointer?, _ iOffset: UInt, _ iLength: UInt, _ oStyle: OpaquePointer?) -> Int32 {
    ATSUI.status { () throws(ATSUError) in
        guard iTextLayout != nil, oStyle != nil else { throw .parameter }
        var common = try ATSUI.layout(iTextLayout).continuousStyle(offset: short(iOffset), length: short(iLength)) { ATSUI.styles[$0] }
        common.refCon = try ATSUI.style(oStyle).refCon
        ATSUI.styles[ATSUI.key(oStyle)] = common
    }
}

// MARK: Layout controls

@c @implementation
public func ATSUSetLayoutControls(_ iTextLayout: OpaquePointer?, _ iAttributeCount: UInt, _ iTag: UnsafePointer<UInt32>?,
                                  _ iValueSize: UnsafePointer<UInt>?, _ iValue: UnsafePointer<UnsafeRawPointer?>?) -> Int32 {
    ATSUI.change(layout: iTextLayout) { layout throws(ATSUError) in
        try set(iAttributeCount, iTag, iValueSize, iValue) { tag, bytes throws(ATSUError) in
            try layout.setControl(tag, to: bytes, format: ATSUI.format)
        }
    }
}

@c @implementation
public func ATSUGetLayoutControl(_ iTextLayout: OpaquePointer?, _ iTag: UInt32, _ iExpectedValueSize: UInt, _ oValue: UnsafeMutableRawPointer?,
                                 _ oActualValueSize: UnsafeMutablePointer<UInt>?) -> Int32 {
    ATSUI.status { () throws(ATSUError) in
        let layout = try ATSUI.layout(iTextLayout)
        try give(layout.readControl(iTag, capacity: oValue == nil ? nil : Int(clamping: iExpectedValueSize), format: ATSUI.format), oValue, oActualValueSize)
    }
}

@c @implementation
public func ATSUGetAllLayoutControls(_ iTextLayout: OpaquePointer?, _ oAttributeInfoArray: UnsafeMutablePointer<ATSUAttributeInfo>?,
                                     _ iTagValuePairArraySize: UInt, _ oTagValuePairCount: UnsafeMutablePointer<UInt>?) -> Int32 {
    ATSUI.status { () throws(ATSUError) in
        give(try ATSUI.layout(iTextLayout).controls.all, oAttributeInfoArray, iTagValuePairArraySize, oTagValuePairCount)
    }
}

@c @implementation
public func ATSUClearLayoutControls(_ iTextLayout: OpaquePointer?, _ iTagCount: UInt, _ iTag: UnsafePointer<UInt32>?) -> Int32 {
    ATSUI.change(layout: iTextLayout) { layout throws(ATSUError) in try layout.clearControls(tags(iTagCount, iTag)) }
}

@c @implementation
public func ATSUCopyLayoutControls(_ iSourceTextLayout: OpaquePointer?, _ iDestTextLayout: OpaquePointer?) -> Int32 {
    guard iSourceTextLayout != nil, iDestTextLayout != nil else { return ATSUI.parameter }
    return ATSUI.change(layout: iDestTextLayout) { layout throws(ATSUError) in layout.copyControls(from: try ATSUI.layout(iSourceTextLayout)) }
}

// MARK: Line controls

@c @implementation
public func ATSUSetLineControls(_ iTextLayout: OpaquePointer?, _ iLineStart: UInt, _ iAttributeCount: UInt, _ iTag: UnsafePointer<UInt32>?,
                                _ iValueSize: UnsafePointer<UInt>?, _ iValue: UnsafePointer<UnsafeRawPointer?>?) -> Int32 {
    ATSUI.change(layout: iTextLayout) { layout throws(ATSUError) in
        try set(iAttributeCount, iTag, iValueSize, iValue) { tag, bytes throws(ATSUError) in
            try layout.setLineControl(tag, to: bytes, line: short(iLineStart), format: ATSUI.format)
        }
    }
}

/// A tag the line hasn't gives the layout's value, and kATSUNotSetErr.
@c @implementation
public func ATSUGetLineControl(_ iTextLayout: OpaquePointer?, _ iLineStart: UInt, _ iTag: UInt32, _ iExpectedValueSize: UInt,
                               _ oValue: UnsafeMutableRawPointer?, _ oActualValueSize: UnsafeMutablePointer<UInt>?) -> Int32 {
    ATSUI.status { () throws(ATSUError) in
        let layout = try ATSUI.layout(iTextLayout)
        let capacity = oValue == nil ? nil : Int(clamping: iExpectedValueSize)
        try give(try layout.readLineControl(iTag, line: short(iLineStart), capacity: capacity, format: ATSUI.format), oValue, oActualValueSize)
    }
}

@c @implementation
public func ATSUGetAllLineControls(_ iTextLayout: OpaquePointer?, _ iLineStart: UInt, _ oAttributeInfoArray: UnsafeMutablePointer<ATSUAttributeInfo>?,
                                   _ iTagValuePairArraySize: UInt, _ oTagValuePairCount: UnsafeMutablePointer<UInt>?) -> Int32 {
    ATSUI.status { () throws(ATSUError) in
        let all = try ATSUI.layout(iTextLayout).allLineControls(line: short(iLineStart))
        give(all, oAttributeInfoArray, iTagValuePairArraySize, oTagValuePairCount)
    }
}

@c @implementation
public func ATSUClearLineControls(_ iTextLayout: OpaquePointer?, _ iLineStart: UInt, _ iTagCount: UInt, _ iTag: UnsafePointer<UInt32>?) -> Int32 {
    ATSUI.change(layout: iTextLayout) { layout throws(ATSUError) in try layout.clearLineControls(tags(iTagCount, iTag), line: short(iLineStart)) }
}

@c @implementation
public func ATSUCopyLineControls(_ iSourceTextLayout: OpaquePointer?, _ iSourceLineStart: UInt, _ iDestTextLayout: OpaquePointer?,
                                 _ iDestLineStart: UInt) -> Int32 {
    guard iSourceTextLayout != nil, iDestTextLayout != nil else { return ATSUI.parameter }
    return ATSUI.change(layout: iDestTextLayout) { layout throws(ATSUError) in
        try layout.copyLineControls(from: try ATSUI.layout(iSourceTextLayout), line: short(iSourceLineStart), to: short(iDestLineStart))
    }
}

// MARK: Tabs

@c @implementation
public func ATSUSetTabArray(_ iTextLayout: OpaquePointer?, _ iTabs: UnsafePointer<ATSUTab>?, _ iTabCount: UInt) -> Int32 {
    guard iTabCount == 0 || iTabs != nil else { return ATSUI.parameter }
    return ATSUI.change(layout: iTextLayout) { $0.setTabs(items(iTabs, iTabCount).map { .init(position: $0.tabPosition, type: $0.tabType) }) }
}

@c @implementation
public func ATSUGetTabArray(_ iTextLayout: OpaquePointer?, _ iMaxTabCount: UInt, _ oTabs: UnsafeMutablePointer<ATSUTab>?,
                            _ oTabCount: UnsafeMutablePointer<UInt>?) -> Int32 {
    ATSUI.status { () throws(ATSUError) in
        let tabs = try ATSUI.layout(iTextLayout).tabs
        fill(oTabs, iMaxTabCount, with: tabs.map { ATSUTab(tabPosition: $0.position, tabType: $0.type) })
        oTabCount?.pointee = UInt(tabs.count)
    }
}

// MARK: Font fallbacks

@c @implementation
public func ATSUCreateFontFallbacks(_ oFontFallback: UnsafeMutablePointer<OpaquePointer?>?) -> Int32 {
    guard let oFontFallback else { return ATSUI.parameter }
    let made = ATSUI.make()
    ATSUI.fallbacks[ATSUI.key(made)] = GraphiteText.ATSUFontFallbacks()
    oFontFallback.pointee = made
    return 0
}

@c @implementation
public func ATSUDisposeFontFallbacks(_ iFontFallbacks: OpaquePointer?) -> Int32 {
    guard let iFontFallbacks, ATSUI.fallbacks.removeValue(forKey: ATSUI.key(iFontFallbacks)) != nil else { return ATSUI.parameter }
    ATSUI.dispose(iFontFallbacks)
    return 0
}

private func give(_ fallbacks: GraphiteText.ATSUFontFallbacks, _ capacity: UInt, _ fonts: UnsafeMutablePointer<UInt32>?, _ method: UnsafeMutablePointer<UInt16>?,
                  _ count: UnsafeMutablePointer<UInt>?) {
    fill(fonts, capacity, with: fallbacks.fonts)
    method?.pointee = fallbacks.method
    count?.pointee = UInt(fallbacks.fonts.count)
}

@c @implementation
public func ATSUSetObjFontFallbacks(_ iFontFallbacks: OpaquePointer?, _ iFontFallbacksCount: UInt, _ iFonts: UnsafePointer<UInt32>?,
                                    _ iFontFallbackMethod: UInt16) -> Int32 {
    guard var found = ATSUI.fallbacks[ATSUI.key(iFontFallbacks)] else { return ATSUI.parameter }
    return ATSUI.status { () throws(ATSUError) in
        try found.set(fonts: items(iFonts, iFontFallbacksCount), method: iFontFallbackMethod, isFont: ATSUI.isFont)
        ATSUI.fallbacks[ATSUI.key(iFontFallbacks)] = found
    }
}

@c @implementation
public func ATSUGetObjFontFallbacks(_ iFontFallbacks: OpaquePointer?, _ iMaxFontFallbacksCount: UInt, _ oFonts: UnsafeMutablePointer<UInt32>?,
                                    _ oFontFallbackMethod: UnsafeMutablePointer<UInt16>?, _ oActualFallbacksCount: UnsafeMutablePointer<UInt>?) -> Int32 {
    guard let found = ATSUI.fallbacks[ATSUI.key(iFontFallbacks)] else { return ATSUI.parameter }
    give(found, iMaxFontFallbacksCount, oFonts, oFontFallbackMethod, oActualFallbacksCount)
    return 0
}

/// Fonts that are none set nothing, and are no error.
@c @implementation
public func ATSUSetFontFallbacks(_ iFontFallbacksCount: UInt, _ iFontIDs: UnsafePointer<UInt32>?, _ iFontFallbackMethod: UInt16) -> Int32 {
    try? ATSUI.globalFallbacks.set(fonts: items(iFontIDs, iFontFallbacksCount), method: iFontFallbackMethod, isFont: ATSUI.isFont)
    return 0
}

@c @implementation
public func ATSUGetFontFallbacks(_ iMaxFontFallbacksCount: UInt, _ oFontIDs: UnsafeMutablePointer<UInt32>?,
                                 _ oFontFallbackMethod: UnsafeMutablePointer<UInt16>?, _ oActualFallbacksCount: UnsafeMutablePointer<UInt>?) -> Int32 {
    give(ATSUI.globalFallbacks, iMaxFontFallbacksCount, oFontIDs, oFontFallbackMethod, oActualFallbacksCount)
    return 0
}

@c @implementation
public func ATSUSetTransientFontMatching(_ iTextLayout: OpaquePointer?, _ iTransientFontMatching: QDBoolean) -> Int32 {
    ATSUI.change(layout: iTextLayout) { layout throws(ATSUError) in
        try layout.setTransientFontMatching(iTransientFontMatching != boolean(false))
    }
}

@c @implementation
public func ATSUGetTransientFontMatching(_ iTextLayout: OpaquePointer?, _ oTransientFontMatching: UnsafeMutablePointer<QDStoredBoolean>?) -> Int32 {
    ATSUI.status { () throws(ATSUError) in
        let isOn = try ATSUI.layout(iTextLayout).transientFontMatching()
        oTransientFontMatching?.pointee = QDStoredBoolean(isOn)
    }
}

/// The fonts a character is looked for in, by the layout's fallbacks or
/// every layout's: the ones listed, and unless only they count, the others.
private func candidates(for layout: ATSUI.Layout) -> [UInt32] {
    let own = layout.controls[ATSULayoutControl.lineFontFallbacks].flatMap { bytes in
        bytes.count == MemoryLayout<UInt>.size ? ATSUI.fallbacks[bytes.withUnsafeBytes { $0.loadUnaligned(as: UInt.self) }] : nil
    }
    let fallbacks = own ?? ATSUI.globalFallbacks
    let onlyListed: UInt16 = 3                                          // kATSUSequentialFallbacksExclusive
    return fallbacks.fonts + (fallbacks.method == onlyListed ? [] : ATSUI.installed.catalog.fonts.map { ATSUI.installed.reference($0) })
}

/// The first characters that the font of their run hasn't, and a font that
/// has the first of them.
@c @implementation
public func ATSUMatchFontsToText(_ iTextLayout: OpaquePointer?, _ iTextStart: UInt, _ iTextLength: UInt, _ oFontID: UnsafeMutablePointer<UInt32>?,
                                 _ oChangedOffset: UnsafeMutablePointer<UInt>?, _ oChangedLength: UnsafeMutablePointer<UInt>?) -> Int32 {
    ATSUI.status { () throws(ATSUError) in
        let set = try Typeset(iTextLayout)
        let range = try set.typesetter.characters(offset: short(iTextStart), length: short(iTextLength))
        oFontID?.pointee = 0
        oChangedOffset?.pointee = UInt(range.lowerBound)
        oChangedLength?.pointee = 0
        let missing = set.typesetter.missingCharacters(in: range)
        guard let first = missing.first else { return }
        oChangedOffset?.pointee = UInt(first.offset)
        var found: UInt32?
        for font in candidates(for: set.layout) where found == nil {
            if let face = ATSUI.installed.face(font), face.glyphID(for: first.character) != 0 { found = font }
        }
        guard let found, let face = ATSUI.installed.face(found) else {
            oChangedLength?.pointee = UInt(missing.last!.end - first.offset)
            throw ATSUError(status: Int32(kATSUFontsNotMatched))
        }
        // As far as the font has the characters that follow, too.
        let matched = missing.prefix { face.glyphID(for: $0.character) != 0 }
        oChangedLength?.pointee = UInt(matched.last!.end - first.offset)
        oFontID?.pointee = found
        throw ATSUError(status: Int32(kATSUFontsMatched))
    }
}
