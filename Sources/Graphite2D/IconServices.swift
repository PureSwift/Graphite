// Icon Services' IconRefs as Mac OS X 10.5.8 keeps them: registered by
// creator and type, counted by their owners, overridden, composited, and
// varied, with the result codes it gives.

import GraphiteCore

public extension MacError {
    /// invalidIconRefErr: an IconRef that was released or unregistered.
    static var invalidIconRef: MacError { MacError(-2580) }
    /// noSuchIconErr.
    static var noSuchIcon: MacError { MacError(-2581) }
    /// noIconDataAvailableErr.
    static var noIconDataAvailable: MacError { MacError(-2582) }
}

/// An IconRef: an icon's data and the count of those who hold it.
public final class IconReference {

    /// GetIconRefOwners.
    public fileprivate(set) var owners: UInt16 = 1

    /// The icon's own data.
    public fileprivate(set) var family: IconFamily

    /// OverrideIconRef's data, drawn in place of the icon's own.
    public fileprivate(set) var override: IconFamily?

    /// CompositeIconRef's parts, drawn one over the other.
    public let composite: (background: IconReference, foreground: IconReference)?

    /// False once released by its last owner or unregistered.
    public fileprivate(set) var isValid = true

    /// The creator and type it is registered under.
    public fileprivate(set) var registration: (creator: FourCharCode, type: FourCharCode)?

    init(family: IconFamily, composite: (IconReference, IconReference)? = nil) {
        self.family = family
        self.composite = composite
    }

    /// The data it draws with.
    public var data: IconFamily { override ?? family }

    /// GetIconSizesFromIconRef: the selector's bits the data has members of.
    public func sizes(_ selector: IconSelector) -> IconSelector {
        var sizes = IconSelector()
        for (type, bit) in IconKind.suiteTypes where selector.contains(bit) && data.members[type] != nil {
            sizes.insert(bit)
        }
        return sizes
    }

    /// IsDataAvailableInIconRef.
    public func hasData(_ type: FourCharCode) -> Bool {
        data.members[type] != nil
    }

    /// IsIconRefMaskEmpty: whether its data has no mask of any size.
    public var isMaskEmpty: Bool {
        !IconKind.sizes.contains { data.members[$0.bitmap] != nil || data.members[$0.mask8] != nil }
    }

    /// A member of its data, as plotting asks for them.
    public func member(_ type: FourCharCode) -> [UInt8]? {
        data.members[type]
    }
}

/// The IconRefs a process has: those registered, and the generic icon
/// given for types nobody registered.
public final class IconRegistry {

    /// Each creator and type's registrations, the latest last: releasing the
    /// latest for good brings back the one it replaced.
    private var registered: [UInt64: [IconReference]] = [:]
    private var files: [String: IconReference] = [:]
    private var customIcons: [Int16: Bool] = [:]

    public init() {}

    private static func key(_ creator: FourCharCode, _ type: FourCharCode) -> UInt64 {
        UInt64(creator.rawValue) << 32 | UInt64(type.rawValue)
    }

    /// RegisterIconRefFromIconFamily and its kin: a new IconRef with one
    /// owner, in place of any registered under the creator and type before,
    /// which loses the owner the registration was.
    public func register(_ family: IconFamily, creator: FourCharCode, type: FourCharCode) -> IconReference {
        let reference = IconReference(family: family)
        reference.registration = (creator, type)
        let key = Self.key(creator, type)
        if let previous = registered[key]?.last, previous.owners > 1 { previous.owners -= 1 }
        registered[key, default: []].append(reference)
        return reference
    }

    /// The IconRef registered under a creator and type now.
    private func current(_ creator: FourCharCode, _ type: FourCharCode) -> IconReference? {
        registered[Self.key(creator, type)]?.last
    }

    /// Takes a reference out of the registrations.
    private func forget(_ reference: IconReference) {
        guard let registration = reference.registration else { return }
        let key = Self.key(registration.creator, registration.type)
        registered[key]?.removeAll { $0 === reference }
        if registered[key]?.isEmpty == true { registered[key] = nil }
        files = files.filter { $0.value !== reference }
    }

