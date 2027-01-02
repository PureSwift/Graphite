// The Fonts panel's font collections (FontPanel.h, Mac OS X 10.3): lists of
// font descriptions that the user names, such as the fonts of one project.
// A program lists the collections, makes and removes them, and adds and
// removes descriptions.
//
// FontPanel.h says only that a call that fails answers an error code. The
// codes here are Graphite's choice among the File Manager's, a collection
// being a file on a Mac: dupFNErr for a name that is taken, fnfErr for a
// collection or a description that isn't there, paramErr for no name.

import GraphiteCore

/// What a font descriptor of the Fonts panel tells about a font. Any part
/// may be missing: a descriptor made from a name and a size has only those.
public struct FontDescription: Hashable, Sendable {

    /// The font's own name, such as its PostScript name.
    public var name: String?

    public var family: String?

    /// The face within the family, such as "Bold".
    public var face: String?

    /// The name shown to the user.
    public var visibleName: String?

    /// The size in points.
    public var size: Double?

    public init(name: String? = nil, family: String? = nil, face: String? = nil, visibleName: String? = nil, size: Double? = nil) {
        self.name = name
        self.family = family
        self.face = face
        self.visibleName = visibleName
        self.size = size
    }
}

public struct FontCollections: Hashable, Sendable {

    /// The collections' names, in the order they were added.
    public private(set) var names: [String] = []

    private var members: [String: [FontDescription]] = [:]

    /// No collections.
    public init() {}

    /// Whether there is a collection of this name.
    public func contains(_ name: String) -> Bool {
        members[name] != nil
    }

    /// Adds an empty collection. paramErr for an empty name, dupFNErr for
    /// one that is taken.
    public mutating func add(_ name: String) throws(MacError) {
        guard !name.isEmpty else { throw .parameter }
        guard members[name] == nil else { throw .duplicateFileName }
        names.append(name)
        members[name] = []
    }

    /// Removes a collection and what it holds. fnfErr if there is none of
    /// this name.
    public mutating func remove(_ name: String) throws(MacError) {
        guard members.removeValue(forKey: name) != nil else { throw .fileNotFound }
        names.removeAll { $0 == name }
    }

    /// A collection's descriptions, in the order they were added; nil if
    /// there is no collection of this name.
    public func descriptions(in name: String) -> [FontDescription]? {
        members[name]
    }

    /// Adds a description to a collection, which holds each only once:
    /// adding one it has changes nothing. fnfErr if there is no collection
    /// of this name.
    public mutating func add(_ description: FontDescription, to name: String) throws(MacError) {
        guard var held = members[name] else { throw .fileNotFound }
        guard !held.contains(description) else { return }
        held.append(description)
        members[name] = held
    }

    /// Removes a description from a collection. fnfErr if there is no
    /// collection of this name, or it doesn't hold the description.
    public mutating func remove(_ description: FontDescription, from name: String) throws(MacError) {
        guard var held = members[name], let index = held.firstIndex(of: description) else { throw .fileNotFound }
        held.remove(at: index)
        members[name] = held
    }
}
