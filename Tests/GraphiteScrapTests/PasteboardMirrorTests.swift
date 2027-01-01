import Testing
import GraphiteScrap

// A pasteboard kept in step with another holder of items, as a drag is.
// The rules are this library's own.
@Suite struct PasteboardMirrorTests {
    private let text: UInt32 = 0x5445_5854, picture: UInt32 = 0x5049_4354, own: UInt32 = 0x6F77_6E20
    private let textIdentifier = "com.apple.traditional-mac-plain-text", pictureIdentifier = "com.apple.pict"

    /// The other holder: what it was given, in order.
    private final class Holder {
        struct Flavor: Equatable { var item: UInt, type: UInt32, bytes: [UInt8]?, flags: UInt32 }
        var given: [Flavor] = []
        var cleared = 0
        var promised: [UInt32: [UInt8]] = [:]
        var asked: [UInt32] = []
    }

    private func mirror(_ board: Pasteboard, _ store: PasteboardStore, _ holder: Holder) -> PasteboardMirror? {
        PasteboardMirror(pasteboard: board.name, in: store,
                         put: { holder.given.append(Holder.Flavor(item: $0, type: $1, bytes: $2, flags: $3)) },
                         clear: { holder.cleared += 1 },
                         keep: { _, type in holder.asked.append(type); return holder.promised[type] })
    }

    @Test func whatThePasteboardHasAndGetsTheHolderIsGiven() throws {
        let store = PasteboardStore(), board = Pasteboard(name: nil, in: store), holder = Holder()
        board.clear()
        try board.put(item: 9, flavor: textIdentifier, bytes: [1], flags: 4)
        try board.put(item: 9, flavor: "org.example.own", bytes: [2], flags: 0)
        let joined = try #require(mirror(board, store, holder))
        #expect(holder.given == [Holder.Flavor(item: 9, type: text, bytes: [1], flags: 4)])
        try board.put(item: 10, flavor: pictureIdentifier, bytes: [3, 4], flags: 1)
        #expect(holder.given.last == Holder.Flavor(item: 10, type: picture, bytes: [3, 4], flags: 1))
        board.clear()
        #expect(holder.cleared == 1)
        // A second joining of the same pasteboard is refused, and after the first ends nothing more is given.
        #expect(mirror(board, store, Holder()) == nil)
        joined.unlink()
        try board.put(item: 11, flavor: textIdentifier, bytes: [5], flags: 0)
        #expect(holder.given.count == 2)
        #expect(mirror(board, store, Holder()) != nil)
    }

    @Test func whatTheHolderAddsIsOnThePasteboard() throws {
        let store = PasteboardStore(), board = Pasteboard(name: nil, in: store), reader = Pasteboard(name: board.name, in: store), holder = Holder()
        let joined = try #require(mirror(board, store, holder))
        joined.put(item: 7, type: text, bytes: [104, 105], flags: 1)
        joined.put(item: 7, type: own, bytes: [9], flags: 0)
        joined.put(item: 8, type: picture, bytes: [1], flags: 0)
        // The holder may give a flavor it added its bytes again, as it fills them in; the flags stay.
        joined.put(item: 7, type: text, bytes: [104], flags: 0)
        joined.put(item: 7, type: text, bytes: [104, 105], flags: 0)
        #expect(throws: PasteboardError.notSynchronized) { try reader.itemCount() }
        #expect(reader.synchronize() == .modified)
        #expect(try reader.itemCount() == 2)
        #expect(try reader.itemIdentifier(at: 2) == 8)
        #expect(try reader.flavors(of: 7).first == textIdentifier)
        #expect(try reader.bytes(of: 7, flavor: textIdentifier) == [104, 105])
        #expect(try reader.flags(of: 7, flavor: textIdentifier) == 1)
        #expect(try reader.flavors(of: 8) == [pictureIdentifier])
        // What the holder was not given back is what it added itself.
        #expect(holder.given.isEmpty)
        // A flavor the pasteboard's owner put is not the holder's to change.
        board.clear()
        try board.put(item: 7, flavor: textIdentifier, bytes: [1], flags: 0)
        joined.put(item: 7, type: text, bytes: [2], flags: 0)
        #expect(try board.bytes(of: 7, flavor: textIdentifier) == [1])
    }

    @Test func eachSideKeepsItsOwnPromises() throws {
        let store = PasteboardStore(), board = Pasteboard(name: nil, in: store), holder = Holder()
        let joined = try #require(mirror(board, store, holder))
        // The holder's promise, asked for through the pasteboard.
        joined.put(item: 1, type: picture, bytes: nil, flags: 0)
        board.synchronize()
        #expect(try board.flags(of: 1, flavor: pictureIdentifier) == Pasteboard.promisedFlag)
        #expect(throws: PasteboardError.badFlavor) { try board.bytes(of: 1, flavor: pictureIdentifier) }
        // It is the holder's to keep, not the pasteboard owner's.
        #expect(joined.keep(item: 1, type: picture) == nil)
        holder.promised[picture] = [7, 7]
        #expect(try board.bytes(of: 1, flavor: pictureIdentifier) == [7, 7])
        #expect(try board.bytes(of: 1, flavor: pictureIdentifier) == [7, 7])
        #expect(holder.asked == [picture, picture])
        // Or given by the holder before anyone asks.
        joined.put(item: 2, type: picture, bytes: nil, flags: 0)
        joined.put(item: 2, type: picture, bytes: [8], flags: 0)
        board.synchronize()
        #expect(try board.bytes(of: 2, flavor: pictureIdentifier) == [8])
        #expect(holder.asked.count == 2)

        // The pasteboard owner's promise, asked for by the holder.
        var kept = 0
        board.promiseKeeper = { [unowned board] item, flavor in
            kept += 1
            try? board.put(item: item, flavor: flavor, bytes: [3], flags: 0)
        }
        board.clear()
        try board.put(item: 4, flavor: textIdentifier, bytes: nil, flags: 0)
        #expect(holder.given.last == Holder.Flavor(item: 4, type: text, bytes: nil, flags: Pasteboard.promisedFlag))
        #expect(joined.keep(item: 4, type: text) == [3])
        #expect(kept == 1)
        // The holder is given the bytes as the owner puts them.
        #expect(holder.given.last?.bytes == [3])
        #expect(joined.keep(item: 4, type: text) == [3])
        #expect(kept == 1)
        #expect(joined.keep(item: 5, type: text) == nil && joined.keep(item: 4, type: own) == nil)
    }

    @Test func theClipboardIsJoinedAlready() {
        let scrap = Scrap(name: Scrap.clipboardName), store = PasteboardStore()
        ClipboardLink.join(scrap, to: store)
        #expect(PasteboardMirror(pasteboard: PasteboardStore.clipboard, in: store, put: { _, _, _, _ in }, clear: {}, keep: { _, _ in nil }) == nil)
    }
}
