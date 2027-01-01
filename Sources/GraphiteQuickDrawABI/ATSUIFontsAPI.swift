// ATSUI's fonts (ATSUnicodeFonts.h): the machine's, by number, family or
// name, and the names, features, tracking and variations their tables have.

import CQuickDraw
import GraphiteCore
import GraphiteText

private let invalidFont = ATSUError.invalidFont.status

/// Writes as much of a name as the buffer holds, and its whole length.
private func give(_ record: FontNames.Record, _ capacity: UInt, _ name: UnsafeMutablePointer<CChar>?, _ length: UnsafeMutablePointer<UInt>?) {
    fill(name, capacity, with: record.bytes.map { CChar(bitPattern: $0) })
    length?.pointee = UInt(record.bytes.count)
}

/// What a table of a font has, read for one call.
private func withTable<Table>(_ font: UInt32, _ tag: GraphiteCore.FourCharCode, _ make: ([UInt8]?) -> Table, _ body: (Table) throws(ATSUError) -> Void) -> Int32 {
    guard let face = ATSUI.installed.face(font) else { return invalidFont }
    return ATSUI.status { () throws(ATSUError) in try body(make(face.table(tag))) }
}

// MARK: Installed fonts

@c @implementation
public func ATSUFontCount(_ oFontCount: UnsafeMutablePointer<UInt>?) -> Int32 {
    guard let oFontCount else { return ATSUI.parameter }
    oFontCount.pointee = UInt(ATSUI.installed.catalog.fonts.count)
    return 0
}

@c @implementation
public func ATSUGetFontIDs(_ oFontIDs: UnsafeMutablePointer<UInt32>?, _ iArraySize: UInt, _ oFontCount: UnsafeMutablePointer<UInt>?) -> Int32 {
    let fonts = ATSUI.installed.catalog.fonts
    fill(oFontIDs, iArraySize, with: fonts.prefix(Int(clamping: iArraySize)).map { ATSUI.installed.reference($0) })
    oFontCount?.pointee = UInt(fonts.count)
    return 0
}

/// The family's font nearest the style.
@c @implementation
public func ATSUFONDtoFontID(_ iFONDNumber: Int16, _ iFONDStyle: UInt8, _ oFontID: UnsafeMutablePointer<UInt32>?) -> Int32 {
    guard let oFontID else { return ATSUI.parameter }
    oFontID.pointee = 0
    guard let found = ATSUI.installed.catalog.instance(of: iFONDNumber, style: TextStyle(rawValue: iFONDStyle)) else { return invalidFont }
    oFontID.pointee = ATSUI.installed.reference(found.font)
    return 0
}

@c @implementation
public func ATSUFontIDtoFOND(_ iFontID: UInt32, _ oFONDNumber: UnsafeMutablePointer<Int16>?, _ oFONDStyle: UnsafeMutablePointer<UInt8>?) -> Int32 {
    guard let entry = ATSUI.installed.entry(iFontID), let own = ATSUI.installed.catalog.instance(of: entry) else { return invalidFont }
    oFONDNumber?.pointee = own.family
    oFONDStyle?.pointee = own.style.rawValue
    return 0
}

// MARK: Names

@c @implementation
public func ATSUCountFontNames(_ iFontID: UInt32, _ oFontNameCount: UnsafeMutablePointer<UInt>?) -> Int32 {
    guard let names = ATSUI.installed.names(iFontID) else { return invalidFont }
    oFontNameCount?.pointee = UInt(names.records.count)
    return 0
}

@c @implementation
public func ATSUGetIndFontName(_ iFontID: UInt32, _ iFontNameIndex: UInt, _ iMaximumNameLength: UInt, _ oName: UnsafeMutablePointer<CChar>?,
                               _ oActualNameLength: UnsafeMutablePointer<UInt>?, _ oFontNameCode: UnsafeMutablePointer<UInt32>?,
                               _ oFontNamePlatform: UnsafeMutablePointer<UInt32>?, _ oFontNameScript: UnsafeMutablePointer<UInt32>?,
                               _ oFontNameLanguage: UnsafeMutablePointer<UInt32>?) -> Int32 {
    guard let names = ATSUI.installed.names(iFontID) else { return invalidFont }
    guard iFontNameIndex < UInt(names.records.count) else { return ATSUError.noFontName.status }
    let record = names.records[Int(iFontNameIndex)]
    give(record, iMaximumNameLength, oName, oActualNameLength)
    oFontNameCode?.pointee = UInt32(record.code)
    oFontNamePlatform?.pointee = UInt32(record.platform)
    oFontNameScript?.pointee = UInt32(record.script)
    oFontNameLanguage?.pointee = UInt32(record.language)
    return 0
}

