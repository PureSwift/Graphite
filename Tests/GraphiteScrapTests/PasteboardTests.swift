import Testing
import GraphiteScrap

@Suite struct PasteboardTests {

    @Test func referencesOfANameShareContentsAndSeeChangesWhenTheySynchronize() throws {
        let store = PasteboardStore()
        let writer = Pasteboard(name: "org.example.board", in: store), reader = Pasteboard(name: "org.example.board", in: store)
        #expect(writer.synchronize() == [] && reader.synchronize() == [])
        writer.clear()
        try writer.put(item: 7, flavor: "public.utf8-plain-text", bytes: [104, 105], flags: 1)
        #expect(writer.synchronize() == .clientIsOwner)
        // Until it synchronizes, the other reference is told the contents changed.
        #expect(throws: PasteboardError.notSynchronized) { try reader.itemCount() }
        #expect(reader.synchronize() == .modified && reader.synchronize() == [])
        #expect(try reader.itemCount() == 1)
        #expect(try reader.itemIdentifier(at: 1) == 7)
        // The text is there in the other plain text flavors too, though nobody put them.
        #expect(try reader.flavors(of: 7) == ["public.utf8-plain-text", "public.utf16-plain-text", "public.utf16-external-plain-text",
                                              "com.apple.traditional-mac-plain-text"])
        #expect(try reader.flags(of: 7, flavor: "public.utf8-plain-text") == 1)
        #expect(try reader.bytes(of: 7, flavor: "public.utf8-plain-text") == [104, 105])
    }

    @Test func textIsGivenInTheOtherPlainTextFlavors() throws {
        let board = Pasteboard(name: nil, in: PasteboardStore())
        board.clear()
        // "a€" in MacRoman, and an item with no text.
        try board.put(item: 1, flavor: "com.apple.traditional-mac-plain-text", bytes: [0x61, 0xDB], flags: 0)
        try board.put(item: 2, flavor: "com.apple.pict", bytes: [1], flags: 0)
        #expect(try board.flavors(of: 2) == ["com.apple.pict"])
        #expect(try board.flags(of: 1, flavor: "public.utf8-plain-text") == Pasteboard.systemTranslatedFlag)
        #expect(try board.flags(of: 1, flavor: "com.apple.traditional-mac-plain-text") == 0)
        #expect(try board.bytes(of: 1, flavor: "public.utf8-plain-text") == [0x61, 0xE2, 0x82, 0xAC])
        #expect(try board.bytes(of: 1, flavor: "public.utf16-external-plain-text") == [0xFE, 0xFF, 0x00, 0x61, 0x20, 0xAC])
        let native = try board.bytes(of: 1, flavor: "public.utf16-plain-text")
        #expect(native == (UInt16(1).littleEndian == 1 ? [0x61, 0x00, 0xAC, 0x20] : [0x00, 0x61, 0x20, 0xAC]))
        #expect(throws: PasteboardError.badFlavor) { try board.bytes(of: 2, flavor: "public.utf8-plain-text") }
        // Putting the flavor itself makes it the item's own.
        try board.put(item: 1, flavor: "public.utf8-plain-text", bytes: [0x62], flags: 0)
        #expect(try board.flags(of: 1, flavor: "public.utf8-plain-text") == 0)
        #expect(try board.bytes(of: 1, flavor: "public.utf8-plain-text") == [0x62])
        // UTF-16 is read in the order its mark gives, and MacRoman gets a question mark for what it lacks.
        board.clear()
        try board.put(item: 1, flavor: "public.utf16-plain-text", bytes: [0xFE, 0xFF, 0x00, 0x41, 0x4E, 0x2D], flags: 0)
        #expect(try board.bytes(of: 1, flavor: "public.utf8-plain-text") == [0x41, 0xE4, 0xB8, 0xAD])
        #expect(try board.bytes(of: 1, flavor: "com.apple.traditional-mac-plain-text") == [0x41, 0x3F])
    }

    @Test func aPromisedTextIsKeptToTranslateIt() throws {
        let board = Pasteboard(name: nil, in: PasteboardStore())
        var asked = 0
        board.promiseKeeper = { [unowned board] item, flavor in
            asked += 1
            try? board.put(item: item, flavor: flavor, bytes: [0x68, 0x69], flags: 0)
        }
        board.clear()
        try board.put(item: 1, flavor: "public.utf8-plain-text", bytes: nil, flags: 0)
        #expect(try board.bytes(of: 1, flavor: "com.apple.traditional-mac-plain-text") == [0x68, 0x69])
        #expect(asked == 1)
        #expect(try board.bytes(of: 1, flavor: "public.utf8-plain-text") == [0x68, 0x69])
        #expect(asked == 1)
    }

    @Test func whatIsNotThereIsAnError() throws {
        let board = Pasteboard(name: nil, in: PasteboardStore())
        #expect(throws: PasteboardError.notOwner) { try board.put(item: 1, flavor: "a", bytes: [1], flags: 0) }
        board.clear()
        try board.put(item: 1, flavor: "a", bytes: [1], flags: 0)
        try board.put(item: 1, flavor: "b", bytes: [], flags: 0)
        try board.put(item: 2, flavor: "a", bytes: [2], flags: 0)
        #expect(try board.itemCount() == 2)
        #expect(try board.flavors(of: 1) == ["a", "b"])
        #expect(try board.bytes(of: 1, flavor: "b") == [])
        #expect(throws: PasteboardError.badIndex) { try board.itemIdentifier(at: 0) }
        #expect(throws: PasteboardError.badIndex) { try board.itemIdentifier(at: 3) }
        #expect(throws: PasteboardError.badItem) { try board.flavors(of: 3) }
        #expect(throws: PasteboardError.badFlavor) { try board.flags(of: 1, flavor: "c") }
        #expect(throws: PasteboardError.badFlavor) { try board.bytes(of: 2, flavor: "b") }
        #expect(throws: PasteboardError.duplicateFlavor) { try board.put(item: 1, flavor: "a", bytes: [3], flags: 0) }
        #expect(throws: PasteboardError.noPromiseKeeper) { try board.put(item: 1, flavor: "c", bytes: nil, flags: 0) }
    }

    @Test func clearingTakesTheContentsFromTheirOwner() throws {
        let store = PasteboardStore()
        let first = Pasteboard(name: PasteboardStore.clipboard, in: store), second = Pasteboard(name: PasteboardStore.clipboard, in: store)
        first.clear()
        try first.put(item: 1, flavor: "a", bytes: [1], flags: 0)
        second.clear()
        #expect(second.synchronize() == .clientIsOwner)
        #expect(first.synchronize() == .modified)
        #expect(try first.itemCount() == 0)
        #expect(throws: PasteboardError.notOwner) { try first.put(item: 1, flavor: "a", bytes: [1], flags: 0) }
    }

    @Test func aPromisedFlavorComesFromItsKeeperWhenItIsWanted() throws {
        let store = PasteboardStore()
        let owner = Pasteboard(name: "org.example.promises", in: store), reader = Pasteboard(name: "org.example.promises", in: store)
        var asked: [String] = []
        owner.clear()
        owner.promiseKeeper = { [unowned owner] item, flavor in
            asked.append("\(item):\(flavor)")
            if flavor != "never" { try? owner.put(item: item, flavor: flavor, bytes: Array(flavor.utf8), flags: 0) }
        }
        try owner.put(item: 5, flavor: "late", bytes: nil, flags: 4)
        try owner.put(item: 5, flavor: "never", bytes: nil, flags: 0)
        try owner.put(item: 6, flavor: "later", bytes: nil, flags: 0)
        reader.synchronize()
        #expect(try reader.flags(of: 5, flavor: "late") == 4 | Pasteboard.promisedFlag)
        #expect(asked.isEmpty)
        #expect(try reader.bytes(of: 5, flavor: "late") == Array("late".utf8))
        #expect(try reader.bytes(of: 5, flavor: "late") == Array("late".utf8))
        #expect(asked == ["5:late"])
        #expect(throws: PasteboardError.badFlavor) { try reader.bytes(of: 5, flavor: "never") }
        // The rest are asked for when the owner is about to go away.
        asked = []
        store.resolveAllPromises()
        #expect(asked == ["5:never", "6:later"])
        #expect(try reader.bytes(of: 6, flavor: "later") == Array("later".utf8))
    }

    @Test func pasteboardsWithNoNameAreApart() throws {
        let store = PasteboardStore()
        let first = Pasteboard(name: nil, in: store), second = Pasteboard(name: nil, in: store)
        #expect(first.name != second.name)
        first.clear()
        try first.put(item: 1, flavor: "a", bytes: [1], flags: 0)
        #expect(try second.itemCount() == 0)
        first.pasteLocation = "file:///tmp/"
        #expect(Pasteboard(name: first.name, in: store).pasteLocation == "file:///tmp/" && second.pasteLocation == nil)
    }
}
