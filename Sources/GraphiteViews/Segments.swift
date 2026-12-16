// What a segmented view is made of: its segments, each with a behavior, a
// value and a command, and what a click in one of them does.

/// The segments of an HISegmentedView, numbered from 1.
public struct Segments: Sendable {

    /// What a click does to a segment's value.
    public enum Behavior: UInt32, Sendable {
        /// Nothing: it is a button.
        case momentary = 1
        /// Selects it, and no other of the view's with this behavior.
        case radio
        /// Selects it, or no longer does.
        case toggles
        /// Selects it, until a program says otherwise.
        case sticky
    }

    /// A segment as the view first has it.
    public struct Segment: Hashable, Sendable {
        public var behavior = Behavior.momentary
        public var attributes: UInt32 = 0
        public internal(set) var value: Int32 = 0
        public var isEnabled = true
        /// 0 for none.
        public var command: UInt32 = 0
        public var label = ""
        /// How wide its label and image are, if a program says so.
        public var contentWidth: Double?

        public init() {}
    }

    public private(set) var all: [Segment] = []

    public init() {}

    /// New segments come after those there are, and the last ones go first.
    public var count: Int {
        get { all.count }
        set {
            let count = max(0, newValue)
            if count < all.count { all.removeLast(all.count - count) }
            while all.count < count { all.append(Segment()) }
        }
    }

    /// The segment with a number, if there is one.
    public subscript(number: Int) -> Segment? {
        all.indices.contains(number - 1) ? all[number - 1] : nil
    }

    /// Changes a segment, but not its value. False if there is none.
    @discardableResult
    public mutating func change(_ number: Int, _ body: (inout Segment) -> Void) -> Bool {
        guard all.indices.contains(number - 1) else { return false }
        body(&all[number - 1])
        return true
    }

    /// HISegmentedViewSetSegmentValue. Selecting a radio segment leaves the
    /// others as they are: only the whole view's value and a click do that.
    @discardableResult
    public mutating func setValue(_ value: Int32, of number: Int) -> Bool {
        guard all.indices.contains(number - 1) else { return false }
        all[number - 1].value = value
        return true
    }

    /// The whole view's value: the number of its selected radio segment, or 0.
    public var selection: Int {
        get { all.firstIndex { $0.behavior == .radio && $0.value != 0 }.map { $0 + 1 } ?? 0 }
        set {
            for index in all.indices where all[index].behavior == .radio { all[index].value = index + 1 == newValue ? 1 : 0 }
        }
    }

    /// A click in a segment. False for one that is disabled or isn't there.
    @discardableResult
    public mutating func click(_ number: Int) -> Bool {
        guard let segment = self[number], segment.isEnabled else { return false }
        switch segment.behavior {
        case .momentary: break
        case .radio: selection = number
        case .toggles: all[number - 1].value = segment.value == 0 ? 1 : 0
        case .sticky: all[number - 1].value = 1
        }
        return true
    }
}
