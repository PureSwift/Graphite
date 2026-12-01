import Testing
import GraphiteCore
import GraphiteAutomation

@Suite struct DescriptorByteOrderTests {

    /// A descriptor as a big-endian guest makes it.
    private func guest(_ type: FourCharCode, _ bytes: [UInt8]) -> Descriptor { Descriptor(type: type, bytes: bytes) }

    @Test func numbersReverseByTheirWidth() {
        let short = guest(DescriptorType.sInt16, [0x12, 0x34]).fromBigEndian()
        #expect(short.load(as: Int16.self) == 0x1234)
        #expect(guest(DescriptorType.sInt32, [0, 0, 1, 2]).fromBigEndian().load(as: Int32.self) == 0x0102)
        #expect(guest(DescriptorType.double, [0x3F, 0xF0, 0, 0, 0, 0, 0, 0]).fromBigEndian().load(as: Double.self) == 1)
        #expect(guest(DescriptorType.type, Array("TEXT".utf8)).fromBigEndian().code == "TEXT")
        // A PSN's halves and a rectangle's sides each reverse alone.
        let psn = guest(DescriptorType.processSerialNumber, [0, 0, 0, 0, 0, 0, 0, 2]).fromBigEndian()
        #expect(psn == AppleEvent.currentProcess)
        let rect = guest("qdrt", [0, 1, 0, 2, 0, 3, 0, 4]).fromBigEndian()
        #expect(rect.load(as: (Int16, Int16, Int16, Int16).self).map { [$0.0, $0.1, $0.2, $0.3] } == [1, 2, 3, 4])
        // Booleans, text and unknown types are bytes.
        for descriptor in [guest(DescriptorType.boolean, [1]), Descriptor(text: "ab"), guest("what", [1, 2, 3, 4])] {
            #expect(descriptor.fromBigEndian() == descriptor)
        }
    }

    @Test func malformedDataIsKept() {
        // A number of the wrong length, and an FSSpec too short to have a folder.
        #expect(guest(DescriptorType.sInt32, [1, 2]).fromBigEndian().bytes == [1, 2])
        #expect(guest(DescriptorType.fsSpec, [0, 1, 0]).fromBigEndian().bytes == [0, 1, 0])
        // UTF-16 text: each whole unit, and an odd byte left over.
        #expect(guest(DescriptorType.unicodeText, [0, 0x41, 0, 0x42, 9]).fromBigEndian().bytes ==
                (ByteOrder.host == .littleEndian ? [0x41, 0, 0x42, 0, 9] : [0, 0x41, 0, 0x42, 9]))
    }

    @Test func structuresReverseOnlyTheirNumbers() {
        // An FSSpec: volume -1, folder 2, then its name as it is.
        let name: [UInt8] = [3] + Array("Doc".utf8) + [UInt8](repeating: 0, count: 60)
        let spec = guest(DescriptorType.fsSpec, [0xFF, 0xFF, 0, 0, 0, 2] + name).fromBigEndian()
        #expect(spec.bytes.withUnsafeBytes { ($0.loadUnaligned(as: Int16.self), $0.loadUnaligned(fromByteOffset: 2, as: UInt32.self)) } == (-1, 2))
        #expect(Array(spec.bytes.dropFirst(6)) == name)
        // An alias handle's header, and not its record.
        let alias = guest(DescriptorType.alias, [0, 0, 0, 0, 0, 8, 0xAA, 0xBB]).fromBigEndian()
        #expect(Array(alias.bytes.suffix(2)) == [0xAA, 0xBB])
        #expect(alias.bytes.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 4, as: UInt16.self) } == 8)
    }

    @Test func eventsConvertThroughout() throws {
        // The guest's oapp, attributes and all, built big-endian.
        var guestEvent = Descriptor(type: DescriptorType.appleEvent, isKeyed: true)
        guestEvent.setAttribute(AppleEvent.Attribute.eventClass, guest(DescriptorType.type, Array("aevt".utf8)))
        guestEvent.setAttribute(AppleEvent.Attribute.eventID, guest(DescriptorType.type, Array("odoc".utf8)))
        guestEvent.setAttribute(AppleEvent.Attribute.returnID, guest(DescriptorType.sInt16, [0, 7]))
        guestEvent.setAttribute(AppleEvent.Attribute.transactionID, guest(DescriptorType.sInt32, [0, 0, 0, 9]))
        guestEvent[AppleEvent.Parameter.directObject] = .list([.record([("size" as FourCharCode, guest(DescriptorType.sInt32, [0, 0, 1, 0]))])])
        let event = try AppleEvent(guestEvent.fromBigEndian())
        #expect(event.eventClass == "aevt" && event.eventID == "odoc" && event.returnID == 7)
        #expect(event.descriptor.attribute(AppleEvent.Attribute.transactionID)?.load(as: Int32.self) == 9)
        let size = try event[parameter: AppleEvent.Parameter.directObject]?.item(at: 1).descriptor["size"]
        #expect(size?.load(as: Int32.self) == 256)
        // And back again, byte for byte.
        #expect(event.descriptor.toBigEndian() == guestEvent)
        // The same order both ways changes nothing.
        #expect(guestEvent.converted(from: .bigEndian, to: .bigEndian) == guestEvent)
    }

    @Test func hostsAddTheirOwnLayouts() {
        var layouts = ScalarLayout.standard
        layouts["pair"] = ScalarLayout(fields: [2, 4])
        let pair = guest("pair", [0, 1, 0, 0, 0, 2]).fromBigEndian(layouts: layouts)
        #expect(pair.bytes.withUnsafeBytes { ($0.loadUnaligned(as: UInt16.self), $0.loadUnaligned(fromByteOffset: 2, as: UInt32.self)) } == (1, 2))
    }
}
