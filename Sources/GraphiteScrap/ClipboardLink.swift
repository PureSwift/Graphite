/// Makes a scrap and a pasteboard one clipboard: what is put or cleared
/// through either shows through the other. The scrap's flavors are those of
/// the pasteboard's first item, for the types `FlavorIdentifier` knows; other
/// types and other items stay on the side that put them. A promise made on
/// one side is kept by that side's keeper when the other asks for the bytes.
/// Text that the pasteboard's owner puts is the scrap's in the other plain
/// text flavors too, as the pasteboard gives it.
///
/// The program's own clipboard scrap and clipboard pasteboard are joined
/// when either is first reached, and so are its find scrap and find
/// pasteboard.
public enum ClipboardLink {

    /// The identifier of the item a pasteboard gets for a scrap's flavors
    /// when it has none.
    public static let scrapItem: UInt = 1

    /// kScrapFlavorMaskSenderOnly and kScrapFlavorMaskTranslated, which are
    /// kPasteboardFlavorSenderOnly and kPasteboardFlavorSenderTranslated.
    private static let sharedFlags: UInt32 = 0x3

    /// kScrapFlavorMaskTranslated.
    private static let translatedFlag: UInt32 = 0x2

    /// Joins a scrap to the pasteboard of a name in a store. What either
    /// holds already stays as it is.
    public static func join(_ scrap: Scrap, to store: PasteboardStore, pasteboard name: String = PasteboardStore.clipboard) {
        let contents = store.contents(named: name)

        scrap.changed = { [weak contents] flavor, keptPromise in
            guard let contents else { return }
            guard let flavor else {
                contents.items = []
                contents.lent = []
                contents.pasteLocation = nil
                contents.owner = nil
                contents.keeper = nil
                contents.changeCount += 1
                return
            }
            guard let identifier = FlavorIdentifier.identifier(ofType: flavor.type) else { return }
            if keptPromise {
                guard let item = contents.items.first?.identifier,
                      contents.lent.contains(PasteboardContents.Place(item: item, flavor: identifier)),
                      let at = contents.items[0].flavors.firstIndex(where: { $0.type == identifier }) else { return }
                contents.items[0].flavors[at].bytes = flavor.bytes
                contents.lent.remove(PasteboardContents.Place(item: item, flavor: identifier))
                return
            }
            if contents.items.isEmpty { contents.items.append(PasteboardContents.Item(identifier: scrapItem, flavors: [])) }
            guard !contents.items[0].flavors.contains(where: { $0.type == identifier }) else { return }
            let flags = flavor.flags & sharedFlags | (flavor.isPromised ? Pasteboard.promisedFlag : 0)
            contents.items[0].flavors.append(PasteboardContents.Flavor(type: identifier, bytes: flavor.bytes, flags: flags))
            if flavor.isPromised { contents.lent.insert(PasteboardContents.Place(item: contents.items[0].identifier, flavor: identifier)) }
            contents.changeCount += 1
        }
        contents.askLender = { [weak scrap] place in
            guard let scrap, let type = FlavorIdentifier.type(ofIdentifier: place.flavor) else { return }
            // The scrap's keeper puts the flavor, which comes back through `changed`.
            _ = try? scrap.flavor(type)
        }

        contents.changed = { [weak scrap, weak contents] put, _ in
            guard let scrap, let contents else { return }
            guard let put else { return scrap.empty() }
            guard contents.items.first?.identifier == put.item,
                  let type = FlavorIdentifier.type(ofIdentifier: put.flavor.type) else { return }
            scrap.take(ScrapFlavor(type: type, flags: put.flavor.flags & sharedFlags,
                                   size: put.flavor.bytes?.count ?? ScrapFlavor.sizeUnknown, bytes: put.flavor.bytes))
            // The text flavors the item can be given in are the scrap's too, promised and marked as translated.
            for kind in contents.translations(ofItemAt: 0) {
                guard let other = FlavorIdentifier.type(ofIdentifier: kind.identifier) else { continue }
                scrap.take(ScrapFlavor(type: other, flags: translatedFlag, size: ScrapFlavor.sizeUnknown, bytes: nil), standIn: true)
            }
        }
        scrap.askLender = { [weak scrap, weak contents] type in
            guard let scrap, let contents, let identifier = FlavorIdentifier.identifier(ofType: type),
                  let item = contents.items.first else { return }
            if item.flavors.contains(where: { $0.type == identifier }) {
                // The owner's keeper puts the flavor, which comes back through `changed`.
                contents.keeper?(item.identifier, identifier)
            } else if let kind = TextFlavor(identifier: identifier), let bytes = contents.translation(ofItemAt: 0, to: kind) {
                scrap.take(ScrapFlavor(type: type, flags: translatedFlag, size: bytes.count, bytes: bytes), standIn: true)
            }
        }
    }
}
