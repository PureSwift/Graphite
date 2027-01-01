// The Pasteboard Manager's pasteboards: contents that every reference of a
// name shares, made of items that each have flavors, a type with flags and
// bytes. A reference sees that the contents changed when it synchronizes,
// and only the one that cleared them last may add to them. A flavor can be
// promised, with no bytes yet; the owner's promise keeper is asked for
// them when they are first wanted. Pasteboards here live in this process;
// nothing is shared with other programs.

/// A Pasteboard Manager result code.
public enum PasteboardError: Int32, Error, Hashable, Sendable {

    /// badPasteboardSyncErr: the contents changed since the reference last
    /// synchronized.
    case notSynchronized = -25130

    /// badPasteboardIndexErr: no item at the index.
    case badIndex = -25131

    /// badPasteboardItemErr: no such item.
    case badItem = -25132

    /// badPasteboardFlavorErr: the item has no such flavor.
    case badFlavor = -25133

    /// duplicatePasteboardFlavorErr: the item has the flavor already.
    case duplicateFlavor = -25134

    /// notPasteboardOwnerErr: the reference didn't clear the pasteboard
    /// last.
    case notOwner = -25135

    /// noPasteboardPromiseKeeperErr: a flavor is promised and nothing keeps
    /// it.
    case noPromiseKeeper = -25136
}

/// What every reference to a pasteboard of one name shares.
final class PasteboardContents {

    struct Flavor {
        var type: String
        /// nil while promised.
        var bytes: [UInt8]?
        var flags: UInt32
    }

    struct Item {
        var identifier: UInt
        var flavors: [Flavor]
    }

    var items: [Item] = []
    var changeCount = 0
    /// The reference that cleared the contents last.
    weak var owner: Pasteboard?
    /// The owner's promise keeper, as it was when it cleared them or set
    /// one since.
    var keeper: Pasteboard.PromiseKeeper?
    var pasteLocation: String?

    /// What a clipboard link is told of: the contents were cleared (nil),
    /// or a flavor of an item was put, new or as the bytes of a promise.
    var changed: ((_ put: (item: UInt, flavor: Flavor)?, _ keptPromise: Bool) -> Void)?

    /// A flavor of an item.
    struct Place: Hashable {
        var item: UInt
        var flavor: String
    }

    /// The promised flavors that what the contents are linked to keeps (a
    /// scrap's keeper, a drag's sender), and what asks it to.
    var lent: Set<Place> = []
    var askLender: ((Place) -> Void)?

    func index(of item: UInt) -> Int? { items.firstIndex { $0.identifier == item } }

    /// The text flavors an item doesn't have but can be given in: those
    /// in another encoding than a text flavor it has.
    func translations(ofItemAt index: Int) -> [TextFlavor] {
        let own = items[index].flavors.map(\.type)
        guard TextFlavor.allCases.contains(where: { own.contains($0.identifier) }) else { return [] }
        return TextFlavor.allCases.filter { !own.contains($0.identifier) }
    }

    /// A text flavor an item doesn't have, made from the first text flavor
    /// it has, whose promise is kept first.
    func translation(ofItemAt index: Int, to wanted: TextFlavor) -> [UInt8]? {
        guard index < items.count,
              let source = TextFlavor.allCases.first(where: { kind in items[index].flavors.contains { $0.type == kind.identifier } }),
              source != wanted else { return nil }
        let item = items[index].identifier
        if items[index].flavors.first(where: { $0.type == source.identifier })?.bytes == nil {
            keepPromise(item: item, flavor: source.identifier)
        }
        // The keeper may have changed the items.
        guard let kept = self.index(of: item),
              let bytes = items[kept].flavors.first(where: { $0.type == source.identifier })?.bytes else { return nil }
        return wanted.bytes(source.text(bytes))
    }

    /// Asks for a promised flavor's bytes: what the contents are linked to
    /// for what it promised, or else the owner's keeper.
    func keepPromise(item: UInt, flavor: String) {
        let place = Place(item: item, flavor: flavor)
        if lent.contains(place) { askLender?(place) } else { keeper?(item, flavor) }
    }

    /// The places of the flavors still promised.
    var promised: [(item: UInt, flavor: String)] {
        items.flatMap { item in item.flavors.filter { $0.bytes == nil }.map { (item.identifier, $0.type) } }
    }
}

