import GraphiteCore

/// Why a Drag Manager request failed.
public struct DragError: Error, Equatable, Sendable {
    /// The result code programs see.
    public let code: Int16

    public init(code: Int16) { self.code = code }

    /// No item has the reference number or index (`badDragItemErr`).
    public static let badItem = DragError(code: -1851)
    /// The item has no flavor of the type or at the index (`badDragFlavorErr`).
    public static let badFlavor = DragError(code: -1852)
    /// The item already has a flavor of the type (`duplicateFlavorErr`).
    public static let duplicateFlavor = DragError(code: -1853)
    /// A promised flavor's data was never supplied (`cantGetFlavorErr`).
    public static let cannotGetFlavor = DragError(code: -1854)
}

/// What a flavor of a drag item is like.
public struct DragFlavorFlags: OptionSet, Hashable, Sendable {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }

    /// Only the sender of the drag sees the flavor.
    public static let senderOnly = DragFlavorFlags(rawValue: 1 << 0)
    /// The sender translated the data from another flavor.
    public static let senderTranslated = DragFlavorFlags(rawValue: 1 << 1)
    /// A receiver shouldn't store the data.
    public static let notSaved = DragFlavorFlags(rawValue: 1 << 2)
    /// The system translated the data from another flavor.
    public static let systemTranslated = DragFlavorFlags(rawValue: 1 << 8)
    /// The data is supplied only when a receiver asks for it.
    public static let dataPromised = DragFlavorFlags(rawValue: 1 << 9)
}

/// Where a drag is, relative to where it started.
public struct DragAttributes: OptionSet, Hashable, Sendable {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }

    /// The drag has been outside the window it started in.
    public static let hasLeftSenderWindow = DragAttributes(rawValue: 1 << 0)
    /// The drag is over a window of the application that started it.
    public static let insideSenderApplication = DragAttributes(rawValue: 1 << 1)
    /// The drag is over the window it started in.
    public static let insideSenderWindow = DragAttributes(rawValue: 1 << 2)
}

/// A drag: the items being dragged, each with its data in one or more
/// flavors, and where the drag started, is and ended.
public struct Drag: Sendable {
    private struct Flavor: Sendable {
        var type: FourCharCode
        var flags: DragFlavorFlags
        /// Nil while the data is promised and not yet supplied.
        var data: [UInt8]?
    }

    private struct Item: Sendable {
        var reference: UInt
        var bounds: Rect?
        var flavors: [Flavor]
    }

    private var items: [Item] = []

    /// Where the mouse went down, in global coordinates; (0, 0) before the
    /// drag starts.
    public private(set) var origin = Point(v: 0, h: 0)
    /// Where the mouse is, or where the drop was.
    public private(set) var mouse = Point(v: 0, h: 0)
    /// Where the dragged items are drawn: the mouse, unless a tracking
    /// handler constrained it.
    public var pinnedMouse = Point(v: 0, h: 0)
    /// The modifier keys now, 0 before the drag starts.
    public private(set) var modifiers: Int16 = 0
    /// The modifier keys when the mouse went down.
    public private(set) var mouseDownModifiers: Int16 = 0
    /// The modifier keys when the mouse came up, 0 until then.
    public private(set) var mouseUpModifiers: Int16 = 0
    /// Where the drag is relative to its start.
    public private(set) var attributes: DragAttributes = []
    /// What a receiver in the sending application may do with the data.
    public var localActions: UInt32 = .max
    /// What a receiver in another application may do with the data.
    public var remoteActions: UInt32 = .max
    /// What the receiver did with the data.
    public var dropAction: UInt32 = 0
    /// How a failed drag behaves; bit 0 is the zoom back animation.
    public var behaviors: UInt32 = 1

    public init() {}

    // MARK: Items and flavors

    /// The number of items.
    public var itemCount: Int { items.count }

    /// The reference number of the item at a 1-based index.
    public func itemReference(at index: Int) throws(DragError) -> UInt {
        guard index >= 1, index <= items.count else { throw .badItem }
        return items[index - 1].reference
    }

