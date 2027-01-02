// Where the menu bar's titles and an open menu are on a screen, and how
// they are drawn into a port. The layout is this library's own: the titles
// run from the bar's left with the theme's room around each, and a menu
// opens under its title. An item's icon is the host's to draw.

import GraphiteCore
import Graphite2D
import GraphiteAppearance
import GraphiteText

/// Where the menu bar and each of its titles are.
public struct MenuBarLayout: Equatable, Sendable {

    /// The bar: the top of the screen, as tall as asked.
    public let bounds: Rect

    /// Each title's rectangle in the bar, by menu ID.
    public let titles: [Int16: Rect]

    /// The room left of the first title.
    public static let leadingMargin: Int16 = 10

    /// Lays the titles out from the left, each as wide as its text and the
    /// theme's extra room for a title.
    public init(menuBar: MenuBar, screen: Rect, height: Int16, measuring: (_ text: PascalString) -> Int16) {
        bounds = Rect(top: screen.top, left: screen.left, bottom: screen.top &+ height, right: screen.right)
        let extra = Theme.menuTitleExtra(isSquished: false)
        var left = screen.left &+ Self.leadingMargin
        var titles: [Int16: Rect] = [:]
        for menu in menuBar.menus {
            let right = left &+ measuring(menu.title) &+ extra
            titles[menu.menuID] = Rect(top: bounds.top, left: left, bottom: bounds.bottom, right: right)
            left = right
        }
        self.titles = titles
    }

    /// The menu whose title a point is on.
    public func menuID(at point: Point) -> Int16? {
        titles.first { $0.value.contains(point) }?.key
    }
}

public extension Menu {

    /// How wide and tall the menu's definition makes it.
    func size(measuring: (_ text: PascalString) -> Int16) -> (width: Int16, height: Int16) {
        (definition.menuWidth(of: items, attributes: attributes, measuring: measuring), definition.menuHeight(of: items))
    }

    /// Where the menu opens from the bar: under its title, its left at the
    /// title's, moved left as far as it must to stay on the screen.
    func bounds(below title: Rect, on screen: Rect, measuring: (_ text: PascalString) -> Int16) -> Rect {
        let size = size(measuring: measuring)
        let left = max(screen.left, min(title.left, screen.right &- size.width))
        return Rect(top: title.bottom, left: left, bottom: title.bottom &+ size.height, right: left &+ size.width)
    }

    /// PopUpMenuSelect's placement: the upper-left corner of an item, from
    /// 1, at a point; an item the menu hasn't puts the menu's own corner
    /// there.
    func bounds(poppedUpAt point: Point, item: Int, measuring: (_ text: PascalString) -> Int16) -> Rect {
        let size = size(measuring: measuring)
        let above = items.indices.contains(item - 1) ? definition.menuHeight(of: Array(items.prefix(item - 1))) : 0
        let top = point.v &- above
        return Rect(top: top, left: point.h, bottom: top &+ size.height, right: point.h &+ size.width)
    }
}

public extension Menu {

    /// Where the menu opens as the submenu of an item of another: beside the
    /// other, its top at the item's. It goes to the left where there is no
    /// room on the right, and up as far as it must to stay on the screen.
    func bounds(asSubmenuOf item: Int, of parent: Menu, at parentBounds: Rect, on screen: Rect,
                measuring: (_ text: PascalString) -> Int16) -> Rect {
        let size = size(measuring: measuring)
        let row = parent.definition.itemRect(at: item, in: parentBounds, items: parent.items)
        var left = parentBounds.right
        if left &+ size.width > screen.right { left = max(screen.left, parentBounds.left &- size.width) }
        let top = max(screen.top, min(row.top, screen.bottom &- size.height))
        return Rect(top: top, left: left, bottom: top &+ size.height, right: left &+ size.width)
    }
}

/// Where an item's icon goes and how, for the host to draw it.
public struct MenuItemIconPlace: Equatable, Sendable {

    /// The item, from 0.
    public let item: Int

    /// The icon's rectangle, of the item's icon size.
    public let bounds: Rect

    /// False for an icon that is dimmed: its item is disabled, or it is.
    public let isEnabled: Bool

    /// Whether the item is hilited.
    public let isHilited: Bool

    public init(item: Int, bounds: Rect, isEnabled: Bool, isHilited: Bool) {
        self.item = item
        self.bounds = bounds
        self.isEnabled = isEnabled
        self.isHilited = isHilited
    }
}

/// Draws the menu bar and menus in the system font.
public struct MenuPainter {

    public let fonts: FontRegistry

    /// The fonts menus are drawn with unless others are given.
    public static let standardFonts = FontRegistry()

    private static let disabledColor = RGBColor(red: 0x7777, green: 0x7777, blue: 0x7777)

    /// The width of the mark's and the key's columns, and the margin.
    private static let columnWidth: Int16 = 16
    private static let margin: Int16 = 2

    public init(fonts: FontRegistry = MenuPainter.standardFonts) {
        self.fonts = fonts
    }

    /// How wide a text is in the system font, for layouts.
    public func width(of text: PascalString, in port: Port) -> Int16 {
        withSystemFont(port) { Int16(clamping: port.textWidth(macRoman: text.bytes, fonts: fonts)) }
    }

