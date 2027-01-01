import Testing
import GraphiteScrap

// A scrap and a pasteboard joined as one clipboard. How the two show through
// each other is this library's own rule; the type identifiers are those of
// Apple's list of system-declared identifiers.
@Suite struct ClipboardLinkTests {
    private let text: UInt32 = 0x5445_5854, picture: UInt32 = 0x5049_4354, styles: UInt32 = 0x7374_796C
    private let textIdentifier = "com.apple.traditional-mac-plain-text", pictureIdentifier = "com.apple.pict"
    private let unicode: UInt32 = 0x7574_7874, utf8: UInt32 = 0x7574_6638, external: UInt32 = 0x7574_3136
    private let otherText = ["public.utf16-plain-text", "public.utf8-plain-text", "public.utf16-external-plain-text"]

    private func joined() -> (Scrap, Pasteboard, Pasteboard) {
        let scrap = Scrap(name: Scrap.clipboardName), store = PasteboardStore()
        ClipboardLink.join(scrap, to: store)
        return (scrap, Pasteboard(name: PasteboardStore.clipboard, in: store), Pasteboard(name: PasteboardStore.clipboard, in: store))
    }

    @Test func typesHaveTheListsIdentifiers() {
        #expect(FlavorIdentifier.identifier(ofType: text) == textIdentifier)
        #expect(FlavorIdentifier.type(ofIdentifier: textIdentifier) == text)
        #expect(FlavorIdentifier.identifier(ofType: 0x7574_7874) == "public.utf16-plain-text")
        // Every type of an identifier leads to it; it is known by the first.
        #expect(FlavorIdentifier.identifier(ofType: 0x4D50_4547) == "public.mpeg")
        #expect(FlavorIdentifier.type(ofIdentifier: "public.mpeg") == 0x4D50_4720)
        #expect(FlavorIdentifier.identifier(ofType: styles) == nil)
        #expect(FlavorIdentifier.type(ofIdentifier: "org.example.none") == nil)
    }

    @Test func whatTheScrapIsGivenIsOnThePasteboard() throws {
        let (scrap, board, _) = joined()
        scrap.clear()
        try scrap.put(type: text, flags: 1, size: 2, bytes: [104, 105])
        try scrap.put(type: styles, flags: 0, size: 1, bytes: [9])
        try scrap.put(type: picture, flags: 0, size: 3, bytes: [1, 2, 3])
        // Someone else changed it, and nobody's reference owns it.
        #expect(throws: PasteboardError.notSynchronized) { try board.itemCount() }
        #expect(board.synchronize() == .modified)
        #expect(try board.itemCount() == 1)
        let item = try board.itemIdentifier(at: 1)
        #expect(item == ClipboardLink.scrapItem)
        // The type with no identifier stays the scrap's alone.
        #expect(try board.flavors(of: item) == [textIdentifier, pictureIdentifier] + otherText)
        #expect(try board.bytes(of: item, flavor: textIdentifier) == [104, 105])
        #expect(try board.flags(of: item, flavor: textIdentifier) == 1)
        #expect(throws: PasteboardError.notOwner) { try board.put(item: item, flavor: "public.png", bytes: [], flags: 0) }
        scrap.clear()
        #expect(board.synchronize() == .modified)
        #expect(try board.itemCount() == 0)
    }

    @Test func whatThePasteboardIsGivenIsInTheScrap() throws {
        let (scrap, board, _) = joined()
        try scrap.put(type: styles, flags: 0, size: 1, bytes: [9])
        board.clear()
        #expect(scrap.flavors.isEmpty)
        try board.put(item: 40, flavor: textIdentifier, bytes: [111, 107], flags: 2)
        try board.put(item: 40, flavor: "org.example.own", bytes: [7], flags: 0)
        try board.put(item: 41, flavor: pictureIdentifier, bytes: [5], flags: 0)
        // Only the first item's flavors, and of them those with a four-character type.
        // The text is there in the other plain text flavors too, marked as translated.
        #expect(scrap.flavors.map(\.type) == [text, unicode, utf8, external])
        #expect(try scrap.flags(of: unicode) == 2)
        #expect(try scrap.bytes(of: text) == [111, 107])
        #expect(try scrap.flags(of: text) == 2)
        #expect(try scrap.size(of: text) == 2)
        // The scrap can add to what the pasteboard's owner put.
        try scrap.put(type: picture, flags: 0, size: 1, bytes: [6])
        #expect(board.synchronize() == [.modified, .clientIsOwner])
        #expect(try board.flavors(of: 40) == [textIdentifier, "org.example.own", pictureIdentifier] + otherText)
        #expect(try board.itemCount() == 2)
        #expect(throws: ScrapError.duplicateFlavor) { try scrap.put(type: text, flags: 2, size: 1, bytes: [1]) }
    }

