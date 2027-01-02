// The declared uniform types, and how tags and identifiers lead to them.
// The system's types, and every rule here that documentation doesn't give,
// were read through UTType's public interface on macOS 27;
// UniformTypeDatabaseTests records them.

public struct UniformTypeDatabase: Sendable {
    /// In declaration order: the first of the types with a tag is the preferred one.
    private var records: [UniformType] = []
    private var indexes: [String: Int] = [:]

    private mutating func add(_ record: UniformType) {
        guard indexes[record.identifier.lowercased()] == nil else { return }
        indexes[record.identifier.lowercased()] = records.count
        records.append(record)
    }

    private func declared(_ identifier: String) -> UniformType? { indexes[identifier.lowercased()].map { records[$0] } }

    /// A database of the system's types.
    public init() {
        uniformSystemTypes.forEach { add($0) }
    }

    /// Adds a program's own types. One that is already declared stays as it is.
    public mutating func declare(_ records: [UniformType]) {
        records.forEach { add($0) }
    }

    // MARK: Identifiers

    /// The declared or dynamic type with an identifier, in any case.
    public func type(_ identifier: String, allowUndeclared: Bool = false) -> UniformType? {
        guard Self.isValid(identifier) else { return nil }
        if let record = declared(identifier) { return record }
        if let record = UniformTypeDynamicIdentifier.record(identifier) { return record }
        return allowUndeclared && identifier.contains(".") ? UniformType(identifier: identifier, isDeclared: false) : nil
    }

    /// The type a program says it declares.
    ///
    /// QUIRK: when nothing declares it, the type says it is declared but conforms to nothing, not even to the
    /// type the program names (macOS 27). `undeclaredConstantTypesConformToNothing` pins it.
    public func constantType(_ identifier: String) -> UniformType { type(identifier) ?? UniformType(identifier: identifier) }

    /// Letters, digits, dots and hyphens, not starting with a hyphen.
    static func isValid(_ identifier: String) -> Bool {
        guard let first = identifier.utf8.first, first != UInt8(ascii: "-") else { return false }
        return identifier.utf8.allSatisfy { byte in
            switch byte {
            case UInt8(ascii: "a")...UInt8(ascii: "z"), UInt8(ascii: "A")...UInt8(ascii: "Z"), UInt8(ascii: "0")...UInt8(ascii: "9"),
                 UInt8(ascii: "."), UInt8(ascii: "-"): return true
            default: return false
            }
        }
    }

    // MARK: Conformance

    /// Every type a type conforms to, directly or not, without itself.
    public func supertypes(of record: UniformType) -> [UniformType] {
        var seen: Set = [record.identifier.lowercased()], found: [UniformType] = [], pending = record.conformsTo
        while let next = pending.popLast() {
            guard seen.insert(next.lowercased()).inserted, let parent = declared(next) else { continue }
            found.append(parent)
            pending += parent.conformsTo
        }
        return found
    }

    /// Whether a type is another one, or conforms to it.
    public func conforms(_ record: UniformType, to identifier: String) -> Bool {
        let wanted = identifier.lowercased()
        return record.identifier.lowercased() == wanted || supertypes(of: record).contains { $0.identifier.lowercased() == wanted }
    }

    /// Whether a type conforms to another one and is not that type.
    public func isSubtype(_ record: UniformType, of identifier: String) -> Bool {
        record.identifier.lowercased() != identifier.lowercased() && conforms(record, to: identifier)
    }

    // MARK: Tags

    /// The types with a tag that conform to a type, the preferred one first. When none is declared, one is made up.
    public func types(tag: String, tagClass: String, conformingTo supertype: String?) -> [UniformType] {
        guard let tag = UniformTypeTagClass.normalized(tag, in: tagClass) else { return [] }
        let ignoresCase = tagClass == UniformTypeTagClass.filenameExtension || tagClass == UniformTypeTagClass.mimeType
        let tagged = records.filter { record in
            record.tags[tagClass]?.contains { ignoresCase ? $0.lowercased() == tag : $0 == tag } ?? false
        }
        let matches = supertype.map { supertype in tagged.filter { conforms($0, to: supertype) } } ?? tagged
        guard matches.isEmpty else { return matches }
        return [UniformType(identifier: UniformTypeDynamicIdentifier.identifier(tag: tag, tagClass: tagClass, conformingTo: supertype),
                           conformsTo: supertype.map { [$0] } ?? [], tags: [tagClass: [tag]], isDynamic: true, isDeclared: false)]
    }

    /// The preferred type for a tag.
    public func type(tag: String, tagClass: String, conformingTo supertype: String?) -> UniformType? {
        types(tag: tag, tagClass: tagClass, conformingTo: supertype).first
    }

    // MARK: Identifiers as text

    /// Whether two identifiers name the same type: the same text, in any
    /// case, whether or not anything declares it.
    public func areEqual(_ identifier: String, _ other: String) -> Bool {
        identifier.lowercased() == other.lowercased()
    }

    /// Whether the type of an identifier is, or conforms to, the type of
    /// another. An identifier nothing declares conforms to itself alone.
    public func conforms(identifier: String, to other: String) -> Bool {
        if areEqual(identifier, other) { return true }
        guard let record = type(identifier) else { return false }
        if conforms(record, to: other) { return true }
        // A dynamic type names what it conforms to, which may itself conform to the other.
        return record.isDynamic && record.conformsTo.contains { conforms(identifier: $0, to: other) }
    }

    /// The first tag of a class that the type of an identifier has.
    public func preferredTag(of identifier: String, tagClass: String) -> String? {
        type(identifier)?.tags[tagClass]?.first
    }

    /// The extension to add to a file's name so that it says the file has a type: nil when the type has no
    /// extension, or when the name's extension already is one of the type or of a type that conforms to it.
    public func extensionToAppend(to name: String, for record: UniformType) -> String? {
        guard let wanted = record.preferredFilenameExtension else { return nil }
        let last = name.split(separator: "/", omittingEmptySubsequences: true).last ?? ""
        if let dot = last.lastIndex(of: "."), dot != last.startIndex, last.index(after: dot) != last.endIndex {
            let current = last[last.index(after: dot)...].lowercased()
            if record.tags[UniformTypeTagClass.filenameExtension]?.contains(where: { $0.lowercased() == current }) == true { return nil }
            if types(tag: current, tagClass: UniformTypeTagClass.filenameExtension, conformingTo: record.identifier).contains(where: \.isDeclared) {
                return nil
            }
        }
        return wanted
    }
}
