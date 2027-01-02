// The customization area of a Navigation Services file dialog: the room a
// program asks for with kNavCBCustomize, for items of its own. The
// documentation gives the negotiation: the dialog offers a rectangle whose
// top left is the area's anchor, the program completes it, a request that
// would make the window too large for the screen is cut to the largest that
// fits, and the program is asked again until it leaves the rectangle as it
// is. Where the area goes in the window, and the room kept around it, are
// this package's own.

import GraphiteCore
import GraphiteDialogs

public extension NavDialogLayout {

    /// The room kept between the customization area and the buttons under
    /// it, and between the window and the screen's edges.
    private static var customizationGap: Int16 { 8 }
    private static var screenAllowance: Int16 { 40 }
    private static var customizationMargin: Int16 { 12 }

    /// The most rounds a program is asked in before its last answer stands.
    private static var customizationRounds: Int { 16 }

    /// Where a customization area starts, in the window's local
    /// coordinates: at the left margin, where the row of buttons is.
    var customizationAnchor: Point {
        Point(v: item(NavDialogItem.actionButton)?.bounds.top ?? bounds.bottom, h: Self.customizationMargin)
    }

    /// The largest customization area the window can hold and still fit a
    /// screen of a size.
    func largestCustomization(onScreenOfWidth width: Int, height: Int) -> (width: Int16, height: Int16) {
        let anchor = customizationAnchor
        let wide = width - Int(anchor.h) - Int(Self.customizationMargin) - Int(Self.screenAllowance)
        let high = height - bounds.height - Int(Self.customizationGap) - Int(Self.screenAllowance)
        return (Int16(clamping: max(wide, 0)), Int16(clamping: max(high, 0)))
    }

    /// The rectangle the dialog settles on for what a program asked for:
    /// from the anchor, as wide and high as asked if that fits the screen
    /// and as much as fits if not. Empty, with its bottom right at zero,
    /// for a request with no width or no height.
    func customization(fitting wanted: Rect, onScreenOfWidth width: Int, height: Int) -> Rect {
        let anchor = customizationAnchor, most = largestCustomization(onScreenOfWidth: width, height: height)
        let wide = min(Int(wanted.right) - Int(anchor.h), Int(most.width)), high = min(Int(wanted.bottom) - Int(anchor.v), Int(most.height))
        guard wide > 0, high > 0 else { return Rect(top: anchor.v, left: anchor.h, bottom: 0, right: 0) }
        return Rect(top: anchor.v, left: anchor.h, bottom: anchor.v + Int16(high), right: anchor.h + Int16(wide))
    }

    /// Asks a program for its customization area, as kNavCBCustomize does:
    /// with the anchor and nothing else at first, and again with what the
    /// dialog made of its answer, until the program leaves the rectangle as
    /// it is. Nil when it asks for no area.
    func negotiateCustomization(onScreenOfWidth width: Int, height: Int, ask: (Rect) -> Rect) -> Rect? {
        let anchor = customizationAnchor
        var offered = Rect(top: anchor.v, left: anchor.h, bottom: 0, right: 0)
        for _ in 0..<Self.customizationRounds {
            let wanted = ask(offered)
            if wanted == offered { break }
            offered = customization(fitting: wanted, onScreenOfWidth: width, height: height)
        }
        return offered.isEmpty ? nil : offered
    }

    /// The window with room for a customization area: the buttons at and
    /// under the anchor move down under the area, and the window grows
    /// taller, and wider if the area is wider than it, with the buttons at
    /// its right edge moving with that edge.
    func customized(with area: Rect) -> NavDialogLayout {
        guard !area.isEmpty else { return self }
        let anchor = customizationAnchor
        let down = Int16(clamping: area.height) + Self.customizationGap
        let wider = max(0, area.right + Self.customizationMargin - bounds.right)
        var layout = self
        layout.bounds.bottom += down
        layout.bounds.right += wider
        for index in layout.items.indices where !items[index].bounds.isEmpty && items[index].bounds.top >= anchor.v {
            let isAtRight = items[index].bounds.left > bounds.right / 2
            layout.items[index].bounds = items[index].bounds.offsetBy(dh: isAtRight ? wider : 0, dv: down)
        }
        return layout
    }
}

public extension DialogItemList {

    /// The list with every item moved, as a program's own items are from
    /// the coordinates of a customization area to the window's.
    func offsetBy(dh: Int16, dv: Int16) -> DialogItemList {
        var list = self
        for index in list.items.indices { list.items[index].bounds = list.items[index].bounds.offsetBy(dh: dh, dv: dv) }
        return list
    }
}