    /// RegisterIconRefFromFSRef and RegisterIconRefFromIconFile: a file
    /// registered again, under any type, gives the IconRef it gave before.
    public func register(file path: String, family: IconFamily, creator: FourCharCode, type: FourCharCode) -> IconReference {
        if let reference = files[path], reference.isValid {
            reference.owners &+= 1
            return reference
        }
        let reference = register(family, creator: creator, type: type)
        files[path] = reference
        return reference
    }

    /// GetIconRef: the IconRef registered under a creator and type, or a
    /// generic one; either gains an owner.
    public func reference(creator: FourCharCode, type: FourCharCode) -> IconReference {
        if let reference = current(creator, type) {
            reference.owners &+= 1
            return reference
        }
        return IconReference(family: IconFamily())
    }

    /// Whether anything is registered under a creator and type.
    public func isRegistered(creator: FourCharCode, type: FourCharCode) -> Bool {
        current(creator, type) != nil
    }

    /// A new IconRef of a family nobody registered, as
    /// GetIconRefFromIconFamilyPtr makes.
    public func reference(family: IconFamily) -> IconReference {
        IconReference(family: family)
    }

    /// UnregisterIconRef: the IconRef is invalid from then on, whoever holds
    /// it.
    public func unregister(creator: FourCharCode, type: FourCharCode) throws(MacError) {
        guard let reference = current(creator, type) else { throw .noSuchIcon }
        forget(reference)
        reference.isValid = false
    }

    /// GetIconRefOwners.
    public func owners(_ reference: IconReference) throws(MacError) -> UInt16 {
        guard reference.isValid else { throw .invalidIconRef }
        return reference.owners
    }

    /// AcquireIconRef.
    public func acquire(_ reference: IconReference) throws(MacError) {
        guard reference.isValid else { throw .invalidIconRef }
        reference.owners &+= 1
    }

    /// ReleaseIconRef: the last owner's release invalidates it.
    public func release(_ reference: IconReference) throws(MacError) {
        guard reference.isValid else { throw .invalidIconRef }
        reference.owners &-= 1
        if reference.owners == 0 {
            reference.isValid = false
            forget(reference)
        }
    }

    /// CompositeIconRef: a new IconRef drawing the foreground over the
    /// background, each of which gains an owner.
    public func composite(background: IconReference, foreground: IconReference) throws(MacError) -> IconReference {
        guard background.isValid, foreground.isValid else { throw .invalidIconRef }
        background.owners &+= 1
        foreground.owners &+= 1
        return IconReference(family: background.data, composite: (background, foreground))
    }

    /// OverrideIconRef and OverrideIconRefFromResource.
    public func override(_ reference: IconReference, with family: IconFamily) throws(MacError) {
        guard reference.isValid else { throw .invalidIconRef }
        reference.override = family
    }

    /// RemoveIconRefOverride: noErr whether or not one was there.
    public func removeOverride(_ reference: IconReference) throws(MacError) {
        guard reference.isValid else { throw .invalidIconRef }
        reference.override = nil
    }

    /// UpdateIconRef: a registered icon has nothing to reread, noSuchIconErr.
    public func update(_ reference: IconReference) throws(MacError) {
        guard reference.isValid else { throw .invalidIconRef }
        if reference.registration != nil { throw .noSuchIcon }
    }

    /// GetIconRefVariant: the IconRef to draw a variant with, gaining an
    /// owner, and the transform to draw it with. The tile is an icon of its
    /// own; open and drop are the same icon, open and selected.
    public func variant(of reference: IconReference, kind: FourCharCode) throws(MacError) -> (IconReference, IconTransform) {
        guard reference.isValid else { throw .invalidIconRef }
        switch kind {
        case "tile":
            return (IconReference(family: IconFamily()), .none)
        case "open":
            reference.owners &+= 1
            return (reference, .open)
        case "drop":
            reference.owners &+= 1
            return (reference, .selected)
        case "odrp":
            reference.owners &+= 1
            return (reference, IconTransform(rawValue: IconTransform.open.rawValue | IconTransform.selected.rawValue))
        default:
            reference.owners &+= 1
            return (reference, .none)
        }
    }

    /// GetCustomIconsEnabled: on until a volume is turned off.
    public func customIconsEnabled(volume: Int16) -> Bool {
        customIcons[volume] ?? true
    }

    /// SetCustomIconsEnabled.
    public func setCustomIconsEnabled(_ enabled: Bool, volume: Int16) {
        customIcons[volume] = enabled
    }
}