/// The pasteboards of a program, by name.
public final class PasteboardStore: @unchecked Sendable {

    /// The program's own.
    public static let shared = PasteboardStore()

    /// kPasteboardClipboard's name.
    public static let clipboard = "com.apple.pasteboard.clipboard"

    /// kPasteboardFind's name.
    public static let find = "com.apple.pasteboard.find"

    private var named: [String: PasteboardContents] = [:]
    private var uniqueNames = 0

    public init() {}

    func contents(named name: String) -> PasteboardContents {
        if let found = named[name] { return found }
        let made = PasteboardContents()
        named[name] = made
        // The program's clipboard is one, whichever way it is reached, and so is what it last searched for.
        if self === PasteboardStore.shared {
            if name == PasteboardStore.clipboard { _ = ScrapRegistry.shared.clipboard }
            if name == PasteboardStore.find { _ = ScrapRegistry.shared.scrap(named: Scrap.findName) }
        }
        return made
    }

    /// A name no pasteboard of this store has, for kPasteboardUniqueName.
    func uniqueName() -> String {
        repeat { uniqueNames += 1 } while named["com.apple.pasteboard.unique.\(uniqueNames)"] != nil
        return "com.apple.pasteboard.unique.\(uniqueNames)"
    }

    /// PasteboardResolvePromises for every pasteboard: each owner's keeper
    /// is asked for every flavor still promised.
    public func resolveAllPromises() {
        for contents in Array(named.values) { Pasteboard.resolvePromises(of: contents) }
    }
}

/// One reference to a pasteboard.
public final class Pasteboard {

    /// What synchronizing found.
    public struct SyncFlags: OptionSet, Hashable, Sendable {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }

        /// kPasteboardModified: the contents changed since the reference
        /// last synchronized.
        public static let modified = SyncFlags(rawValue: 1 << 0)

