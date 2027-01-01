import Testing
@testable import GraphiteCore

// What Inside Macintosh: Text says of ReplaceText: every instance of the key
// gets the substitute, a character at a time, and the result is how many.
@Suite struct ReplaceTextTests {
    private func text(_ string: String) -> [UInt8] { Array(string.utf8) }

    @Test func everyInstanceIsReplaced() {
        var bytes = text("abcdefghijklmnopqrstuvwxyzabcdefghijklmnopqrstuvwxyz")
        let changes = replaceText(&bytes, key: text("mnop"), with: text("KILROY WAS HERE"))
        #expect(changes == 2)
        #expect(bytes == text("abcdefghijklKILROY WAS HEREqrstuvwxyzabcdefghijklKILROY WAS HEREqrstuvwxyz"))
    }

    @Test func aTextWithoutTheKeyStaysAsItIs() {
        var bytes = text("no such thing")
        #expect(replaceText(&bytes, key: text("^0"), with: text("x")) == 0)
        #expect(bytes == text("no such thing"))
    }

    @Test func theSubstituteMayBeEmptyOrHoldTheKey() {
        var shorter = text("a^0b^0")
        #expect(replaceText(&shorter, key: text("^0"), with: []) == 2)
        #expect(shorter == text("ab"))
        // The search goes on after what was put in.
        var longer = text("aXa")
        #expect(replaceText(&longer, key: text("X"), with: text("XX")) == 1)
        #expect(longer == text("aXXa"))
    }

    @Test func instancesDoNotOverlap() {
        var bytes = text("aaaa")
        #expect(replaceText(&bytes, key: text("aa"), with: text("b")) == 2)
        #expect(bytes == text("bb"))
        var odd = text("aaa")
        #expect(replaceText(&odd, key: text("aa"), with: text("b")) == 1)
        #expect(odd == text("ba"))
    }

    @Test func anEmptyKeyOrOneLongerThanTheTextIsNotFound() {
        var bytes = text("abc")
        #expect(replaceText(&bytes, key: [], with: text("x")) == 0)
        #expect(replaceText(&bytes, key: text("abcd"), with: text("x")) == 0)
        #expect(bytes == text("abc"))
        var empty: [UInt8] = []
        #expect(replaceText(&empty, key: text("a"), with: text("x")) == 0)
    }

    @Test func theSecondByteOfAPairIsNotTheKey() {
        // 0x92 begins a two-byte character whose second byte is the key's only byte.
        var bytes: [UInt8] = [0x92, 0xA9, 0x41, 0xA9]
        let changes = replaceText(&bytes, key: [0xA9], with: text("(c)")) { $0 >= 0x81 && $0 <= 0x9F }
        #expect(changes == 1)
        #expect(bytes == [0x92, 0xA9, 0x41] + text("(c)"))
        // Without the script's pairs both bytes are found.
        var plain: [UInt8] = [0x92, 0xA9, 0x41, 0xA9]
        #expect(replaceText(&plain, key: [0xA9], with: []) == 2)
        #expect(plain == [0x92, 0x41])
        // A pair's first byte at the very end stands alone.
        var cut: [UInt8] = [0x41, 0x92]
        #expect(replaceText(&cut, key: [0x41], with: [0x42]) { $0 == 0x92 } == 1)
        #expect(cut == [0x42, 0x92])
    }
}
