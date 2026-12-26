// A search field as a control: a line of text the user types into, as in an
// edit text control, with a search icon at its left, which can have a menu,
// and a cancel icon at its right. The host does what the icons are for.

import GraphiteCore
import Graphite2D
import GraphiteAppearance
import GraphiteText

/// What a search field has beside its text.
public struct SearchField: Hashable, Sendable {

    /// kHISearchFieldAttributes…: the icons a field has.
    public struct Attributes: OptionSet, Hashable, Sendable {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }
        public static let cancel = Attributes(rawValue: 1 << 0)
        public static let searchIcon = Attributes(rawValue: 1 << 1)
    }

    public private(set) var attributes: Attributes

    /// Whether the search icon has a menu. Giving it one brings the icon;
    /// giving it none takes the icon away.
    public var hasMenu: Bool {
        didSet {
            if hasMenu { attributes.insert(.searchIcon) } else { attributes.remove(.searchIcon) }
        }
    }

    /// What the field shows while it is empty and without the focus.
    public var descriptiveText: String?

    public init(attributes: Attributes = [], hasMenu: Bool = false, descriptiveText: String? = nil) {
        self.attributes = hasMenu ? attributes.union(.searchIcon) : attributes
        self.hasMenu = hasMenu
        self.descriptiveText = descriptiveText
    }

    /// Sets some attributes and clears others. The icon stays while there is
    /// a menu.
    public mutating func change(set: Attributes, clear: Attributes) {
        attributes = attributes.union(set).subtracting(clear)
        if hasMenu { attributes.insert(.searchIcon) }
    }
}

public extension ControlPart {
    /// kControlSearchFieldCancelPart: a search field's cancel icon.
    static let searchFieldCancel = ControlPart(rawValue: 30)
    /// kControlSearchFieldMenuPart: a search field's search icon.
    static let searchFieldMenu = ControlPart(rawValue: 31)
}

public extension Control {

    /// The places of the icons across the field. Our choice.
    private static let cancelWidth = 18, searchWidth = 18, searchMenuWidth = 24

    /// Where a search field's search icon is, empty if it has none.
    var searchIconBounds: Rect {
        guard kind == .searchField, searchField.attributes.contains(.searchIcon) else { return .zero }
        let width = searchField.hasMenu ? Self.searchMenuWidth : Self.searchWidth
        return Rect(top: bounds.top, left: bounds.left, bottom: bounds.bottom,
                    right: Int16(clamping: min(Int(bounds.right), Int(bounds.left) + width)))
    }

    /// Where a search field's cancel icon is, empty if it has none.
    var searchCancelBounds: Rect {
        guard kind == .searchField, searchField.attributes.contains(.cancel) else { return .zero }
        // The search icon keeps its place in a field too narrow for both.
        let start = searchIconBounds.isEmpty ? Int(bounds.left) : Int(searchIconBounds.right)
        return Rect(top: bounds.top, left: Int16(clamping: max(start, Int(bounds.right) - Self.cancelWidth)),
                    bottom: bounds.bottom, right: bounds.right)
    }

    /// Where a search field's text is: between its icons.
    internal var searchTextBox: Rect {
        let search = searchIconBounds, cancel = searchCancelBounds
        return Rect(top: bounds.top, left: search.isEmpty ? bounds.left : search.right,
                    bottom: bounds.bottom, right: cancel.isEmpty ? bounds.right : cancel.left)
    }

    /// The part of a search field at a point.
    internal func searchFieldPart(at point: Point) -> ControlPart {
        guard bounds.contains(point) else { return .none }
        guard isEnabled else { return .disabled }
        if searchIconBounds.contains(point) { return .searchFieldMenu }
        return searchCancelBounds.contains(point) ? .searchFieldCancel : .editText
    }

    /// Whether the descriptive text is what shows now.
    internal var showsDescriptiveText: Bool {
        kind == .searchField && text.isEmpty && focusedPart == .none && searchField.descriptiveText?.isEmpty == false
    }

    internal func drawSearchField(in port: Port, fonts: FontRegistry) {
        let gray = RGBColor(red: 0x7777, green: 0x7777, blue: 0x7777)
        let state: ThemeDrawState = drawState == .pressed ? .active : drawState
        let color: RGBColor = state == .active ? .black : gray
        // The icons are on white, as the text is.
        port.paint(bounds, color: .white)
        drawEditText(in: port, fonts: fonts, frame: ThemeDrawing.piece(.editTextFrame, in: bounds, state: state),
                     textColor: showsDescriptiveText ? gray : color)
        drawIcon(searchField.hasMenu ? Self.searchMenuIcon : Self.searchIcon, in: searchIconBounds,
                 color: hilitedPart == .searchFieldMenu ? .black : gray, port: port)
        drawIcon(Self.cancelIcon, in: searchCancelBounds, color: hilitedPart == .searchFieldCancel ? .black : gray, port: port)
    }

    /// Draws an icon in the middle of its place, if there is room for it.
    private func drawIcon(_ rows: [String], in box: Rect, color: RGBColor, port: Port) {
        let width = rows.first?.count ?? 0
        guard Int(box.width) >= width, Int(box.height) >= rows.count else { return }
        port.paint(rows, at: Point(v: box.top &+ Int16((Int(box.height) - rows.count) / 2),
                                   h: box.left &+ Int16((Int(box.width) - width) / 2)), colors: ["#": color])
    }

    private static let searchIcon = [
        "..####....",
        ".#....#...",
        "#......#..",
        "#......#..",
        "#......#..",
        "#......#..",
        ".#....##..",
        "..######..",
        "......###.",
        ".......###",
        "........##",
    ]

    /// The same with an arrow that points down, for the menu.
    private static let searchMenuIcon = searchIcon.enumerated().map { row, pixels in
        pixels + ([4: ".#####", 5: "..###.", 6: "...#.."][row] ?? "......")
    }

    private static let cancelIcon = [
        "...#####...",
        "..#######..",
        ".#########.",
        "###.###.###",
        "####.#.####",
        "#####.#####",
        "####.#.####",
        "###.###.###",
        ".#########.",
        "..#######..",
        "...#####...",
    ]
}