/// The first of the font's names that matches.
@c @implementation
public func ATSUFindFontName(_ iFontID: UInt32, _ iFontNameCode: UInt32, _ iFontNamePlatform: UInt32, _ iFontNameScript: UInt32,
                             _ iFontNameLanguage: UInt32, _ iMaximumNameLength: UInt, _ oName: UnsafeMutablePointer<CChar>?,
                             _ oActualNameLength: UnsafeMutablePointer<UInt>?, _ oFontNameIndex: UnsafeMutablePointer<UInt>?) -> Int32 {
    guard let names = ATSUI.installed.names(iFontID) else { return invalidFont }
    guard let found = names.find(code: iFontNameCode, platform: iFontNamePlatform, script: iFontNameScript, language: iFontNameLanguage) else {
        return ATSUError.noFontName.status
    }
    give(found.record, iMaximumNameLength, oName, oActualNameLength)
    oFontNameIndex?.pointee = UInt(found.index)
    return 0
}

@c @implementation
public func ATSUFindFontFromName(_ iName: UnsafeRawPointer?, _ iNameLength: UInt, _ iFontNameCode: UInt32, _ iFontNamePlatform: UInt32,
                                 _ iFontNameScript: UInt32, _ iFontNameLanguage: UInt32, _ oFontID: UnsafeMutablePointer<UInt32>?) -> Int32 {
    guard let iName, let oFontID else { return ATSUI.parameter }
    let name = Array(UnsafeRawBufferPointer(start: iName, count: Int(clamping: iNameLength)))
    let found = ATSUI.installed.font(named: name, code: iFontNameCode, platform: iFontNamePlatform, script: iFontNameScript, language: iFontNameLanguage)
    oFontID.pointee = found ?? 0
    return found == nil ? invalidFont : 0
}

// MARK: Features

@c @implementation
public func ATSUCountFontFeatureTypes(_ iFontID: UInt32, _ oTypeCount: UnsafeMutablePointer<UInt>?) -> Int32 {
    withTable(iFontID, "feat", FontFeatures.init(table:)) { oTypeCount?.pointee = UInt($0.features.count) }
}

@c @implementation
public func ATSUCountFontFeatureSelectors(_ iFontID: UInt32, _ iType: UInt16, _ oSelectorCount: UnsafeMutablePointer<UInt>?) -> Int32 {
    withTable(iFontID, "feat", FontFeatures.init(table:)) { oSelectorCount?.pointee = UInt($0.feature(iType)?.selectors.count ?? 0) }
}

@c @implementation
public func ATSUGetFontFeatureTypes(_ iFontID: UInt32, _ iMaximumTypes: UInt, _ oTypes: UnsafeMutablePointer<UInt16>?,
                                    _ oActualTypeCount: UnsafeMutablePointer<UInt>?) -> Int32 {
    withTable(iFontID, "feat", FontFeatures.init(table:)) {
        fill(oTypes, iMaximumTypes, with: $0.features.map(\.type))
        oActualTypeCount?.pointee = UInt($0.features.count)
    }
}

@c @implementation
public func ATSUGetFontFeatureSelectors(_ iFontID: UInt32, _ iType: UInt16, _ iMaximumSelectors: UInt, _ oSelectors: UnsafeMutablePointer<UInt16>?,
                                        _ oSelectorIsOnByDefault: UnsafeMutablePointer<QDStoredBoolean>?,
                                        _ oActualSelectorCount: UnsafeMutablePointer<UInt>?,
                                        _ oIsMutuallyExclusive: UnsafeMutablePointer<QDStoredBoolean>?) -> Int32 {
    withTable(iFontID, "feat", FontFeatures.init(table:)) {
        let feature = $0.feature(iType), selectors = feature?.selectors ?? []
        fill(oSelectors, iMaximumSelectors, with: selectors.map(\.selector))
        fill(oSelectorIsOnByDefault, iMaximumSelectors, with: selectors.map { QDStoredBoolean($0.isDefault) })
        oActualSelectorCount?.pointee = UInt(selectors.count)
        oIsMutuallyExclusive?.pointee = QDStoredBoolean(feature?.isExclusive == true)
    }
}

@c @implementation
public func ATSUGetFontFeatureNameCode(_ iFontID: UInt32, _ iType: UInt16, _ iSelector: UInt16, _ oNameCode: UnsafeMutablePointer<UInt32>?) -> Int32 {
    withTable(iFontID, "feat", FontFeatures.init(table:)) { features throws(ATSUError) in
        guard let code = features.nameCode(type: iType, selector: iSelector) else { throw .notSet }
        oNameCode?.pointee = UInt32(code)
    }
}

// MARK: Tracking

/// kATSUStronglyVertical.
private let vertical: UInt16 = 1

