import GraphiteCore
import GraphiteEvents
import Testing

@Test func referenceQueueOwnership() throws {
    let type = EventType(eventClass: "test", kind: 42)
    let event = EventReference(CarbonEvent(type: type, time: 12))
    let queue = EventReferenceQueue()
    let otherQueue = EventReferenceQueue()

    #expect(event.retainCount == 1)
    #expect(queue.post(event))
    #expect(event.retainCount == 2)
    #expect(queue.contains(event))
    #expect(!queue.post(event, priority: .high))
    #expect(!otherQueue.post(event))
    let peek = try #require(queue.receive(matching: [type], remove: false))
    #expect(peek === event)
    #expect(event.retainCount == 2)

    let pulled = try #require(queue.receive())
    #expect(pulled === event)
    #expect(!queue.contains(event))
    #expect(event.retainCount == 2)
    pulled.release()
    #expect(event.retainCount == 1)
    #expect(otherQueue.post(event))
    otherQueue.flush()
    #expect(event.retainCount == 1)
}

@Test func referenceCopyAndPriority() throws {
    let type = EventType(eventClass: "test", kind: 42)
    let event = EventReference(CarbonEvent(type: type, time: 12))
    event.setParameter("data", type: "magn", bytes: [1, 2, 3, 4])
    let copy = event.copy()
    copy.setParameter("data", type: "magn", bytes: [9])
    copy.setTime(100)
    #expect(copy.retainCount == 1)
    #expect(event.event.time == 12)
    #expect(event.event.parameter("data")?.bytes == [1, 2, 3, 4])

    let queue = EventReferenceQueue()
    #expect(queue.post(event, priority: .low))
    #expect(queue.post(copy, priority: .high))
    #expect(queue.references[0] === copy)
    #expect(queue.remove(copy))
    #expect(copy.retainCount == 1)
    #expect(queue.count == 1)
    queue.flush(matching: [type])
    #expect(event.retainCount == 1)
}
