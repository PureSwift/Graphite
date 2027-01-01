// FontSync (FontSync.h): a reference or a profile is a block whose address
// stands for GraphiteText's value.

import CQuickDraw
import GraphiteCore
import GraphiteText

private enum FontSync {

    nonisolated(unsafe) static var references: [UInt: FontSyncReference] = [:]
    nonisolated(unsafe) static var profiles: [UInt: Profile] = [:]

    struct Profile {
        var profile: FontSyncProfile
        var write: GraphiteFNSWriteProc?
        var close: GraphiteFNSCloseProc?
        var refCon: UnsafeMutableRawPointer?
    }

    static func status(_ body: () throws(FontSyncError) -> Void) -> Int32 {
        do throws(FontSyncError) { try body() } catch { return error.status }
        return 0
    }

    static func reference(_ object: OpaquePointer?) throws(FontSyncError) -> FontSyncReference {
        guard let found = references[ATSUI.key(object)] else { throw .invalidReference }
        return found
    }

    static func profile(_ object: OpaquePointer?) throws(FontSyncError) -> Profile {
        guard let found = profiles[ATSUI.key(object)] else { throw .invalidProfile }
        return found
    }

    static func give(_ reference: FontSyncReference, _ object: UnsafeMutablePointer<OpaquePointer?>?) {
        guard let object else { return }
        let made = ATSUI.make()
        references[ATSUI.key(made)] = reference
        object.pointee = made
    }

    /// Changes a profile and writes it; an error leaves it as it was.
    static func change(_ object: OpaquePointer?, _ body: (inout FontSyncProfile) throws(FontSyncError) -> Void) -> Int32 {
        status { () throws(FontSyncError) in
            var found = try profile(object)
            guard let write = found.write else { throw .permission }
            try body(&found.profile)
            let bytes = found.profile.flattened
            let written = bytes.withUnsafeBytes { write(found.refCon, $0.baseAddress, UInt($0.count)) }
            guard written == 0 else { throw FontSyncError(status: written) }
            profiles[ATSUI.key(object)] = found
        }
    }

    /// The reference of an installed font, with the family it is in.
    static func make(_ font: UInt32) -> FontSyncReference? {
        let installed = FontCalls.installed
        guard installed.entry(font) != nil, let names = installed.names(font) else { return nil }
        var number: Int16 = 0, style: Int16 = 0, family: FontSyncReference.Family?
        if FMGetFontFamilyInstanceFromFont(font, &number, &style) == 0 {
            var name = [UInt8](repeating: 0, count: 256)
            if FMGetFontFamilyName(number, &name) == 0 { family = .init(name: Array(name[1 ..< 1 + Int(name[0])]), script: 0, style: style) }
        }
        return FontSyncReference(family: family, names: names, tableDirectory: installed.tableDirectory(font))
    }

    /// The installed fonts that match a reference: none is an error.
    static func matches(_ object: OpaquePointer?, _ options: UInt32) throws(FontSyncError) -> [UInt32] {
        let reference = try reference(object), installed = FontCalls.installed
        let found = installed.catalog.members.map { installed.reference($0.font) }
            .filter { make($0)?.match(reference, options: FontSyncOptions(rawValue: options)).error == nil }
        guard !found.isEmpty else { throw .mismatch }
        return found
    }
}

private func checkVersion(_ version: UInt32, or error: FontSyncError) throws(FontSyncError) {
    guard version == UInt32(kFNSVersionDontCare) || version == FontSyncReference.version else { throw error }
}

// MARK: - The library

@c @implementation
public func FNSEnabled() -> QDBoolean { boolean(true) }

/// What a user who has chosen nothing has.
@c @implementation
public func FNSMatchDefaultsGet() -> UInt32 { FontSyncOptions.all.rawValue }

/// FontSync 1.0, which has one version of references and profiles.
@c @implementation
public func FNSSysInfoGet(_ ioInfo: UnsafeMutablePointer<FNSSysInfo>?) {
    guard let ioInfo else { return }
    ioInfo.pointee.oFeatures = 0
    ioInfo.pointee.oCurRefVersion = FontSyncReference.version
    ioInfo.pointee.oMinRefVersion = FontSyncReference.version
    ioInfo.pointee.oCurProfileVersion = FontSyncReference.version
    ioInfo.pointee.oMinProfileVersion = FontSyncReference.version
    ioInfo.pointee.oFontSyncVersion = 0x0100
}

// MARK: - References

