import Testing
import Foundation
import GraphiteCore
import GraphiteFiles

/// GetDCtlEntry's table, checked against what Mac OS 9.2.2 had in its unit
/// table (ReferenceTests/Retro68, DeviceManagerCapture.c).
@Suite struct DeviceControlTableTests {

    /// Each reference number of the capture, with its entry's flags, or nil.
    private static let capture: [(number: Int16, flags: UInt16?, delay: Int16, mask: UInt16, menu: Int16, refnum: Int16)] = {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let data = try! Data(contentsOf: root.appendingPathComponent("ReferenceTests/Retro68/DeviceManager-macos-9.2.2-ppc.txt"))
        var result: [(Int16, UInt16?, Int16, UInt16, Int16, Int16)] = []
        for line in String(decoding: data, as: UTF8.self).split(separator: "\r") where line.hasPrefix("GetDCtlEntry ") && !line.contains("qhdr") {
            let words = line.split(separator: " ").map(String.init)
            let number = Int16(words[1])!
            if words.contains("nil") && words[3] == "nil" { result.append((number, nil, 0, 0, 0, 0)); continue }
            func after(_ key: String) -> String { words[words.firstIndex(of: key)! + 1] }
            result.append((number, UInt16(after("flags").dropFirst(2), radix: 16)!, Int16(after("delay"))!,
                           UInt16(after("emask").dropFirst(2), radix: 16)!, Int16(after("menu"))!, Int16(after("refnum"))!))
        }
        return result
    }()

    @Test func theCaptureCoversEveryNegativeNumberItAsked() {
        #expect(Self.capture.count == 64)
        #expect(Self.capture.contains { $0.flags == nil } && Self.capture.contains { $0.flags != nil })
    }

    @Test func anEntryIsLookedUpByItsOwnReferenceNumber() throws {
        var table = DeviceControlTable()
        for item in Self.capture {
            guard let flags = item.flags else { continue }
            // dCtlRefNum was the number asked for, in every entry the capture saw.
            #expect(item.refnum == item.number)
            try table.add(DeviceControlEntry(referenceNumber: item.refnum, flags: flags, delay: item.delay,
                                             eventMask: item.mask, menu: item.menu))
        }
        for item in Self.capture {
            let entry = table.entry(referenceNumber: item.number)
            #expect((entry != nil) == (item.flags != nil), "\(item.number)")
            #expect(entry?.flags == item.flags)
        }
    }

    @Test func aTableWithNoDriversHasNoEntries() throws {
        var table = DeviceControlTable()
        for number in Int16(-96) ... 20 { #expect(table.entry(referenceNumber: number) == nil) }
        // Only units of the table take a driver.
        #expect(throws: MacError.self) { try table.add(DeviceControlEntry(referenceNumber: 0, flags: 0x4400)) }
        #expect(throws: MacError.self) { try table.add(DeviceControlEntry(referenceNumber: -97, flags: 0x4400)) }
        try table.add(DeviceControlEntry(referenceNumber: -96, flags: 0x4400))
        #expect(table.entry(referenceNumber: -96)?.flags == 0x4400)
        #expect(table.entry(referenceNumber: -97) == nil)
    }
}
