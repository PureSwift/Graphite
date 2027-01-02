// Where a file name's extension is, as Launch Services' LSGetExtensionInfo
// tells it: after the name's last period. The reference says only that a
// valid extension has no spaces. The rest is what the call answers on macOS
// 27.0.1, which FileNameExtensionTests records: what comes before the period
// is not empty, "." or "..", and what comes after is not empty and has no
// space or slash. ".profile", "Notes.", "..a" and "Version 1.0 final" have
// no extension; ".hidden.txt" and "....a" have one.

public enum FileNameExtension {

    /// The index of the extension's first UTF-16 unit, after the period, or
    /// nil for a name with no extension.
    public static func start(inName name: some BidirectionalCollection<UInt16>) -> Int? {
        let period: UInt16 = 0x2E, space: UInt16 = 0x20, slash: UInt16 = 0x2F
        guard let dot = name.lastIndex(of: period) else { return nil }
        let base = name[..<dot], first = name.index(after: dot)
        guard !base.isEmpty, !(base.count <= 2 && base.allSatisfy { $0 == period }) else { return nil }
        guard first != name.endIndex, !name[first...].contains(where: { $0 == space || $0 == slash }) else { return nil }
        return name.distance(from: name.startIndex, to: first)
    }

    /// The extension of a name, without its period, or nil if it has none.
    public static func of(_ name: String) -> String? {
        let units = Array(name.utf16)
        guard let start = start(inName: units) else { return nil }
        return String(decoding: units[start...], as: UTF16.self)
    }
}
