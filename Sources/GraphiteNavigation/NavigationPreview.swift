// The preview area of a Navigation Services dialog that opens files: the
// part of the window a program's preview function draws in when a file is
// selected. The documentation gives the area's least size, 145 by 118, and
// that it is there when the options allow previews. Where it goes in the
// window, beside the list, is this package's own.

import GraphiteCore
import GraphiteDialogs

public extension NavDialogLayout {

    /// The least a preview area is: 145 wide and 118 high.
    static var minimumPreviewSize: (width: Int16, height: Int16) { (145, 118) }

    /// The room between the list and the preview area, and between the
    /// area and the window's edge.
    private static var previewGap: Int16 { 12 }

    /// Whether a dialog has a preview area: its options allow previews, and
    /// there is something to draw one, a preview function of the program's.
    static func showsPreview(_ flags: NavDialogOptionFlags, hasPreviewFunction: Bool) -> Bool {
        hasPreviewFunction && flags.contains(.allowPreviews)
    }

    /// Where the preview area goes, in the window's local coordinates:
    /// right of the list and as high as it, and no smaller than the least
    /// size. Nil for a window with no list.
    var previewArea: Rect? {
        guard let list = item(NavDialogItem.fileList)?.bounds, !list.isEmpty else { return nil }
        let least = Self.minimumPreviewSize
        let left = list.right + Self.previewGap
        return Rect(top: list.top, left: left, bottom: max(list.bottom, list.top + least.height), right: left + least.width)
    }

    /// The window with room for the preview area: wider by the area and the
    /// room before it, with the buttons at its right edge moved to the new
    /// edge, and taller if the area is higher than what was under the
    /// list's top. A window with no list is as it was.
    func withPreviewArea() -> NavDialogLayout {
        guard let area = previewArea, let list = item(NavDialogItem.fileList)?.bounds else { return self }
        let wider = max(0, area.right + Self.previewGap - bounds.right)
        let taller = max(0, area.bottom - list.bottom)
        var layout = self
        layout.bounds.right += wider
        layout.bounds.bottom += taller
        for index in layout.items.indices where !items[index].bounds.isEmpty {
            let isButtonAtRight = items[index].kind == .button && items[index].bounds.left > bounds.right / 2
            let isUnderList = items[index].bounds.top >= list.bottom
            layout.items[index].bounds = items[index].bounds.offsetBy(dh: isButtonAtRight ? wider : 0, dv: isUnderList ? taller : 0)
        }
        return layout
    }
}