@c @implementation
public func FNSReferenceCreate(_ iFont: UInt32, _ iDesiredVersion: UInt32, _ oReference: UnsafeMutablePointer<OpaquePointer?>?) -> Int32 {
    FontSync.status { () throws(FontSyncError) in
        try checkVersion(iDesiredVersion, or: .referenceVersion)
        guard let reference = FontSync.make(iFont) else { throw FontSyncError(status: FontManager.invalidFont) }
        FontSync.give(reference, oReference)
    }
}

/// The actual style is the font's own, without the styles QuickDraw adds.
@c @implementation
public func FNSReferenceCreateFromFamily(_ iFamily: Int16, _ iStyle: Int16, _ iDesiredVersion: UInt32,
                                         _ oReference: UnsafeMutablePointer<OpaquePointer?>?, _ oActualStyle: UnsafeMutablePointer<Int16>?) -> Int32 {
    FontSync.status { () throws(FontSyncError) in
        try checkVersion(iDesiredVersion, or: .referenceVersion)
        var font: UInt32 = 0, style: Int16 = 0
        guard FMGetFontFromFontFamilyInstance(iFamily, iStyle, &font, &style) == 0, let reference = FontSync.make(font) else {
            throw FontSyncError(status: FontManager.invalidFontFamily)
        }
        FontSync.give(reference, oReference)
        oActualStyle?.pointee = style
    }
}

@c @implementation
public func FNSReferenceDispose(_ iReference: OpaquePointer?) -> Int32 {
    guard let iReference, FontSync.references.removeValue(forKey: ATSUI.key(iReference)) != nil else { return FontSyncError.invalidReference.status }
    ATSUI.dispose(iReference)
    return 0
}

@c @implementation
public func FNSReferenceGetVersion(_ iReference: OpaquePointer?, _ oVersion: UnsafeMutablePointer<UInt32>?) -> Int32 {
    FontSync.status { () throws(FontSyncError) in
        _ = try FontSync.reference(iReference)
        oVersion?.pointee = FontSyncReference.version
    }
}

@c @implementation
public func FNSReferenceMatch(_ iReference1: OpaquePointer?, _ iReference2: OpaquePointer?, _ iOptions: UInt32,
                              _ oFailedMatchOptions: UnsafeMutablePointer<UInt32>?) -> Int32 {
    FontSync.status { () throws(FontSyncError) in
        let found = try FontSync.reference(iReference1).match(FontSync.reference(iReference2), options: FontSyncOptions(rawValue: iOptions))
        oFailedMatchOptions?.pointee = found.failed.rawValue
        if let error = found.error { throw error }
    }
}

@c @implementation
public func FNSReferenceMatchFonts(_ iReference: OpaquePointer?, _ iMatchOptions: UInt32, _ iOutputSize: UInt, _ oFonts: UnsafeMutablePointer<UInt32>?,
                                   _ oNumMatches: UnsafeMutablePointer<UInt>?) -> Int32 {
    oNumMatches?.pointee = 0
    return FontSync.status { () throws(FontSyncError) in
        let fonts = try FontSync.matches(iReference, iMatchOptions)
        fill(oFonts, iOutputSize, with: fonts)
        oNumMatches?.pointee = UInt(fonts.count)
    }
}

@c @implementation
public func FNSReferenceMatchFamilies(_ iReference: OpaquePointer?, _ iMatchOptions: UInt32, _ iOutputSize: UInt,
                                      _ oFonts: UnsafeMutablePointer<FMFontFamilyInstance>?, _ oNumMatches: UnsafeMutablePointer<UInt>?) -> Int32 {
    oNumMatches?.pointee = 0
    return FontSync.status { () throws(FontSyncError) in
        let instances = try FontSync.matches(iReference, iMatchOptions).compactMap { font in
            var instance = FMFontFamilyInstance()
            return FMGetFontFamilyInstanceFromFont(font, &instance.fontFamily, &instance.fontStyle) == 0 ? instance : nil
        }
        guard !instances.isEmpty else { throw .mismatch }
        fill(oFonts, iOutputSize, with: instances)
        oNumMatches?.pointee = UInt(instances.count)
    }
}

@c @implementation
public func FNSReferenceFlattenedSize(_ iReference: OpaquePointer?, _ oFlattenedSize: UnsafeMutablePointer<UInt>?) -> Int32 {
    FNSReferenceFlatten(iReference, nil, oFlattenedSize)
}

