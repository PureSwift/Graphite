import Testing
import GraphiteCore
import GraphiteAutomation

@Suite struct DescriptorTableTests {

    @Test func identitiesNameOnlyTheirOwnDescriptor() throws {
        let table = DescriptorTable()
        let first = table.insert(Descriptor(Int32(1)))
        #expect(try table.descriptor(first) == Descriptor(Int32(1)))
        #expect(table.count == 1 && table.ownership(first) == .owned)
        #expect(try table.dispose(first) == Descriptor(Int32(1)))
        // The slot is reused, in its next generation: the old identity
        // names nothing, not the new descriptor.
        let second = table.insert(Descriptor(Int32(2)))
        #expect(second.slot == first.slot && second.generation == first.generation + 1)
        #expect(throws: MacError.notDescriptor) { try table.descriptor(first) }
        #expect(throws: MacError.notDescriptor) { try table.dispose(first) }
        #expect(throws: MacError.notDescriptor) { try table.replace(first, with: .null) }
        #expect(!table.contains(first) && table.contains(second))
        #expect(try table.descriptor(second) == Descriptor(Int32(2)))
        // One never given.
        #expect(throws: MacError.notDescriptor) { try table.descriptor(DescriptorID(slot: 40, generation: 0)) }
    }

    @Test func updatesAndCopies() throws {
        let table = DescriptorTable()
        let list = table.insert(.list())
        try table.update(list) { (list: inout Descriptor) throws(MacError) in try list.put(Descriptor(true), at: 0) }
        let copy = try table.duplicate(list)
        try table.update(list) { (list: inout Descriptor) throws(MacError) in try list.removeItem(at: 1) }
        #expect(try table.descriptor(list).count == 0)
        #expect(try table.descriptor(copy).count == 1)
        // A failed change keeps what it did before failing.
        #expect(throws: MacError.illegalIndex) {
            try table.update(copy) { (list: inout Descriptor) throws(MacError) in
                try list.put(Descriptor(false), at: 0)
                try list.removeItem(at: 9)
            }
        }
        #expect(try table.descriptor(copy).count == 2)
    }

    @Test func loansEndOnlyWithTheLender() throws {
        let table = DescriptorTable()
        let event = table.lend(AppleEvent(eventClass: "aevt", eventID: "oapp").descriptor)
        #expect(table.ownership(event) == .borrowed)
        // AEDisposeDesc of a borrowed descriptor reports noErr and keeps it.
        #expect(try table.dispose(event) == nil)
        try table.update(event) { $0[AppleEvent.Parameter.directObject] = Descriptor(Int16(3)) }
        let owned = table.insert(.null)
        #expect(throws: MacError.parameter) { try table.endLoan(owned) }
        let returned = try table.endLoan(event)
        #expect(returned[AppleEvent.Parameter.directObject] == Descriptor(Int16(3)))
        #expect(throws: MacError.notDescriptor) { try table.endLoan(event) }
        #expect(table.count == 1)
    }

    @Test func removingAllEndsEveryIdentity() throws {
        let table = DescriptorTable()
        let ids = (0 ..< 3).map { table.insert(Descriptor(Int32($0))) } + [table.lend(.null)]
        table.removeAll()
        #expect(table.count == 0)
        for id in ids { #expect(!table.contains(id)) }
        #expect(table.insert(.null).generation == 1)
    }
}