    /// Takes every item away, as when the pasteboard a drag contains is
    /// cleared. Where the drag is stays as it was.
    public mutating func removeItems() { items = [] }

    /// Adds a flavor to an item, making the item if no item has the
    /// reference number. Nil data is a promise, to be supplied when asked
    /// for.
    public mutating func addFlavor(item reference: UInt, type: FourCharCode, data: [UInt8]?,
                                   flags: DragFlavorFlags) throws(DragError) {
        var flags = flags
        if data == nil { flags.insert(.dataPromised) }
        let flavor = Flavor(type: type, flags: flags, data: data)
        guard let index = items.firstIndex(where: { $0.reference == reference }) else {
            items.append(Item(reference: reference, bounds: nil, flavors: [flavor]))
            return
        }
        guard !items[index].flavors.contains(where: { $0.type == type }) else { throw .duplicateFlavor }
        items[index].flavors.append(flavor)
    }

    /// Puts bytes into a flavor's data at an offset, growing the data to
    /// hold them; this is how a promise is kept.
    public mutating func setFlavorData(item reference: UInt, type: FourCharCode, bytes: [UInt8],
                                       offset: Int) throws(DragError) {
        let (item, flavor) = try find(reference, type)
        var data = items[item].flavors[flavor].data ?? []
        let end = max(offset, 0) + bytes.count
        if data.count < end { data.append(contentsOf: [UInt8](repeating: 0, count: end - data.count)) }
        data.replaceSubrange(max(offset, 0) ..< end, with: bytes)
        items[item].flavors[flavor].data = data
    }

    /// The number of flavors of an item.
    public func flavorCount(item reference: UInt) throws(DragError) -> Int {
        try items[index(of: reference)].flavors.count
    }

    /// The type of an item's flavor at a 1-based index.
    public func flavorType(item reference: UInt, at index: Int) throws(DragError) -> FourCharCode {
        let flavors = try items[self.index(of: reference)].flavors
        guard index >= 1, index <= flavors.count else { throw .badFlavor }
        return flavors[index - 1].type
    }

    /// The flags of a flavor.
    public func flavorFlags(item reference: UInt, type: FourCharCode) throws(DragError) -> DragFlavorFlags {
        let (item, flavor) = try find(reference, type)
        return items[item].flavors[flavor].flags
    }

    /// Whether a flavor's data was promised and hasn't been supplied.
    public func isAwaitingData(item reference: UInt, type: FourCharCode) throws(DragError) -> Bool {
        let (item, flavor) = try find(reference, type)
        return items[item].flavors[flavor].data == nil
    }

    /// The size of a flavor's data.
    public func flavorDataSize(item reference: UInt, type: FourCharCode) throws(DragError) -> Int {
        let (item, flavor) = try find(reference, type)
        guard let data = items[item].flavors[flavor].data else { throw .cannotGetFlavor }
        return data.count
    }

    /// Up to `count` bytes of a flavor's data from an offset; none at or
    /// past the end.
    public func flavorData(item reference: UInt, type: FourCharCode, offset: Int, count: Int) throws(DragError) -> [UInt8] {
        let (item, flavor) = try find(reference, type)
        guard let data = items[item].flavors[flavor].data else { throw .cannotGetFlavor }
        let start = min(max(offset, 0), data.count)
        return Array(data[start ..< min(start + max(count, 0), data.count)])
    }

    /// Where an item is, in global coordinates: its bounds moved by as far
    /// as the pinned mouse is from where the drag started. An item whose
    /// bounds were never set is an empty rectangle at the pinned mouse.
    public func bounds(item reference: UInt) throws(DragError) -> Rect {
        guard let set = try items[index(of: reference)].bounds else {
            return Rect(top: pinnedMouse.v, left: pinnedMouse.h, bottom: pinnedMouse.v, right: pinnedMouse.h)
        }
        return set.offsetBy(dh: pinnedMouse.h &- origin.h, dv: pinnedMouse.v &- origin.v)
    }

    /// Sets where an item is when the drag starts, in global coordinates.
    public mutating func setBounds(_ bounds: Rect, item reference: UInt) throws(DragError) {
        items[try index(of: reference)].bounds = bounds
    }