/// With nowhere to put it, its size.
@c @implementation
public func FNSReferenceFlatten(_ iReference: OpaquePointer?, _ oFlatReference: UnsafeMutableRawPointer?, _ oFlattenedSize: UnsafeMutablePointer<UInt>?) -> Int32 {
    FontSync.status { () throws(FontSyncError) in
        let bytes = try FontSync.reference(iReference).flattened
        oFlatReference?.copyMemory(from: bytes, byteCount: bytes.count)
        oFlattenedSize?.pointee = UInt(bytes.count)
    }
}

@c @implementation
public func FNSReferenceUnflatten(_ iFlatReference: UnsafeRawPointer?, _ iFlattenedSize: UInt, _ oReference: UnsafeMutablePointer<OpaquePointer?>?) -> Int32 {
    FontSync.status { () throws(FontSyncError) in
        guard let iFlatReference else { throw .parameter }
        FontSync.give(try FontSyncReference(flattened: Array(UnsafeRawBufferPointer(start: iFlatReference, count: Int(clamping: iFlattenedSize)))), oReference)
    }
}

// MARK: Names

@c @implementation
public func FNSReferenceGetFamilyInfo(_ iReference: OpaquePointer?, _ oFamilyName: UnsafeMutablePointer<UInt8>?, _ oFamilyNameScript: UnsafeMutablePointer<Int16>?,
                                      _ oActualStyle: UnsafeMutablePointer<Int16>?) -> Int32 {
    FontSync.status { () throws(FontSyncError) in
        guard let family = try FontSync.reference(iReference).family else { throw .mismatch }
        fill(oFamilyName, 256, with: [UInt8(clamping: family.name.count)] + family.name.prefix(255))
        oFamilyNameScript?.pointee = family.script
        oActualStyle?.pointee = family.style
    }
}

/// None is an error.
@c @implementation
public func FNSReferenceCountNames(_ iReference: OpaquePointer?, _ oNameCount: UnsafeMutablePointer<UInt>?) -> Int32 {
    FontSync.status { () throws(FontSyncError) in
        let count = try FontSync.reference(iReference).names.records.count
        oNameCount?.pointee = UInt(count)
        guard count > 0 else { throw .mismatch }
    }
}

/// As much of a name as there is room for, and how long all of it is.
private func give(_ name: FontNames.Record, _ capacity: UInt, _ buffer: UnsafeMutablePointer<CChar>?, _ length: UnsafeMutablePointer<UInt>?) {
    fill(buffer, capacity, with: name.bytes.map { CChar(truncatingIfNeeded: $0) })
    length?.pointee = UInt(name.bytes.count)
}

@c @implementation
public func FNSReferenceGetIndName(_ iReference: OpaquePointer?, _ iFontNameIndex: UInt, _ iMaximumNameLength: UInt, _ oName: UnsafeMutablePointer<CChar>?,
                                   _ oActualNameLength: UnsafeMutablePointer<UInt>?, _ oFontNameCode: UnsafeMutablePointer<UInt32>?,
                                   _ oFontNamePlatform: UnsafeMutablePointer<UInt32>?, _ oFontNameScript: UnsafeMutablePointer<UInt32>?,
                                   _ oFontNameLanguage: UnsafeMutablePointer<UInt32>?) -> Int32 {
    FontSync.status { () throws(FontSyncError) in
        let names = try FontSync.reference(iReference).names.records
        guard !names.isEmpty else { throw .mismatch }
        guard iFontNameIndex < UInt(names.count) else { throw .index }
        let name = names[Int(iFontNameIndex)]
        give(name, iMaximumNameLength, oName, oActualNameLength)
        oFontNameCode?.pointee = UInt32(name.code)
        oFontNamePlatform?.pointee = UInt32(name.platform)
        oFontNameScript?.pointee = UInt32(name.script)
        oFontNameLanguage?.pointee = UInt32(name.language)
    }
}

@c @implementation
public func FNSReferenceFindName(_ iReference: OpaquePointer?, _ iFontNameCode: UInt32, _ iFontNamePlatform: UInt32, _ iFontNameScript: UInt32,
                                 _ iFontNameLanguage: UInt32, _ iMaximumNameLength: UInt, _ oName: UnsafeMutablePointer<CChar>?,
                                 _ oActualNameLength: UnsafeMutablePointer<UInt>?, _ oFontNameIndex: UnsafeMutablePointer<UInt>?) -> Int32 {
    FontSync.status { () throws(FontSyncError) in
        let names = try FontSync.reference(iReference).names
        guard !names.records.isEmpty else { throw .mismatch }
        guard let found = names.find(code: iFontNameCode, platform: iFontNamePlatform, script: iFontNameScript, language: iFontNameLanguage) else {
            throw .nameNotFound
        }
        give(found.record, iMaximumNameLength, oName, oActualNameLength)
        oFontNameIndex?.pointee = UInt(found.index)
    }
}

