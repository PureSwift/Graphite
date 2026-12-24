import Testing
import GraphiteScrap

@Suite struct ScrapTests {

    private let text: UInt32 = 0x5445_5854

    @Test func puttingAndGetting() throws {
        let scrap = Scrap(name: "test")
        try scrap.put(type: text, flags: 0, size: 3, bytes: Array("abc".utf8))
        #expect(try scrap.bytes(of: text) == Array("abc".utf8))
        #expect(try scrap.size(of: text) == 3)
        #expect(throws: ScrapError.duplicateFlavor) { try scrap.put(type: text, flags: 0, size: 1, bytes: [1]) }
        #expect(throws: ScrapError.flavorNotFound) { try scrap.bytes(of: 0x5049_4354) }
        scrap.clear()
        #expect(scrap.flavors.isEmpty)
    }

    @Test func badFlavors() {
        let scrap = Scrap(name: "test")
        #expect(throws: ScrapError.illegalType) { try scrap.put(type: 0, flags: 0, size: 1, bytes: [1]) }
        #expect(throws: ScrapError.illegalFlags) { try scrap.put(type: text, flags: 4, size: 1, bytes: [1]) }
        #expect(throws: ScrapError.illegalSize) { try scrap.put(type: text, flags: 0, size: -2, bytes: nil) }
        #expect(throws: ScrapError.illegalSize) { try scrap.put(type: text, flags: 0, size: -1, bytes: [1]) }
    }

    @Test func sizeZeroIsNoPromise() throws {
        let scrap = Scrap(name: "test")
        try scrap.put(type: text, flags: 0, size: 0, bytes: nil)
        #expect(try scrap.bytes(of: text) == [])
    }

    @Test func promises() throws {
        let scrap = Scrap(name: "test")
        try scrap.put(type: text, flags: 1, size: ScrapFlavor.sizeUnknown, bytes: nil)
        #expect(try scrap.flags(of: text) == 1)
        #expect(throws: ScrapError.noPromiseKeeper) { try scrap.bytes(of: text) }
        var asked: [UInt32] = []
        scrap.promiseKeeper = { [unowned scrap] type in
            asked.append(type)
            do throws(ScrapError) { try scrap.put(type: type, flags: 1, size: 2, bytes: [7, 8]) } catch { return error.rawValue }
            return 0
        }
        #expect(try scrap.size(of: text) == 2)
        #expect(try scrap.bytes(of: text) == [7, 8])
        #expect(asked == [text])
    }

    @Test func brokenPromises() throws {
        let scrap = Scrap(name: "test")
        try scrap.put(type: text, flags: 0, size: 4, bytes: nil)
        #expect(throws: ScrapError.flagsMismatch) { try scrap.put(type: text, flags: 1, size: 4, bytes: [1, 2, 3, 4]) }
        #expect(throws: ScrapError.sizeMismatch) { try scrap.put(type: text, flags: 0, size: 2, bytes: [1, 2]) }
        scrap.promiseKeeper = { _ in 0 }
        #expect(throws: ScrapError.promiseNotKept) { try scrap.keepPromises() }
    }

    @Test func namedScraps() {
        let registry = ScrapRegistry()
        let clipboard = registry.clipboard
        #expect(clipboard.name == Scrap.clipboardName)
        #expect(registry.scrap(named: Scrap.clipboardName) === clipboard)
        #expect(registry.contains(clipboard) && !registry.contains(Scrap(name: Scrap.clipboardName)))
    }
}
