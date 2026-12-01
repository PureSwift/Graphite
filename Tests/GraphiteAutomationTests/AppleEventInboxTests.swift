import Testing
import GraphiteCore
import GraphiteEvents
import GraphiteAutomation

@Suite struct AppleEventInboxTests {

    private func outcome(_ delivery: AppleEventDispatcher.Delivery) throws -> AppleEventDispatcher.Outcome {
        guard case .finished(let outcome) = delivery else { throw MacError.parameter }
        return outcome
    }

    @Test func recordsCarryTheClassAndID() {
        let record = AppleEventInbox.record(for: AppleEvent(eventClass: "aevt", eventID: "oapp"), when: 9)
        #expect(record.what == 23 && record.when == 9)
        #expect(record.message == FourCharCode("aevt").rawValue)
        // The ID's high half is `where`'s vertical coordinate.
        #expect(UInt16(bitPattern: record.where_.v) == 0x6F61 && UInt16(bitPattern: record.where_.h) == 0x7070)
        let (eventClass, eventID) = AppleEventInbox.eventClassAndID(of: record)
        #expect(eventClass == "aevt" && eventID == "oapp")
    }

    @Test func launchingWithoutDocumentsOpensTheApplication() throws {
        let queue = ClassicEventQueue()
        let inbox = AppleEventInbox(queue: queue)
        inbox.postLaunch()
        // EventAvail sees it without retrieving it: AEProcessAppleEvent
        // can't take it yet.
        let peeked = try #require(queue.next(mask: ClassicEventQueue.highLevelEventMask, remove: false))
        #expect(throws: MacError.noOutstandingHighLevelEvent) { try inbox.take(peeked) }
        let record = try #require(queue.next(mask: 0xFFFF))
        #expect(AppleEventInbox.eventClassAndID(of: record).eventID == "oapp")
        let (event, reply) = try inbox.take(record)
        #expect(event.eventID == "oapp" && event.isForCurrentProcess && reply.isNull)
        #expect(inbox.count == 0)
        #expect(throws: MacError.noOutstandingHighLevelEvent) { try inbox.take(record) }
    }

    @Test func launchingToPrintQuitsAfter() throws {
        let queue = ClassicEventQueue()
        let inbox = AppleEventInbox(queue: queue)
        inbox.postLaunch(documents: [Descriptor(text: "a"), Descriptor(text: "b")], print: true)
        var ids: [FourCharCode] = []
        while let record = queue.next(mask: ClassicEventQueue.highLevelEventMask) {
            let (event, _) = try inbox.take(record)
            ids.append(event.eventID)
            if event.eventID == "pdoc" { #expect(event[parameter: AppleEvent.Parameter.directObject]?.count == 2) }
        }
        #expect(ids == ["pdoc", "quit"])
        inbox.postLaunch(documents: [Descriptor(text: "a")])
        #expect(try inbox.take(#require(queue.next(mask: 0xFFFF))).event.eventID == "odoc")
    }

    @Test func processingDeliversTheEventRetrievedLast() throws {
        let queue = ClassicEventQueue()
        let inbox = AppleEventInbox(queue: queue)
        let dispatcher = AppleEventDispatcher()
        let table = DescriptorTable()
        dispatcher.install(.init(eventClass: "Grph", eventID: "test") { event, reply in
            reply[AppleEvent.Parameter.directObject] = event[parameter: "num "]
        })
        for number in 1 ... 2 as ClosedRange<Int32> {
            var event = AppleEvent(eventClass: "Grph", eventID: "test")
            event[parameter: "num "] = Descriptor(number)
            inbox.post(event, waitsForReply: true)
        }
        let first = try #require(queue.next(mask: 0xFFFF))
        let second = try #require(queue.next(mask: 0xFFFF))
        let done = try outcome(inbox.process(second, with: dispatcher, in: table))
        #expect(done.reply[AppleEvent.Parameter.directObject] == Descriptor(Int32(2)))
        // The first was retrieved and never processed: it is gone.
        #expect(inbox.count == 0)
        #expect(throws: MacError.noOutstandingHighLevelEvent) { try inbox.process(first, with: dispatcher, in: table) }
        #expect(throws: MacError.noOutstandingHighLevelEvent) { try inbox.process(ClassicEvent(what: 12), with: dispatcher, in: table) }
    }

    @Test func aRecordMustNameTheEventRetrieved() throws {
        let queue = ClassicEventQueue()
        let inbox = AppleEventInbox(queue: queue)
        inbox.post(AppleEvent(eventClass: "Grph", eventID: "test"))
        _ = queue.next(mask: 0xFFFF)
        let other = AppleEventInbox.record(for: AppleEvent(eventClass: "Grph", eventID: "othr"))
        #expect(throws: MacError.noOutstandingHighLevelEvent) { try inbox.take(other) }
        #expect(inbox.count == 1)
    }
}