@c @implementation
public func ATSUCountFontTracking(_ iFontID: UInt32, _ iCharacterOrientation: UInt16, _ oTrackingCount: UnsafeMutablePointer<UInt>?) -> Int32 {
    withTable(iFontID, "trak", FontTracking.init(table:)) {
        oTrackingCount?.pointee = UInt($0.settings(vertical: iCharacterOrientation == vertical).count)
    }
}

@c @implementation
public func ATSUGetIndFontTracking(_ iFontID: UInt32, _ iCharacterOrientation: UInt16, _ iTrackIndex: UInt,
                                   _ oFontTrackingValue: UnsafeMutablePointer<Int32>?, _ oNameCode: UnsafeMutablePointer<UInt32>?) -> Int32 {
    withTable(iFontID, "trak", FontTracking.init(table:)) { tracking throws(ATSUError) in
        let settings = tracking.settings(vertical: iCharacterOrientation == vertical)
        guard iTrackIndex < UInt(settings.count) else { throw .notSet }
        oFontTrackingValue?.pointee = settings[Int(iTrackIndex)].value
        oNameCode?.pointee = UInt32(settings[Int(iTrackIndex)].nameCode)
    }
}

// MARK: Variations

@c @implementation
public func ATSUCountFontVariations(_ iFontID: UInt32, _ oVariationCount: UnsafeMutablePointer<UInt>?) -> Int32 {
    withTable(iFontID, "fvar", FontVariations.init(table:)) { oVariationCount?.pointee = UInt($0.axes.count) }
}

@c @implementation
public func ATSUGetIndFontVariation(_ iFontID: UInt32, _ iVariationIndex: UInt, _ oATSUFontVariationAxis: UnsafeMutablePointer<UInt32>?,
                                    _ oMinimumValue: UnsafeMutablePointer<Int32>?, _ oMaximumValue: UnsafeMutablePointer<Int32>?,
                                    _ oDefaultValue: UnsafeMutablePointer<Int32>?) -> Int32 {
    withTable(iFontID, "fvar", FontVariations.init(table:)) { variations throws(ATSUError) in
        guard iVariationIndex < UInt(variations.axes.count) else { throw .notSet }
        let axis = variations.axes[Int(iVariationIndex)]
        oATSUFontVariationAxis?.pointee = axis.tag
        oMinimumValue?.pointee = axis.minimum
        oMaximumValue?.pointee = axis.maximum
        oDefaultValue?.pointee = axis.defaultValue
    }
}

@c @implementation
public func ATSUGetFontVariationNameCode(_ iFontID: UInt32, _ iAxis: UInt32, _ oNameCode: UnsafeMutablePointer<UInt32>?) -> Int32 {
    withTable(iFontID, "fvar", FontVariations.init(table:)) { variations throws(ATSUError) in
        guard let axis = variations.axes.first(where: { $0.tag == iAxis }) else { throw .notSet }
        oNameCode?.pointee = UInt32(axis.nameCode)
    }
}

@c @implementation
public func ATSUCountFontInstances(_ iFontID: UInt32, _ oInstances: UnsafeMutablePointer<UInt>?) -> Int32 {
    withTable(iFontID, "fvar", FontVariations.init(table:)) { oInstances?.pointee = UInt($0.instances.count) }
}

@c @implementation
public func ATSUGetFontInstance(_ iFontID: UInt32, _ iFontInstanceIndex: UInt, _ iMaximumVariations: UInt, _ oAxes: UnsafeMutablePointer<UInt32>?,
                                _ oValues: UnsafeMutablePointer<Int32>?, _ oActualVariationCount: UnsafeMutablePointer<UInt>?) -> Int32 {
    withTable(iFontID, "fvar", FontVariations.init(table:)) { variations throws(ATSUError) in
        guard iFontInstanceIndex < UInt(variations.instances.count) else { throw .notSet }
        let values = variations.instances[Int(iFontInstanceIndex)].values
        fill(oAxes, iMaximumVariations, with: variations.axes.prefix(values.count).map(\.tag))
        fill(oValues, iMaximumVariations, with: values)
        oActualVariationCount?.pointee = UInt(values.count)
    }
}

@c @implementation
public func ATSUGetFontInstanceNameCode(_ iFontID: UInt32, _ iInstanceIndex: UInt, _ oNameCode: UnsafeMutablePointer<UInt32>?) -> Int32 {
    withTable(iFontID, "fvar", FontVariations.init(table:)) { variations throws(ATSUError) in
        guard iInstanceIndex < UInt(variations.instances.count) else { throw .notSet }
        oNameCode?.pointee = UInt32(variations.instances[Int(iInstanceIndex)].nameCode)
    }
}
