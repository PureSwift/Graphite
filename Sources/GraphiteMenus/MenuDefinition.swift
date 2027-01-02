// Menu definitions, the MDEFs, as Swift sees them: the sizes of a menu
// — how tall the bar is, how tall an item, how wide the columns of marks,
// icons and keys — and where an item sits, so the host can draw them. The
// standard definition is the classic's look. Drawing is the host's; the
// definition answers mSizeMsg's and mChooseMsg's questions.

import GraphiteCore

/// A menu definition procedure: the shape of a menu and its items, as the
/// Menu Manager asked and the host draws. mSizeMsg's width and height are
/// its sizes; mChooseMsg's geometry is where an item is and which a point
/// is on.
public protocol MenuDefinition: Sendable {

    /// How tall the menu bar is.
    var menuBarHeight: Int16 { get }

    /// How tall one item is.
    var itemHeight: Int16 { get }

    /// mSizeMsg's height: a menu of so many items.
    func menuHeight(itemCount: Int) -> Int16

    /// mSizeMsg's width: room for the item texts, measured by `measuring`,
    /// and a column each for the marks, icons and keyboard equivalents that
    /// are there. `attributes` says what the menu does without: one that
    /// excludes the mark column keeps none for it.
    func menuWidth(of items: [MenuItem], attributes: MenuAttributes,
                   measuring: (_ text: PascalString) -> Int16) -> Int16

    /// The rectangle an item occupies in a menu's bounds.
    func itemRect(at index: Int, in bounds: Rect) -> Rect

    /// mChooseMsg: the item a point of the menu is on, nil for none.
    func hitTest(_ point: Point, in bounds: Rect, itemCount: Int) -> Int?

    /// How tall an item is; a definition's items are all `itemHeight` unless
    /// it says otherwise.
    func height(of item: MenuItem) -> Int16
}

extension MenuDefinition {

    public func height(of item: MenuItem) -> Int16 { itemHeight }

    /// mSizeMsg's height for a menu's own items.
    public func menuHeight(of items: [MenuItem]) -> Int16 {
        Int16(clamping: items.reduce(0) { $0 + Int(height(of: $1)) })
    }

    /// The rectangle one of a menu's items occupies in its bounds.
    public func itemRect(at index: Int, in bounds: Rect, items: [MenuItem]) -> Rect {
        let top = bounds.top &+ menuHeight(of: Array(items.prefix(index)))
        let height = items.indices.contains(index) ? height(of: items[index]) : itemHeight
        return Rect(top: top, left: bounds.left, bottom: top &+ height, right: bounds.right)
    }

    /// mChooseMsg: which of a menu's items a point is on, nil for none.
    public func hitTest(_ point: Point, in bounds: Rect, items: [MenuItem]) -> Int? {
        guard bounds.contains(point) else { return nil }
        return items.indices.first { itemRect(at: $0, in: bounds, items: items).contains(point) }
    }
}

/// The standard menu definition, the classic's look: a bar 20 pixels tall,
/// items 16, separators 6, and a column each for the icon, the mark and the key
/// equivalent or submenu's triangle that the menu's items use, two pixels of margin around.
public struct StandardMenuDefinition: MenuDefinition {

    /// The height of a mark's, an icon's or a key's column.
    private static let columnWidth: Int16 = 16

    /// The margin around a menu.
    private static let margin: Int16 = 2

    public init() {}

    public var menuBarHeight: Int16 { 20 }

    public var itemHeight: Int16 { 16 }

    /// A separator is shorter, as Mac OS 9.2.2 measured a menu with one, and
    /// an item is tall enough for its icon.
    public func height(of item: MenuItem) -> Int16 {
        item.isSeparator ? 6 : max(itemHeight, item.iconSize?.v ?? 0)
    }

    /// How wide the column of icons is: as wide as the widest, and none for a
    /// menu with no icons.
    public func iconColumnWidth(of items: [MenuItem]) -> Int16 {
        items.filter(\.hasIcon).map { max(Self.columnWidth, $0.iconSize?.h ?? 0) }.max() ?? 0
    }

    public func menuHeight(itemCount: Int) -> Int16 {
        Int16(clamping: itemCount) * itemHeight
    }

    public func menuWidth(of items: [MenuItem], attributes: MenuAttributes,
                         measuring: (_ text: PascalString) -> Int16) -> Int16 {
        var width = Self.margin
        width &+= iconColumnWidth(of: items)
        if !attributes.contains(.excludesMarkColumn), items.contains(where: { $0.mark != .none }) {
            width += Self.columnWidth
        }
        let text = items.map { measuring($0.text) }.max() ?? 0
        width += text
        if items.contains(where: { $0.hasKeyEquivalent || $0.hasSubmenu }) { width += Self.columnWidth }
        width += Self.margin
        return width
    }

    public func itemRect(at index: Int, in bounds: Rect) -> Rect {
        let top = bounds.top + Int16(clamping: index) * itemHeight
        return Rect(top: top, left: bounds.left, bottom: top + itemHeight, right: bounds.right)
    }

    public func hitTest(_ point: Point, in bounds: Rect, itemCount: Int) -> Int? {
        guard bounds.contains(point) else { return nil }
        let index = (Int(point.v) - Int(bounds.top)) / Int(itemHeight)
        guard index >= 0, index < itemCount else { return nil }
        return index
    }
}
