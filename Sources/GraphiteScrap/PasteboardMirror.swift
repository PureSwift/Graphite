/// Keeps a pasteboard and another holder of items in step: something that
/// has items by number, each with flavors of four-character types, as a drag
/// has. What either side adds the other gets, item for item, for the types
/// `FlavorIdentifier` knows; other types stay on the side that added them.
/// The flags are the same on both sides. A promise is kept by the side that
/// made it.
///
/// The rules are this library's own: Apple's Drag Manager header only says
/// that a drag made with a pasteboard contains it.
public final class PasteboardMirror {

    /// Gives the other side a flavor the pasteboard's owner put: a new one,
    /// with no bytes for a promise, or the bytes of one it promised.
    public typealias Put = (_ item: UInt, _ type: UInt32, _ bytes: [UInt8]?, _ flags: UInt32) -> Void

    /// Asks the other side for the bytes of a flavor it promised.
    public typealias Keep = (_ item: UInt, _ type: UInt32) -> [UInt8]?

    private let contents: PasteboardContents
    private var linked = true
    /// The flavors the other side added, whose bytes it may give again.
    private var theirs: Set<PasteboardContents.Place> = []

    /// Joins the pasteboard of a name in a store to another holder, which
    /// is given at once what the pasteboard already has. Nil for a
    /// pasteboard that is joined to something already, as the clipboard is
    /// to the scrap.
    public init?(pasteboard name: String, in store: PasteboardStore = .shared,
                 put: @escaping Put, clear: @escaping () -> Void, keep: @escaping Keep) {
        contents = store.contents(named: name)
        guard contents.changed == nil, contents.askLender == nil else { return nil }
        contents.changed = { [weak self] change, _ in
            guard let change else {
                self?.theirs = []
                return clear()
            }
            guard let type = FlavorIdentifier.type(ofIdentifier: change.flavor.type) else { return }
            put(change.item, type, change.flavor.bytes, change.flavor.flags)
        }
        contents.askLender = { [unowned contents] place in
            guard let type = FlavorIdentifier.type(ofIdentifier: place.flavor), let bytes = keep(place.item, type),
                  let item = contents.index(of: place.item),
                  let flavor = contents.items[item].flavors.firstIndex(where: { $0.type == place.flavor }) else { return }
            contents.items[item].flavors[flavor].bytes = bytes
            contents.lent.remove(place)
        }
        for item in contents.items {
            for flavor in item.flavors {
                guard let type = FlavorIdentifier.type(ofIdentifier: flavor.type) else { continue }
                put(item.identifier, type, flavor.bytes, flavor.flags)
            }
        }
    }

    /// The other side added a flavor to an item, with no bytes for a
    /// promise, or gave one it added its bytes, which it may do more than
    /// once as it fills them in. A flavor the pasteboard's owner put stays
    /// as it is. The pasteboard's references see a new flavor as a change
    /// when they synchronize.
    public func put(item: UInt, type: UInt32, bytes: [UInt8]?, flags: UInt32) {
        guard linked, let identifier = FlavorIdentifier.identifier(ofType: type) else { return }
        let place = PasteboardContents.Place(item: item, flavor: identifier)
        let made = PasteboardContents.Flavor(type: identifier, bytes: bytes, flags: bytes == nil ? flags | Pasteboard.promisedFlag : flags)
        guard let index = contents.index(of: item) else {
            contents.items.append(PasteboardContents.Item(identifier: item, flavors: [made]))
            if bytes == nil { contents.lent.insert(place) }
            theirs.insert(place)
            contents.changeCount += 1
            return
        }
        guard let flavor = contents.items[index].flavors.firstIndex(where: { $0.type == identifier }) else {
            contents.items[index].flavors.append(made)
            if bytes == nil { contents.lent.insert(place) }
            theirs.insert(place)
            contents.changeCount += 1
            return
        }
        guard theirs.contains(place), let bytes else { return }
        contents.items[index].flavors[flavor].bytes = bytes
        contents.lent.remove(place)
    }

    /// The bytes of a flavor the pasteboard's owner promised, which its
    /// keeper is asked for; nil if it isn't such a flavor or isn't kept.
    public func keep(item: UInt, type: UInt32) -> [UInt8]? {
        guard linked, let identifier = FlavorIdentifier.identifier(ofType: type),
              !contents.lent.contains(PasteboardContents.Place(item: item, flavor: identifier)),
              let index = contents.index(of: item),
              let flavor = contents.items[index].flavors.first(where: { $0.type == identifier }) else { return nil }
        if let bytes = flavor.bytes { return bytes }
        contents.keeper?(item, identifier)
        // The keeper may have changed the items.
        guard let kept = contents.index(of: item) else { return nil }
        return contents.items[kept].flavors.first(where: { $0.type == identifier })?.bytes
    }

    /// Ends the joining. The pasteboard keeps what it has; flavors the
    /// other side promised and never gave can't be had any more.
    public func unlink() {
        guard linked else { return }
        linked = false
        contents.changed = nil
        contents.askLender = nil
    }
}
