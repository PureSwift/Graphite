import GraphiteCore
import GraphiteEvents
import Testing

// Spec, from the Drag Manager reference: an item is made by the first
// flavor added under its reference number; items and flavors are indexed
// from 1 in the order added; a second flavor of a type is duplicateFlavorErr
// (-1853); an unknown item is badDragItemErr (-1851) and an unknown type or
// index badDragFlavorErr (-1852). A flavor added without data is a promise.

@Test func itemsAndFlavorsKeepTheirOrder() throws {
    var drag = Drag()
    try drag.addFlavor(item: 7, type: "TEXT", data: [1, 2, 3], flags: [])
    try drag.addFlavor(item: 3, type: "PICT", data: [9], flags: .senderOnly)
    try drag.addFlavor(item: 7, type: "styl", data: [], flags: [])
    #expect(drag.itemCount == 2)
    #expect(try drag.itemReference(at: 1) == 7)
    #expect(try drag.itemReference(at: 2) == 3)
    #expect(throws: DragError.badItem) { try drag.itemReference(at: 0) }
    #expect(throws: DragError.badItem) { try drag.itemReference(at: 3) }
    #expect(try drag.flavorCount(item: 7) == 2)
    #expect(try drag.flavorType(item: 7, at: 2) == "styl")
    #expect(throws: DragError.badFlavor) { try drag.flavorType(item: 7, at: 3) }
    #expect(throws: DragError.badFlavor) { try drag.flavorType(item: 7, at: 0) }
    #expect(try drag.flavorFlags(item: 3, type: "PICT") == .senderOnly)
    #expect(throws: DragError.duplicateFlavor) { try drag.addFlavor(item: 7, type: "TEXT", data: [], flags: []) }
    #expect(throws: DragError.badItem) { try drag.flavorCount(item: 99) }
    #expect(throws: DragError.badFlavor) { try drag.flavorDataSize(item: 3, type: "TEXT") }
}

@Test func flavorDataIsReadInPieces() throws {
    var drag = Drag()
    try drag.addFlavor(item: 1, type: "TEXT", data: [10, 11, 12, 13, 14], flags: [])
    #expect(try drag.flavorDataSize(item: 1, type: "TEXT") == 5)
    #expect(try drag.flavorData(item: 1, type: "TEXT", offset: 0, count: 2) == [10, 11])
    #expect(try drag.flavorData(item: 1, type: "TEXT", offset: 4, count: 8) == [14])
    #expect(try drag.flavorData(item: 1, type: "TEXT", offset: 9, count: 8).isEmpty)
    try drag.setFlavorData(item: 1, type: "TEXT", bytes: [7, 7], offset: 4)
    #expect(try drag.flavorData(item: 1, type: "TEXT", offset: 0, count: 99) == [10, 11, 12, 13, 7, 7])
}

@Test func promisedDataIsMissingUntilSupplied() throws {
    var drag = Drag()
    try drag.addFlavor(item: 1, type: "TEXT", data: nil, flags: [])
    #expect(try drag.flavorFlags(item: 1, type: "TEXT").contains(.dataPromised))
    #expect(try drag.isAwaitingData(item: 1, type: "TEXT"))
    #expect(throws: DragError.cannotGetFlavor) { try drag.flavorDataSize(item: 1, type: "TEXT") }
    try drag.setFlavorData(item: 1, type: "TEXT", bytes: [5, 6], offset: 0)
    #expect(try !drag.isAwaitingData(item: 1, type: "TEXT"))
    #expect(try drag.flavorData(item: 1, type: "TEXT", offset: 0, count: 10) == [5, 6])
}

// Spec: the mouse, pinned mouse and modifiers are zero before a drag
// starts; the mouse-up modifiers are zero until it ends; the origin stays.
// Item bounds follow the pinned mouse, and bounds never set read as an
// empty rectangle at the pinned mouse. The attributes say whether the drag
// is in the sender's window or application, and whether it ever left the
// window.