    /// The bar: white with a line under it, each title in its rectangle,
    /// the hilited menu's title in the theme's highlight.
    public func draw(_ menuBar: MenuBar, layout: MenuBarLayout, in port: Port) {
        withSystemFont(port) {
            fill(layout.bounds, .white, in: port)
            var line = layout.bounds
            line.top = line.bottom &- 1
            fill(line, .black, in: port)
            let extra = Theme.menuTitleExtra(isSquished: false)
            for menu in menuBar.menus {
                guard var title = layout.titles[menu.menuID] else { continue }
                title.bottom &-= 1
                let isHilited = menuBar.hilitedMenuID == menu.menuID
                if isHilited { paint(ThemeDrawing.menuItem(title, isSelected: true), in: port) }
                port.foreColor = isHilited ? .white : (menu.isEnabled ? .black : Self.disabledColor)
                port.move(to: Point(v: baseline(in: title, port: port), h: title.left &+ extra / 2))
                port.drawText(macRoman: menu.title.bytes, fonts: fonts)
            }
        }
    }

    /// An open menu in its bounds: white inside a black frame one pixel
    /// out, each item's mark, text and command key or submenu's triangle, separators as gray
    /// lines, disabled items gray, and one item hilited. `icon` draws an
    /// item's icon, between its mark and its text.
    public func draw(_ menu: Menu, bounds: Rect, hilitedItem: Int?, in port: Port,
                     icon: ((MenuItemIconPlace) -> Void)? = nil) {
        withSystemFont(port) {
            fill(bounds.insetBy(dh: -1, dv: -1), .black, in: port)
            fill(bounds, .white, in: port)
            let items = menu.items
            let hasMarks = !menu.attributes.contains(.excludesMarkColumn) && items.contains { $0.mark != .none }
            let iconLeft = bounds.left &+ Self.margin &+ (hasMarks ? Self.columnWidth : 0)
            let iconWidth = StandardMenuDefinition().iconColumnWidth(of: items)
            let textLeft = iconLeft &+ iconWidth
            for (index, item) in items.enumerated() {
                let row = menu.definition.itemRect(at: index, in: bounds, items: items)
                if item.isSeparator {
                    let middle = row.top &+ Int16(row.height / 2)
                    fill(Rect(top: middle, left: row.left, bottom: middle &+ 1, right: row.right), Self.disabledColor, in: port)
                    continue
                }
                let isEnabled = menu.isEnabled && item.isEnabled
                let isHilited = hilitedItem == index && isEnabled
                if isHilited { paint(ThemeDrawing.menuItem(row, isSelected: true), in: port) }
                port.foreColor = isHilited ? .white : (isEnabled ? .black : Self.disabledColor)
                let base = baseline(in: row, port: port)
                if hasMarks, item.mark != .none, let mark = UInt8(exactly: item.mark.rawValue) {
                    port.move(to: Point(v: base, h: bounds.left &+ Self.margin))
                    port.drawText(macRoman: [mark], fonts: fonts)
                }
                if let icon, item.hasIcon {
                    // In the middle of its column and its row.
                    let size = item.iconSize ?? Point(v: Self.columnWidth, h: Self.columnWidth)
                    let top = row.top &+ (Int16(clamping: row.height) &- size.v) / 2, left = iconLeft &+ (iconWidth &- size.h) / 2
                    icon(MenuItemIconPlace(item: index, bounds: Rect(top: top, left: left, bottom: top &+ size.v, right: left &+ size.h),
                                           isEnabled: isEnabled && item.isIconEnabled, isHilited: isHilited))
                }
                port.move(to: Point(v: base, h: textLeft))
                port.drawText(macRoman: item.text.bytes, fonts: fonts)
                if item.hasSubmenu {
                    // A triangle pointing right, in the key's place.
                    let middle = row.top &+ Int16(row.height / 2)
                    for column in Int16(0) ..< 5 {
                        let left = row.right &- Self.margin &- 8 &+ column
                        fill(Rect(top: middle &- 4 &+ column, left: left, bottom: middle &+ 5 &- column, right: left &+ 1), port.foreColor, in: port)
                    }
                } else if item.hasKeyEquivalent {
                    // The command key's sign is character 17 of the system font.
                    let keys: [UInt8] = [0x11, item.key]
                    let width = Int16(clamping: port.textWidth(macRoman: keys, fonts: fonts))
                    port.move(to: Point(v: base, h: row.right &- Self.margin &- width))
                    port.drawText(macRoman: keys, fonts: fonts)
                }
            }
        }
    }

    private func baseline(in row: Rect, port: Port) -> Int16 {
        let metrics = port.fontInfo(fonts: fonts)
        let ascent = Int(metrics.ascent), descent = Int(metrics.descent)
        return row.top &+ Int16(clamping: (row.height - ascent - descent) / 2 + ascent)
    }

    private func fill(_ rect: Rect, _ color: RGBColor, in port: Port) {
        paint([ThemeFill(rect, color)], in: port)
    }

    private func paint(_ fills: [ThemeFill], in port: Port) {
        let saved = port.foreColor
        for fill in fills {
            port.foreColor = fill.color
            port.draw(fill.region, pattern: .black, mode: .patCopy)
        }
        port.foreColor = saved
    }

    private func withSystemFont<Result>(_ port: Port, _ body: () -> Result) -> Result {
        let savedText = port.text, savedPen = port.pen, savedColor = port.foreColor
        defer {
            port.text = savedText
            port.pen = savedPen
            port.foreColor = savedColor
        }
        port.text = TextSettings(font: FontRegistry.systemFont, mode: .srcOr)
        return body()
    }
}