        /// kPasteboardClientIsOwner: the reference cleared the contents
        /// last.
        public static let clientIsOwner = SyncFlags(rawValue: 1 << 1)
    }

    /// Asked for the bytes of a promised flavor of an item, which it puts
    /// on the pasteboard.
    public typealias PromiseKeeper = (_ item: UInt, _ flavor: String) -> Void

    /// kPasteboardFlavorPromised: the flag of a flavor that was put as a
    /// promise.
    public static let promisedFlag: UInt32 = 1 << 9

    /// kPasteboardFlavorSystemTranslated: the flag of a flavor that nobody
    /// put, which is made from another when it is asked for.
    public static let systemTranslatedFlag: UInt32 = 1 << 8

    /// The pasteboard's name.
    public let name: String

    private let contents: PasteboardContents
    private var synchronizedChangeCount: Int

    /// The reference's promise keeper. It keeps the promises of the
    /// contents while the reference owns them.
    public var promiseKeeper: PromiseKeeper? {
        didSet { if contents.owner === self { contents.keeper = promiseKeeper } }
    }

    /// PasteboardCreate: a reference to the pasteboard of a name, made if
    /// the store has none; with no name, a new pasteboard of a unique one.
    public init(name: String?, in store: PasteboardStore = .shared) {
        self.name = name ?? store.uniqueName()
        contents = store.contents(named: self.name)
        synchronizedChangeCount = contents.changeCount
    }

    /// PasteboardSynchronize: the reference takes up the contents as they
    /// are now.
    @discardableResult
    public func synchronize() -> SyncFlags {
        var flags: SyncFlags = []
        if synchronizedChangeCount != contents.changeCount {
            synchronizedChangeCount = contents.changeCount
            flags.insert(.modified)
        }
        if contents.owner === self { flags.insert(.clientIsOwner) }
        return flags
    }

    /// PasteboardClear: the contents are emptied and the reference owns
    /// them. Promises nobody asked for are dropped with them.
    public func clear() {
        contents.items = []
        contents.lent = []
        contents.pasteLocation = nil
        contents.owner = self
        contents.keeper = promiseKeeper
        contents.changeCount += 1
        synchronizedChangeCount = contents.changeCount
        contents.changed?(nil, false)
    }

    private func synchronized() throws(PasteboardError) {
        guard synchronizedChangeCount == contents.changeCount else { throw .notSynchronized }
    }

    /// PasteboardGetItemCount.
    public func itemCount() throws(PasteboardError) -> Int {
        try synchronized()
        return contents.items.count
    }

    /// PasteboardGetItemIdentifier: the identifier of the item at an index
    /// from 1.
    public func itemIdentifier(at index: Int) throws(PasteboardError) -> UInt {
        try synchronized()
        guard index >= 1, index <= contents.items.count else { throw .badIndex }
        return contents.items[index - 1].identifier
    }

    private func item(_ identifier: UInt) throws(PasteboardError) -> Int {
        try synchronized()
        guard let index = contents.index(of: identifier) else { throw .badItem }
        return index
    }

    /// PasteboardCopyItemFlavors: the types of an item's flavors, in the
    /// order they were put, and after them the plain text flavors that an
    /// item with text can be given in though nobody put them.
    public func flavors(of item: UInt) throws(PasteboardError) -> [String] {
        let index = try self.item(item)
        return contents.items[index].flavors.map(\.type) + contents.translations(ofItemAt: index).map(\.identifier)
    }

    /// PasteboardGetItemFlavorFlags.
    public func flags(of item: UInt, flavor: String) throws(PasteboardError) -> UInt32 {
        let index = try self.item(item)
        if let found = contents.items[index].flavors.first(where: { $0.type == flavor }) { return found.flags }
        guard contents.translations(ofItemAt: index).contains(where: { $0.identifier == flavor }) else { throw .badFlavor }
        return Pasteboard.systemTranslatedFlag
    }

    /// PasteboardCopyItemFlavorData: a flavor's bytes. The owner's keeper
    /// is asked for a promised flavor's first; one it doesn't put isn't
    /// there.
    public func bytes(of item: UInt, flavor: String) throws(PasteboardError) -> [UInt8] {
        let index = try self.item(item)
        guard let found = contents.items[index].flavors.first(where: { $0.type == flavor }) else {
            guard let wanted = TextFlavor(identifier: flavor), let bytes = contents.translation(ofItemAt: index, to: wanted) else { throw .badFlavor }
            return bytes
        }
        if let bytes = found.bytes { return bytes }
        contents.keepPromise(item: item, flavor: flavor)
        // The keeper may have changed the items.
        guard let kept = contents.index(of: item),
              let bytes = contents.items[kept].flavors.first(where: { $0.type == flavor })?.bytes else { throw .badFlavor }
        return bytes
    }

    /// PasteboardPutItemFlavor: adds a flavor to an item, and the item if
    /// it is new. No bytes promise them, which needs a promise keeper; a
    /// promised flavor is put once more with its bytes.
    public func put(item: UInt, flavor: String, bytes: [UInt8]?, flags: UInt32) throws(PasteboardError) {
        guard contents.owner === self else { throw .notOwner }
        if bytes == nil, contents.keeper == nil { throw .noPromiseKeeper }
        let made = PasteboardContents.Flavor(type: flavor, bytes: bytes, flags: bytes == nil ? flags | Pasteboard.promisedFlag : flags)
        guard let index = contents.index(of: item) else {
            contents.items.append(PasteboardContents.Item(identifier: item, flavors: [made]))
            contents.changed?((item, made), false)
            return
        }
        guard let existing = contents.items[index].flavors.firstIndex(where: { $0.type == flavor }) else {
            contents.items[index].flavors.append(made)
            contents.changed?((item, made), false)
            return
        }
        guard contents.items[index].flavors[existing].bytes == nil, let bytes else { throw .duplicateFlavor }
        contents.items[index].flavors[existing].bytes = bytes
        contents.lent.remove(PasteboardContents.Place(item: item, flavor: flavor))
        contents.changed?((item, contents.items[index].flavors[existing]), true)
    }

    /// PasteboardResolvePromises: the owner's keeper is asked for every
    /// flavor still promised.
    public func resolvePromises() { Pasteboard.resolvePromises(of: contents) }

    static func resolvePromises(of contents: PasteboardContents) {
        for (item, flavor) in contents.promised { contents.keepPromise(item: item, flavor: flavor) }
    }

    /// PasteboardSetPasteLocation and PasteboardCopyPasteLocation: where
    /// the one that pastes wants promised files put, as a URL's text.
    public var pasteLocation: String? {
        get { contents.pasteLocation }
        set { contents.pasteLocation = newValue }
    }
}
