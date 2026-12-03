import Testing
import Foundation
import GraphiteCore
import GraphiteAutomation

/// The data handles of lists, records and events, compared byte for byte with
/// what Mac OS 9.2.2 held (ReferenceTests/Retro68, AEDescLayoutCapture.c).
@Suite struct DescriptorClassicDataTests {

    private static let capture: [String] = {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let data = try! Data(contentsOf: root.appendingPathComponent("ReferenceTests/Retro68/AEDescLayout-macos-9.2.2-ppc.txt"))
        return String(decoding: data, as: UTF8.self).split(separator: "\r").map(String.init)
    }()

    /// The bytes dumped under a label, with what Mac OS left over cleared: the
    /// long at offset 4, and the byte that pads the 3 bytes of "hel", which is
    /// the one that followed them in the probe's memory.
    private func captured(_ label: String, sourceLocation: SourceLocation = #_sourceLocation) -> [UInt8] {
        guard let start = Self.capture.firstIndex(where: { $0.hasPrefix(label + ": type ") }) else {
            Issue.record("no capture for \(label)", sourceLocation: sourceLocation)
            return []
        }
        var hex = ""
        for line in Self.capture[(start + 1)...] {
            guard line.allSatisfy({ $0 == " " || $0.isHexDigit }) else { break }
            hex += line.filter { $0 != " " }
        }
        var bytes = stride(from: 0, to: hex.count, by: 2).map { offset in
            UInt8(hex.dropFirst(offset).prefix(2), radix: 16)!
        }
        bytes.replaceSubrange(4 ..< 8, with: [0, 0, 0, 0])
        let odd: [UInt8] = [0, 0, 0, 3] + Array("hell".utf8)
        for start in bytes.indices.dropLast(odd.count - 1) where Array(bytes[start ..< start + odd.count]) == odd {
            bytes[start + odd.count - 1] = 0
        }
        return bytes
    }

    private func check(_ label: String, _ descriptor: Descriptor, sourceLocation: SourceLocation = #_sourceLocation) throws {
        let expected = captured(label, sourceLocation: sourceLocation)
        #expect(try descriptor.classicData() == expected, "\(label)", sourceLocation: sourceLocation)
        // And the same bytes read back make a descriptor that writes them again.
        let read = try Descriptor(type: descriptor.type, classicData: expected)
        #expect(try read.classicData() == expected, "\(label) read back", sourceLocation: sourceLocation)
    }

    private func long(_ value: Int32) -> Descriptor {
        Descriptor(type: "long", integer: value.bigEndian)
    }

    private func text(_ value: String) -> Descriptor { Descriptor(type: "TEXT", bytes: Array(value.utf8)) }

    @Test func listsAsMacOSKeepsThem() throws {
        var list = Descriptor.list()
        try check("list empty", list)
        try list.put(long(0x11223344), at: 0)
        try check("list long", list)
        try list.put(text("hello"), at: 0)
        try check("list long TEXT", list)
        try list.put(text(""), at: 0)
        try check("list long TEXT empty", list)
        try list.put(.null, at: 0)
        try check("list long TEXT empty null", list)
        try list.removeItem(at: 2)
        try check("list after deleting item 2", list)
    }

    @Test func recordsAndNestingAsMacOSKeepsThem() throws {
        var list = Descriptor.list([long(0x11223344), text(""), .null])
        var record = Descriptor.record()
        try check("record empty", record)
        try record.putParameter("k001", long(1))
        try check("record k001", record)
        try record.putParameter("k002", text("hel"))
        try check("record k001 k002", record)
        try record.putParameter("k001", long(2))
        try check("record k001 replaced", record)
        try record.putParameter("list", list)
        try check("record with a list", record)
        let inner = Descriptor.record([("k007", long(7))])
        try record.putParameter("reco", inner)
        try check("record with a list and a record", record)
        try list.put(inner, at: 0)
        try check("list with a record", list)
    }

    @Test func eventsAsMacOSKeepsThem() throws {
        let target = Descriptor(type: "psn ", bytes: [0, 0, 0, 0, 0, 0, 0, 2])
        var event = AppleEvent(eventClass: "core", eventID: "crel", target: target, returnID: 0x1234,
                               transactionID: 0x55667788).descriptor.toBigEndian()
        // The target's bytes are the program's own already, so they are not swapped.
        event.setAttribute("addr", target)
        try check("event empty", event)
        try event.putParameter("key1", long(11))
        try check("event key1", event)
        try event.putParameter("key2", text("hello"))
        try check("event key1 key2", event)
        let keyword = { (code: String) in Descriptor(type: "keyw", bytes: Array(code.utf8)) }
        event.setAttribute("optk", Descriptor.list([keyword("key1"), keyword("key2")]))
        try check("event with optk", event)
        event.setAttribute("zzzz", long(99))
        try check("event with another attribute", event)
        try event.deleteParameter("key1")
        try check("event without key1", event)

        let read = try Descriptor(type: "aevt", classicData: captured("event without key1"))
        #expect(read.attribute("evcl")?.bytes == Array("core".utf8))
        #expect(read.attribute("rtid")?.bytes == [0x12, 0x34])
        #expect(read.attribute("tran")?.bytes == [0x55, 0x66, 0x77, 0x88])
        #expect(read.attribute("optk")?.items.count == 2)
        #expect(read["key2"]?.bytes == Array("hello".utf8))
    }

    /// A program may put anything in a handle.
    @Test func dataThatDoesNotHoldWhatItSaysIsCorrupt() throws {
        let list = try Descriptor.list([long(1)]).classicData()
        for count in [0, 16, list.count - 2] {
            #expect(throws: MacError(-1702)) { try Descriptor(type: "list", classicData: Array(list.prefix(count))) }
        }
        var tooMany = list
        tooMany[19] = 200
        #expect(throws: MacError(-1702)) { try Descriptor(type: "list", classicData: tooMany) }
        #expect(throws: MacError(-1702)) { try Descriptor(type: "aevt", classicData: list) }
        #expect(throws: MacError(-1704)) { try long(1).classicData() }
    }

    /// Values past a 32-bit Int's, and ones whose sums would pass it.
    @Test(arguments: [0x7FFF_FFFF, 0x8000_0000, 0xFFFF_FFFF] as [UInt32])
    func oversizedSizesAndOffsetsAreCorrupt(value: UInt32) throws {
        let field = withUnsafeBytes(of: value.bigEndian) { Array($0) }
        let list = try Descriptor.list([long(1)]).classicData()
        // Where a list's items start, and its one item's size: its last four
        // bytes before the number.
        for offset in [8, list.count - 8] {
            var bytes = list
            bytes.replaceSubrange(offset ..< offset + 4, with: field)
            #expect(throws: MacError(-1702)) { try Descriptor(type: "list", classicData: bytes) }
        }
        // Where an event's parameters start.
        var event = captured("event without key1")
        event.replaceSubrange(8 ..< 12, with: field)
        #expect(throws: MacError(-1702)) { try Descriptor(type: "aevt", classicData: event) }
    }
}