// MARK: - Profiles

@c @implementation
public func GraphiteFNSProfileMake(_ bytes: UnsafeRawPointer?, _ size: UInt, _ version: UInt32, _ write: GraphiteFNSWriteProc?,
                                   _ close: GraphiteFNSCloseProc?, _ refCon: UnsafeMutableRawPointer?,
                                   _ profile: UnsafeMutablePointer<OpaquePointer?>?) -> Int32 {
    FontSync.status { () throws(FontSyncError) in
        guard let profile else { throw .parameter }
        try checkVersion(version, or: .profileVersion)
        var contents = FontSyncProfile()
        if let bytes { contents = try FontSyncProfile(flattened: Array(UnsafeRawBufferPointer(start: bytes, count: Int(clamping: size)))) }
        let made = ATSUI.make()
        FontSync.profiles[ATSUI.key(made)] = .init(profile: contents, write: write, close: close, refCon: refCon)
        profile.pointee = made
    }
}

@c @implementation
public func FNSProfileGetVersion(_ iProfile: OpaquePointer?, _ oVersion: UnsafeMutablePointer<UInt32>?) -> Int32 {
    FontSync.status { () throws(FontSyncError) in
        _ = try FontSync.profile(iProfile)
        oVersion?.pointee = FontSyncReference.version
    }
}

/// Writes the profile again: its file has no room to spare as it is.
@c @implementation
public func FNSProfileCompact(_ iProfile: OpaquePointer?) -> Int32 { FontSync.change(iProfile) { _ in } }

@c @implementation
public func FNSProfileClose(_ iProfile: OpaquePointer?) -> Int32 {
    guard let iProfile, let found = FontSync.profiles.removeValue(forKey: ATSUI.key(iProfile)) else { return FontSyncError.invalidProfile.status }
    ATSUI.dispose(iProfile)
    return found.close?(found.refCon) ?? 0
}

@c @implementation
public func FNSProfileAddReference(_ iProfile: OpaquePointer?, _ iReference: OpaquePointer?) -> Int32 {
    FontSync.change(iProfile) { profile throws(FontSyncError) in try profile.add(FontSync.reference(iReference)) }
}

@c @implementation
public func FNSProfileRemoveReference(_ iProfile: OpaquePointer?, _ iReference: OpaquePointer?) -> Int32 {
    FontSync.change(iProfile) { profile throws(FontSyncError) in try profile.remove(FontSync.reference(iReference)) }
}

@c @implementation
public func FNSProfileRemoveIndReference(_ iProfile: OpaquePointer?, _ iIndex: UInt32) -> Int32 {
    FontSync.change(iProfile) { profile throws(FontSyncError) in try profile.remove(at: iIndex) }
}

@c @implementation
public func FNSProfileClear(_ iProfile: OpaquePointer?) -> Int32 {
    FontSync.change(iProfile) { $0.removeAll() }
}

@c @implementation
public func FNSProfileCountReferences(_ iProfile: OpaquePointer?, _ oCount: UnsafeMutablePointer<UInt>?) -> Int32 {
    FontSync.status { () throws(FontSyncError) in oCount?.pointee = UInt(try FontSync.profile(iProfile).profile.references.count) }
}

@c @implementation
public func FNSProfileGetIndReference(_ iProfile: OpaquePointer?, _ iWhichReference: UInt32, _ oReference: UnsafeMutablePointer<OpaquePointer?>?) -> Int32 {
    FontSync.status { () throws(FontSyncError) in
        FontSync.give(try FontSync.profile(iProfile).profile.reference(at: iWhichReference), oReference)
    }
}

/// None is an error.
@c @implementation
public func FNSProfileMatchReference(_ iProfile: OpaquePointer?, _ iReference: OpaquePointer?, _ iMatchOptions: UInt32, _ iOutputSize: UInt,
                                     _ oIndices: UnsafeMutablePointer<UInt32>?, _ oNumMatches: UnsafeMutablePointer<UInt>?) -> Int32 {
    oNumMatches?.pointee = 0
    return FontSync.status { () throws(FontSyncError) in
        let found = try FontSync.profile(iProfile).profile.matches(FontSync.reference(iReference), options: FontSyncOptions(rawValue: iMatchOptions))
        guard !found.isEmpty else { throw .mismatch }
        fill(oIndices, iOutputSize, with: found)
        oNumMatches?.pointee = UInt(found.count)
    }
}