    private func index(of reference: UInt) throws(DragError) -> Int {
        guard let index = items.firstIndex(where: { $0.reference == reference }) else { throw .badItem }
        return index
    }

    private func find(_ reference: UInt, _ type: FourCharCode) throws(DragError) -> (Int, Int) {
        let item = try index(of: reference)
        guard let flavor = items[item].flavors.firstIndex(where: { $0.type == type }) else { throw .badFlavor }
        return (item, flavor)
    }

    // MARK: The course of a drag

    /// The mouse went down at a point: the drag starts there, inside the
    /// window it started in.
    public mutating func begin(at point: Point, modifiers: Int16) {
        origin = point
        mouse = point
        pinnedMouse = point
        self.modifiers = modifiers
        mouseDownModifiers = modifiers
        mouseUpModifiers = 0
        dropAction = 0
        attributes = [.insideSenderApplication, .insideSenderWindow]
    }

    /// The mouse moved. `insideApplication` says whether it is over one of
    /// the sending application's windows, and `insideSenderWindow` whether
    /// that is the window the drag started in.
    public mutating func move(to point: Point, modifiers: Int16, insideApplication: Bool, insideSenderWindow: Bool) {
        mouse = point
        pinnedMouse = point
        self.modifiers = modifiers
        var next: DragAttributes = attributes.intersection(.hasLeftSenderWindow)
        if insideApplication { next.insert(.insideSenderApplication) }
        if insideSenderWindow { next.insert(.insideSenderWindow) } else { next.insert(.hasLeftSenderWindow) }
        attributes = next
    }

    /// The mouse came up: the drop is where the mouse last was.
    public mutating func end(modifiers: Int16) {
        self.modifiers = modifiers
        mouseUpModifiers = modifiers
    }
}

/// A message to a drag tracking handler.
public enum DragTrackingMessage: Int16, Sendable {
    /// The drag came into the windows the handler covers.
    case enterHandler = 1
    /// The drag came into a window.
    case enterWindow = 2
    /// The drag is in a window.
    case inWindow = 3
    /// The drag left a window.
    case leaveWindow = 4
    /// The drag left the windows the handler covers.
    case leaveHandler = 5
}

/// Works out which messages tracking handlers get as a drag moves between
/// windows. A handler gets `enterHandler` when the drag comes to a window
/// it covers from one it doesn't, `enterWindow` for each window entered,
/// `inWindow` for every move in one, and the leave messages in reverse.
public struct DragTracker<Window: Hashable & Sendable, Handler: Hashable & Sendable>: Sendable {
    /// One message for one handler about one window.
    public struct Step: Hashable, Sendable {
        public var handler: Handler
        public var message: DragTrackingMessage
        public var window: Window
    }

    private var window: Window?
    private var handlers: [Handler] = []

    public init() {}

    /// The window the drag is over.
    public var current: Window? { window }

    /// The drag is over a window (or none) that these handlers cover, in
    /// the order they are to be called: the messages to send.
    public mutating func move(to next: Window?, handlers nextHandlers: [Handler]) -> [Step] {
        var steps: [Step] = []
        if next != window {
            if let window {
                for handler in handlers { steps.append(Step(handler: handler, message: .leaveWindow, window: window)) }
                for handler in handlers where next == nil || !nextHandlers.contains(handler) {
                    steps.append(Step(handler: handler, message: .leaveHandler, window: window))
                }
            }
            if let next {
                for handler in nextHandlers {
                    if window == nil || !handlers.contains(handler) {
                        steps.append(Step(handler: handler, message: .enterHandler, window: next))
                    }
                    steps.append(Step(handler: handler, message: .enterWindow, window: next))
                }
            }
            window = next
            handlers = next == nil ? [] : nextHandlers
        }
        if let window {
            for handler in handlers { steps.append(Step(handler: handler, message: .inWindow, window: window)) }
        }
        return steps
    }

    /// The drag ended: the leave messages for the window it was over.
    public mutating func finish() -> [Step] { move(to: nil, handlers: []) }
}
