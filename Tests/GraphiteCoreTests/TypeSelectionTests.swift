import Testing
import GraphiteCore

@Suite struct TypeSelectionTests {

    private func typed(_ text: String, at ticks: UInt32 = 100) -> TypeSelection {
        var selection = TypeSelection()
        for byte in text.utf8 { _ = selection.add(byte, at: ticks) }
        return selection
    }

    @Test func keysJoinUntilTheTimeout() {
        var selection = TypeSelection()
        let first = selection.add(UInt8(ascii: "a"), at: 100), second = selection.add(UInt8(ascii: "b"), at: 160)
        #expect(first && second)
        #expect(selection.keys == Array("ab".utf8))
        #expect(selection.lastKeyTicks == 160)
        // More than a second later the keys start over.
        let third = selection.add(UInt8(ascii: "c"), at: 221)
        #expect(third)
        #expect(selection.keys == Array("c".utf8))
        // Control characters aren't keys to select by.
        let control = selection.add(0x0D, at: 222), delete = selection.add(0x7F, at: 222)
        #expect(!control && !delete)
        #expect(selection.keys == Array("c".utf8) && selection.lastKeyTicks == 221)
        selection.clear()
        #expect(selection.keys.isEmpty && selection.lastKeyTicks == 0)
    }

    @Test func aFullRecordTakesNoMoreKeys() {
        var selection = typed(String(repeating: "x", count: 63))
        #expect(selection.keys.count == 63)
        let more = selection.add(UInt8(ascii: "y"), at: 100)
        #expect(!more)
        #expect(selection.keys.count == 63)
        #expect(TypeSelection(keys: [UInt8](repeating: 0x41, count: 80)).keys.count == 63)
    }

    @Test func comparingIgnoresCaseAndAccents() {
        let selection = typed("Ba")
        #expect(selection.compare(to: "ba") == 0)
        #expect(selection.compare(to: "bat") == -1)
        #expect(selection.compare(to: "Apple") == 1)
        #expect(selection.compare(to: PascalString(bytes: [0x62, 0x87])) == 0) // "b" and a with an acute accent
        #expect(selection.begins("BANANA"))
        #expect(!selection.begins("b"))
    }

    @Test func findingAnItem() {
        let names: [PascalString?] = ["Pear", "apple", nil, "Banana", "banjo", "cherry"]
        func find(_ text: String, _ mode: TypeSelection.Mode = .normal) -> Int? {
            typed(text).findItem(count: names.count, mode: mode) { names[$0] }
        }
        #expect(find("b") == 3)
        #expect(find("banj") == 4)
        // Nothing begins with it: the first that sorts after.
        #expect(find("bb") == 5)
        // Nothing sorts after: the last of all.
        #expect(find("z") == 0)
        #expect(find("banana", .next) == 4)
        #expect(find("banana", .previous) == 1)
        #expect(find("a", .previous) == 1)
        #expect(find("zz", .next) == 0)
        #expect(find("") == nil)
        #expect(typed("a").findItem(count: 0) { _ in "a" } == nil)
        #expect(typed("a").findItem(count: 2) { _ in nil } == nil)
    }
}
