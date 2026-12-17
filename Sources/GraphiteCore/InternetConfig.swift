// Internet Config: the user's Internet preferences, each some bytes and
// attributes under a name. It follows the notes in InternetConfig.h, and
// what macOS 27 answers for a preference that isn't there
// (ReferenceTests/Carbon/InternetConfigCapture.c). Keeping the preferences
// from one launch to the next is the host's.

/// The preferences, which every instance a program starts shares.
public struct InternetConfig: Sendable {

    /// ICAttr, without kICAttrNoChange, which is nil here.
    public struct Attributes: OptionSet, Hashable, Sendable {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }

        /// kICAttrLockedMask: the value can't be set while this is kept.
        public static var locked: Attributes { Attributes(rawValue: 1) }
        /// kICAttrVolatileMask: changing the preference leaves the seed alone.
        public static var volatile: Attributes { Attributes(rawValue: 2) }
    }

    /// ICPerm: what a session, from ICBegin to ICEnd, is for.
    public enum Permission: UInt8, Sendable {
        case none = 0, readOnly = 1, readWrite = 2
    }

    /// One instance's session.
    public struct Session: Sendable {

        /// nil between sessions.
        public private(set) var permission: Permission?

        public init() {}

        /// ICBegin: paramErr for a permission that isn't one. As on macOS 27,
        /// beginning again isn't an error.
        public mutating func begin(_ permission: UInt8) throws(MacError) {
            guard let permission = Permission(rawValue: permission) else { throw .parameter }
            self.permission = permission
        }

        /// ICEnd: paramErr if there is no session.
        public mutating func end() throws(MacError) {
            guard permission != nil else { throw .parameter }
            permission = nil
        }
    }

    public struct Preference: Hashable, Sendable {
        public var bytes: [UInt8]
        public var attributes: Attributes

        public init(bytes: [UInt8], attributes: Attributes = []) {
            self.bytes = bytes
            self.attributes = attributes
        }
    }

    /// The preferences' names, in the order they were first set.
    public private(set) var keys: [PascalString] = []

    private var preferences: [PascalString: Preference] = [:]

    /// ICGetSeed: another number each time a preference that isn't volatile
    /// changes.
    public private(set) var seed: UInt32 = 0

    public init() {}

    /// ICCountPref.
    public var count: Int { keys.count }

    /// ICGetIndPref: the name of a preference, the first at 1. paramErr for
    /// an index that isn't positive, icPrefNotFoundErr past the last.
    public func key(at index: Int) throws(MacError) -> PascalString {
        guard index > 0 else { throw .parameter }
        guard index <= keys.count else { throw .preferenceNotFound }
        return keys[index - 1]
    }

    /// ICGetPref and ICFindPrefHandle: paramErr for an empty name,
    /// icPrefNotFoundErr if there is no such preference.
    public func preference(_ key: PascalString) throws(MacError) -> Preference {
        guard !key.isEmpty else { throw .parameter }
        guard let preference = preferences[key] else { throw .preferenceNotFound }
        return preference
    }

    /// ICSetPref: nil bytes leave the value, nil attributes (kICAttrNoChange)
    /// the attributes. icPermErr in a session that only reads, or for the
    /// value of a preference that is locked and stays so; paramErr for an
    /// empty name, or no bytes for a preference that isn't there.
    public mutating func set(_ key: PascalString, bytes: [UInt8]?, attributes: Attributes? = nil,
                             session: Session = Session()) throws(MacError) {
        guard !key.isEmpty else { throw .parameter }
        guard session.permission != .readOnly else { throw .preferencePermission }
        let old = preferences[key]
        let kept = attributes ?? old?.attributes ?? []
        if let old, bytes != nil, old.attributes.contains(.locked), kept.contains(.locked) { throw .preferencePermission }
        guard let value = bytes ?? old?.bytes else { throw .parameter }
        let new = Preference(bytes: value, attributes: kept)
        guard new != old else { return }
        if old == nil { keys.append(key) }
        preferences[key] = new
        if !kept.contains(.volatile) { seed &+= 1 }
    }

    /// ICDeletePref: icPrefNotFoundErr if there is no such preference, and
    /// icPermErr in a session that only reads.
    public mutating func remove(_ key: PascalString, session: Session = Session()) throws(MacError) {
        guard session.permission != .readOnly else { throw .preferencePermission }
        let old = try preference(key)
        preferences[key] = nil
        keys.removeAll { $0 == key }
        if !old.attributes.contains(.volatile) { seed &+= 1 }
    }
}
