// The fonts installed, as Mac OS X's Font Manager lists them: families by
// number, each with a font for every style it has, and the iterators that
// go over them. A family is a QuickDraw font number: a classic one (20 is
// Times), drawn in the installed family of its name or the one most like
// it, or the number its host gives a family by name. What a font is, is the
// host's: an FMFont, a file, a face.

import GraphiteCore

public extension TextStyle {

    /// The styles a font's style name says it has: bold for "Bold", "Black"
    /// or "Heavy", italic for "Italic" or "Oblique".
    init(styleName: String) {
        let words = styleName.lowercased()
        self = []
        if words.contains("bold") || words.contains("black") || words.contains("heavy") { insert(.bold) }
        if words.contains("italic") || words.contains("oblique") { insert(.italic) }
    }
}

public struct FontCatalog<Font: Hashable & Sendable>: Sendable {

    /// An installed font: the family it says it is of, and its style.
    public struct Member: Hashable, Sendable {
        public var font: Font
        public var family: String
        public var style: TextStyle

        public init(font: Font, family: String, style: TextStyle) {
            self.font = font
            self.family = family
            self.style = style
        }
    }

    /// A font of a family, and the style it has in it.
    public typealias Instance = (font: Font, style: TextStyle)

    /// The installed fonts, in the host's order: the first of a family's
    /// style is the one the family has for it.
    public let members: [Member]

    public let registry: FontRegistry

    /// The number the host gives a family the registry has none for; nil for
    /// a name with no font.
    private let hostNumber: @Sendable (String) -> Int16?

    /// The family name of a number the host gave; nil for another's.
    private let hostName: @Sendable (Int16) -> String?

    public init(members: [Member], registry: FontRegistry,
                number: @escaping @Sendable (String) -> Int16? = { _ in nil },
                name: @escaping @Sendable (Int16) -> String? = { _ in nil }) {
        self.members = members
        self.registry = registry
        hostNumber = number
        hostName = name
    }

    // MARK: Families

    /// The name of the installed family a number is drawn in: the host's
    /// for its own numbers, else that of the registry's face for it. Nil
    /// for a number no family has.
    public func installedFamily(_ family: Int16) -> String? {
        if let name = hostName(family) { return name }
        guard registry.name(of: family) != nil else { return nil }
        return registry.face(family: family).familyName
    }

    /// Whether a number is a family's.
    public func isFamily(_ family: Int16) -> Bool {
        hostName(family) != nil || registry.name(of: family) != nil
    }

    /// FMGetFontFamilyFromName and GetFNum: a family's number by its name,
    /// the registry's before the host's; nil for a name with no font.
    public func number(ofFamilyNamed name: String) -> Int16? {
        registry.number(of: name) ?? hostNumber(name)
    }

    /// The classic families, by number.
    private var classicFamilies: [Int16] {
        FontRegistry.classicFamilies.keys.sorted().filter { installedFamily($0) != nil }
    }

    /// Every family's number: the classic ones, then each installed
    /// family's in the order of their names.
    public var families: [Int16] {
        var numbers = classicFamilies
        var listed = Set(numbers), seen = Set<String>()
        for member in members.sorted(by: { $0.family.lowercased() < $1.family.lowercased() }) {
            guard seen.insert(member.family.lowercased()).inserted else { continue }
            if let number = number(ofFamilyNamed: member.family), listed.insert(number).inserted { numbers.append(number) }
        }
        return numbers
    }

    // MARK: Fonts

    /// Every installed font.
    public var fonts: [Font] { members.map(\.font) }

    /// A family's fonts, one a style, plain first.
    public func instances(of family: Int16) -> [Instance] {
        guard let name = installedFamily(family)?.lowercased() else { return [] }
        var found: [Instance] = []
        for member in members where member.family.lowercased() == name {
            guard !found.contains(where: { $0.style == member.style }) else { continue }
            found.append((member.font, member.style))
        }
        return found.sorted { $0.style.rawValue < $1.style.rawValue }
    }

    /// FMGetFontFromFontFamilyInstance: the font of a family nearest a
    /// style: the one with its bold and italic, else the plain one, else
    /// any; with the style it has, which is its intrinsic one.
    public func instance(of family: Int16, style: TextStyle) -> Instance? {
        let all = instances(of: family)
        let wanted = style.intersection([.bold, .italic])
        return all.first { $0.style == wanted } ?? all.first { $0.style.isEmpty } ?? all.first
    }

    /// FMGetFontFamilyInstanceFromFont: the family a font is of, and the
    /// style it has in it. The family is the classic one of its name, or
    /// one drawn in it (Times before New York, where both are), before the
    /// host's own number for it.
    public func instance(of font: Font) -> (family: Int16, style: TextStyle)? {
        guard let member = members.first(where: { $0.font == font }) else { return nil }
        let name = member.family.lowercased()
        guard let family = registry.number(of: member.family)
                ?? classicFamilies.last(where: { installedFamily($0)?.lowercased() == name })
                ?? hostNumber(member.family) else { return nil }
        return (family, member.style)
    }
}

/// An FMFontFamilyIterator, FMFontIterator or FMFontFamilyInstanceIterator:
/// what it goes over, and how far it has gone. After the last, `next` goes
/// on answering nil, which is kFMIterationCompleted.
public struct FontIterator<Element: Sendable>: Sendable {

    public private(set) var elements: [Element]
    private var position = 0

    public init(_ elements: [Element]) {
        self.elements = elements
    }

    public mutating func next() -> Element? {
        guard position < elements.count else { return nil }
        defer { position += 1 }
        return elements[position]
    }

    /// FMReset…Iterator: starts again, over these.
    public mutating func reset(to elements: [Element]) {
        self.elements = elements
        position = 0
    }
}
