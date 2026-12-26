// The parts of a toolbar that don't depend on how it is drawn: what an item's
// attributes are in each of the windows that share the toolbar, and the ways
// a toolbar shows its items.

/// What a toolbar item is and does, by HIToolbar.h's bits.
public struct ToolbarItemAttributes: OptionSet, Hashable, Sendable {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }

    /// The toolbar can have more than one such item.
    public static let allowsDuplicates = Self(rawValue: 1 << 0)
    /// The user can move the item, but not remove it.
    public static let cannotBeRemoved = Self(rawValue: 1 << 1)
    /// The item stays at the left.
    public static let anchoredLeft = Self(rawValue: 1 << 2)
    /// The item divides the others.
    public static let isSeparator = Self(rawValue: 1 << 3)
    /// The item's command goes to the user focus, not to the window.
    public static let sendsCommandToUserFocus = Self(rawValue: 1 << 4)
    /// A click on the label does nothing.
    public static let labelDisabled = Self(rawValue: 1 << 5)
    public static let disabled = Self(rawValue: 1 << 6)
    /// The item is drawn as the one chosen.
    public static let selected = Self(rawValue: 1 << 7)

    public static let all = Self(rawValue: 0xFF)
    /// Those that can change once the item is made.
    public static let mutable: Self = [.cannotBeRemoved, .anchoredLeft, .labelDisabled, .disabled, .selected]
}

/// An item's attributes, some of which can be others in some windows. A window
/// is known by any number that is its own.
public struct ToolbarItemState: Equatable, Sendable {

    private struct Override: Equatable, Sendable {
        /// Which attributes the window has its own of.
        var mask: ToolbarItemAttributes = []
        var values: ToolbarItemAttributes = []
    }

    /// The attributes in every window that has none of its own.
    public private(set) var attributes: ToolbarItemAttributes
    private var overrides: [UInt: Override] = [:]

    public init(attributes: ToolbarItemAttributes = []) { self.attributes = attributes }

    /// The attributes in a window.
    public func attributes(in window: UInt) -> ToolbarItemAttributes {
        guard let own = overrides[window] else { return attributes }
        return attributes.subtracting(own.mask).union(own.values)
    }

    /// Which attributes a window has its own of.
    public func overridden(in window: UInt) -> ToolbarItemAttributes { overrides[window]?.mask ?? [] }

    /// Sets some attributes and clears others for every window with none of its
    /// own. One that is in both is cleared. Nothing changes, and the result is
    /// false, if one of them can't change.
    @discardableResult
    public mutating func change(set: ToolbarItemAttributes, clear: ToolbarItemAttributes) -> Bool {
        guard set.union(clear).isSubset(of: .mutable) else { return false }
        attributes = attributes.union(set).subtracting(clear)
        return true
    }

    /// The same for one window, which keeps those changed as its own until they
    /// are among the inherited.
    @discardableResult
    public mutating func change(set: ToolbarItemAttributes, clear: ToolbarItemAttributes, inherit: ToolbarItemAttributes,
                                in window: UInt) -> Bool {
        guard set.union(clear).union(inherit).isSubset(of: .mutable) else { return false }
        var own = overrides[window] ?? Override()
        own.mask = own.mask.union(set).union(clear).subtracting(inherit)
        own.values = own.values.union(set).subtracting(clear).intersection(own.mask)
        overrides[window] = own.mask.isEmpty ? nil : own
        return true
    }

    /// Forgets a window that is gone.
    public mutating func forget(window: UInt) { overrides[window] = nil }
}

/// How a toolbar shows its items.
public struct ToolbarDisplay: Hashable, Sendable {

    public enum Mode: UInt32, Sendable {
        /// Shown as `iconAndLabel`.
        case standard = 0
        case iconAndLabel = 1
        case iconOnly = 2
        case labelOnly = 3
    }

    public enum Size: UInt32, Sendable {
        /// Shown as `normal`.
        case standard = 0
        case normal = 1
        case small = 2
    }

    public var mode: Mode
    public var size: Size

    public init(mode: Mode = .standard, size: Size = .standard) {
        self.mode = mode
        self.size = size
    }

    /// The displays from the largest to the smallest.
    private static let bySize: [ToolbarDisplay] = [Mode.iconAndLabel, .iconOnly, .labelOnly].flatMap { mode in
        [Size.normal, .small].map { ToolbarDisplay(mode: mode, size: $0) }
    }

    private func moved(by steps: Int) -> ToolbarDisplay {
        let shown = ToolbarDisplay(mode: mode == .standard ? .iconAndLabel : mode, size: size == .standard ? .normal : size)
        let all = Self.bySize
        guard let index = all.firstIndex(of: shown) else { return self }
        return all[(index + steps + all.count) % all.count]
    }

    /// The next smaller display; the largest after the smallest.
    public var smaller: ToolbarDisplay { moved(by: 1) }
    /// The next larger display; the smallest after the largest.
    public var larger: ToolbarDisplay { moved(by: -1) }
}