    @Test func aScrapsPromiseIsKeptForThePasteboard() throws {
        let (scrap, board, _) = joined()
        var asked: [UInt32] = []
        scrap.clear()
        scrap.promiseKeeper = { [unowned scrap] type in
            asked.append(type)
            try? scrap.put(type: type, flags: 0, size: 3, bytes: [7, 8, 9])
            return 0
        }
        try scrap.put(type: text, flags: 0, size: ScrapFlavor.sizeUnknown, bytes: nil)
        board.synchronize()
        #expect(try board.flags(of: ClipboardLink.scrapItem, flavor: textIdentifier) == Pasteboard.promisedFlag)
        #expect(asked.isEmpty)
        #expect(try board.bytes(of: ClipboardLink.scrapItem, flavor: textIdentifier) == [7, 8, 9])
        #expect(asked == [text])
        // Keeping it changed nothing a reference has to synchronize for, and it is kept once.
        #expect(board.synchronize() == [])
        #expect(try board.bytes(of: ClipboardLink.scrapItem, flavor: textIdentifier) == [7, 8, 9])
        #expect(try scrap.bytes(of: text) == [7, 8, 9])
        #expect(asked == [text])
    }

    @Test func aPasteboardsPromiseIsKeptForTheScrap() throws {
        let (scrap, board, other) = joined()
        var asked: [String] = []
        board.promiseKeeper = { [unowned board] item, flavor in
            asked.append(flavor)
            try? board.put(item: item, flavor: flavor, bytes: [3, 4], flags: 0)
        }
        board.clear()
        try board.put(item: 5, flavor: textIdentifier, bytes: nil, flags: 0)
        #expect(scrap.flavors.map(\.isPromised) == [true, true, true, true])
        #expect(try scrap.flags(of: text) == 0)
        #expect(asked.isEmpty)
        #expect(try scrap.size(of: text) == 2)
        #expect(asked == [textIdentifier])
        #expect(try scrap.bytes(of: text) == [3, 4])
        other.synchronize()
        #expect(try other.bytes(of: 5, flavor: textIdentifier) == [3, 4])
        #expect(asked == [textIdentifier])
    }

    @Test func textThePasteboardsOwnerPutsIsTheScrapsInEveryTextFlavor() throws {
        let (scrap, board, _) = joined()
        board.clear()
        // "né" as UTF-8.
        try board.put(item: 3, flavor: "public.utf8-plain-text", bytes: [0x6E, 0xC3, 0xA9], flags: 0)
        #expect(scrap.flavors.map(\.type) == [utf8, unicode, external, text])
        // MacRoman has é at 0x8E.
        #expect(try scrap.bytes(of: text) == [0x6E, 0x8E])
        #expect(try scrap.size(of: external) == 6)
        #expect(try scrap.bytes(of: external) == [0xFE, 0xFF, 0x00, 0x6E, 0x00, 0xE9])
        // The owner's own flavor takes the place of the translated one.
        try board.put(item: 3, flavor: textIdentifier, bytes: [0x41], flags: 0)
        #expect(try scrap.bytes(of: text) == [0x41])
        #expect(try scrap.flags(of: text) == 0)
        #expect(scrap.flavors.count == 4)
    }

    @Test func aPromiseNobodyKeepsIsAnError() throws {
        let (scrap, board, _) = joined()
        board.promiseKeeper = { _, _ in }
        board.clear()
        try board.put(item: 5, flavor: textIdentifier, bytes: nil, flags: 0)
        #expect(throws: ScrapError.promiseNotKept) { try scrap.bytes(of: text) }
        scrap.clear()
        scrap.promiseKeeper = { _ in 0 }
        try scrap.put(type: picture, flags: 0, size: 4, bytes: nil)
        board.synchronize()
        #expect(throws: PasteboardError.badFlavor) { try board.bytes(of: ClipboardLink.scrapItem, flavor: pictureIdentifier) }
    }

    @Test func otherScrapsAndPasteboardsAreApart() throws {
        let (scrap, _, _) = joined()
        let store = PasteboardStore(), apart = Pasteboard(name: PasteboardStore.clipboard, in: store)
        scrap.clear()
        try scrap.put(type: text, flags: 0, size: 1, bytes: [1])
        #expect(apart.synchronize() == [])
        #expect(try apart.itemCount() == 0)
        // The program's own clipboard is joined when it is first reached.
        let own = Pasteboard(name: PasteboardStore.clipboard), ownScrap = ScrapRegistry.shared.clipboard
        own.clear()
        try own.put(item: 1, flavor: textIdentifier, bytes: [65], flags: 0)
        #expect(try ownScrap.bytes(of: text) == [65])
        own.clear()
        #expect(ownScrap.flavors.isEmpty)
        // So is what it last searched for, apart from the clipboard.
        let find = ScrapRegistry.shared.scrap(named: Scrap.findName), findBoard = Pasteboard(name: PasteboardStore.find)
        find.clear()
        try find.put(type: text, flags: 0, size: 1, bytes: [66])
        findBoard.synchronize()
        #expect(try findBoard.bytes(of: ClipboardLink.scrapItem, flavor: textIdentifier) == [66])
        #expect(try own.itemCount() == 0)
        find.clear()
    }
}
