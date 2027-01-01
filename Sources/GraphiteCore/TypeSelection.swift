/// The keys typed to pick an item of a list by its name, as the classic
/// TypeSelectRecord keeps them: up to 63 characters, when the last came, and
/// their script. The Text Utilities reference names the calls and the
/// record's fields and little of what they do; the rules here follow the
/// Unicode type selection of the same toolbox, and are this package's own
/// where that says nothing.
public struct TypeSelection: Hashable, Sendable {

    /// The most characters the record holds.
    public static let capacity = 63

    /// The ticks without a key after which the next key starts over: a second.
    public static let timeout: UInt32 = 60

    /// The characters typed, in the script's encoding.
    public var keys: [UInt8]

    /// When the last key came, in ticks.
    public var lastKeyTicks: UInt32

    /// The script of the keys.
    public var script: Int16

    public init(keys: [UInt8] = [], lastKeyTicks: UInt32 = 0, script: Int16 = 0) {
        self.keys = Array(keys.prefix(Self.capacity))
        self.lastKeyTicks = lastKeyTicks
        self.script = script
    }

    /// TypeSelectClear: no keys.
    public mutating func clear() {
        self = TypeSelection()
    }

    /// TypeSelectNewKey: a typed character joins the keys, which start over
    /// when the last key is older than the timeout. False, and nothing
    /// changes, for a control character or when the record is full.
    public mutating func add(_ character: UInt8, at ticks: UInt32, script: Int16 = 0) -> Bool {
        guard character >= 0x20, character != 0x7F else { return false }
        if !keys.isEmpty, ticks &- lastKeyTicks > Self.timeout { keys = [] }
        guard keys.count < Self.capacity else { return false }
        keys.append(character)
        lastKeyTicks = ticks
        self.script = script
        return true
    }

    private var typed: PascalString { PascalString(bytes: keys) }

    /// TypeSelectCompare: how the keys sort against a string, -1 before, 0
    /// the same or 1 after, whatever the case and the accents.
    public func compare(to string: PascalString) -> Int16 {
        TextUtilities.relString(typed, string, caseSensitive: false, diacriticSensitive: false)
    }

    /// Whether a string starts with the keys, whatever the case and the accents.
    public func begins(_ string: PascalString) -> Bool {
        guard string.count >= keys.count else { return false }
        return compare(to: PascalString(bytes: Array(string.bytes.prefix(keys.count)))) == 0
    }

    /// How TypeSelectFindItem looks for its item.
    public enum Mode: Int16, Sendable {
        /// The item before the keys in sorted order.
        case previous = -1
        /// The item the keys mean.
        case normal = 0
        /// The item after the keys in sorted order.
        case next = 1
    }

    /// TypeSelectFindItem: the index of the item of a list the keys pick; nil
    /// with no keys or no items. An item whose name is nil is passed over.
    /// Normally that is the first item in sorted order that begins with the
    /// keys, else the first that sorts after them, else the last of all.
    /// The other modes give the nearest item that sorts before the keys, or
    /// after them, and the first or last of all when there is none.
    public func findItem(count: Int, mode: Mode = .normal, name: (Int) -> PascalString?) -> Int? {
        guard !keys.isEmpty, count > 0 else { return nil }
        var items: [(index: Int, name: PascalString)] = []
        for index in 0 ..< count { if let found = name(index) { items.append((index, found)) } }
        func order(_ first: PascalString, _ second: PascalString) -> Int16 {
            TextUtilities.relString(first, second, caseSensitive: false, diacriticSensitive: false)
        }
        // A stable sort, so that of two names alike the earlier item comes first.
        let sorted = items.enumerated().sorted { left, right in
            let result = order(left.element.name, right.element.name)
            return result != 0 ? result < 0 : left.offset < right.offset
        }.map(\.element)
        guard let first = sorted.first, let last = sorted.last else { return nil }
        switch mode {
        case .normal:
            return (sorted.first { begins($0.name) } ?? sorted.first { compare(to: $0.name) < 0 } ?? last).index
        case .next:
            return (sorted.first { compare(to: $0.name) < 0 } ?? last).index
        case .previous:
            return (sorted.last { compare(to: $0.name) > 0 } ?? first).index
        }
    }
}