@Test func aDragFollowsTheMouse() throws {
    var drag = Drag()
    try drag.addFlavor(item: 1, type: "TEXT", data: [], flags: [])
    try drag.addFlavor(item: 2, type: "TEXT", data: [], flags: [])
    try drag.setBounds(Rect(top: 10, left: 20, bottom: 30, right: 60), item: 1)
    #expect(drag.mouse == Point(v: 0, h: 0) && drag.modifiers == 0 && drag.attributes.isEmpty)
    drag.begin(at: Point(v: 15, h: 25), modifiers: 0x100)
    #expect(drag.attributes == [.insideSenderApplication, .insideSenderWindow])
    #expect(try drag.bounds(item: 1) == Rect(top: 10, left: 20, bottom: 30, right: 60))
    drag.move(to: Point(v: 115, h: 35), modifiers: 0x900, insideApplication: true, insideSenderWindow: false)
    #expect(drag.attributes == [.insideSenderApplication, .hasLeftSenderWindow])
    #expect(try drag.bounds(item: 1) == Rect(top: 110, left: 30, bottom: 130, right: 70))
    #expect(try drag.bounds(item: 2) == Rect(top: 115, left: 35, bottom: 115, right: 35))
    drag.pinnedMouse = Point(v: 15, h: 35)
    #expect(try drag.bounds(item: 1) == Rect(top: 10, left: 30, bottom: 30, right: 70))
    drag.move(to: Point(v: 20, h: 30), modifiers: 0x900, insideApplication: true, insideSenderWindow: true)
    #expect(drag.attributes == [.insideSenderApplication, .insideSenderWindow, .hasLeftSenderWindow])
    drag.move(to: Point(v: 900, h: 900), modifiers: 0x900, insideApplication: false, insideSenderWindow: false)
    #expect(drag.attributes == .hasLeftSenderWindow)
    #expect(drag.mouseUpModifiers == 0)
    drag.end(modifiers: 0x800)
    #expect(drag.mouseUpModifiers == 0x800 && drag.mouseDownModifiers == 0x100)
    #expect(drag.origin == Point(v: 15, h: 25) && drag.mouse == Point(v: 900, h: 900))
}

// Spec: a handler gets enterHandler once on coming to the windows it
// covers, enterWindow and leaveWindow for each window, inWindow for every
// move within one, and leaveHandler on leaving its windows; moving between
// two windows of the same handler sends no second enterHandler.

@Test func trackingMessagesBracketWindows() {
    var tracker = DragTracker<Int, String>()
    func messages(_ steps: [DragTracker<Int, String>.Step]) -> [String] {
        steps.map { "\($0.handler):\($0.message.rawValue):\($0.window)" }
    }
    #expect(messages(tracker.move(to: nil, handlers: [])).isEmpty)
    #expect(messages(tracker.move(to: 1, handlers: ["w1", "app"])) == ["w1:1:1", "w1:2:1", "app:1:1", "app:2:1", "w1:3:1", "app:3:1"])
    #expect(messages(tracker.move(to: 1, handlers: ["w1", "app"])) == ["w1:3:1", "app:3:1"])
    #expect(messages(tracker.move(to: 2, handlers: ["app"])) == ["w1:4:1", "app:4:1", "w1:5:1", "app:2:2", "app:3:2"])
    #expect(tracker.current == 2)
    #expect(messages(tracker.move(to: nil, handlers: [])) == ["app:4:2", "app:5:2"])
    #expect(messages(tracker.move(to: 1, handlers: ["w1"])) == ["w1:1:1", "w1:2:1", "w1:3:1"])
    #expect(messages(tracker.finish()) == ["w1:4:1", "w1:5:1"])
    #expect(messages(tracker.finish()).isEmpty)
}

@Test func removingADragsItemsKeepsWhereItIs() throws {
    var drag = Drag()
    drag.begin(at: Point(v: 10, h: 20), modifiers: 0)
    try drag.addFlavor(item: 7, type: "TEXT", data: [1], flags: [])
    try drag.addFlavor(item: 8, type: "PICT", data: nil, flags: [])
    drag.removeItems()
    #expect(drag.itemCount == 0)
    #expect(throws: DragError.badItem) { try drag.flavorCount(item: 7) }
    #expect(drag.origin == Point(v: 10, h: 20))
    // An item's number can be used again.
    try drag.addFlavor(item: 7, type: "TEXT", data: [2], flags: [])
    #expect(try drag.flavorData(item: 7, type: "TEXT", offset: 0, count: 4) == [2])
}
