import Testing
import GraphiteCore
import GraphiteDialogs
import GraphiteNavigation

@Suite struct NavigationPreviewTests {

    private let open: NavDialogLayout

    init() {
        open = NavDialogLayout.getFile(NavGetFileDialog(browser: PickerTree().browser()))
    }

    @Test func aPreviewNeedsTheOptionAndAFunction() {
        #expect(NavDialogLayout.showsPreview(.allowPreviews, hasPreviewFunction: true))
        #expect(!NavDialogLayout.showsPreview(.allowPreviews, hasPreviewFunction: false))
        #expect(!NavDialogLayout.showsPreview([], hasPreviewFunction: true))
        // Previews are allowed by default.
        #expect(NavDialogLayout.showsPreview(NavDialogOptions().flags, hasPreviewFunction: true))
    }

    @Test func theAreaIsBesideTheList() throws {
        let list = try #require(open.item(NavDialogItem.fileList)).bounds
        let area = try #require(open.previewArea)
        #expect(area.left == list.right + 12 && area.top == list.top)
        #expect(area.width == 145 && area.height >= 118 && area.bottom >= list.bottom)
    }

    @Test func theWindowMakesRoom() throws {
        let area = try #require(open.previewArea)
        let made = open.withPreviewArea()
        #expect(made.previewArea == area)
        #expect(made.bounds.right == area.right + 12 && made.bounds.bottom >= area.bottom)
        #expect(made.items.count == open.items.count)
        // The list and what is left of it stay; the buttons at the right follow the edge.
        #expect(made.item(NavDialogItem.fileList)?.bounds == open.item(NavDialogItem.fileList)?.bounds)
        #expect(made.item(NavDialogItem.pathPopUp)?.bounds == open.item(NavDialogItem.pathPopUp)?.bounds)
        let before = try #require(open.item(NavDialogItem.actionButton)).bounds
        let after = try #require(made.item(NavDialogItem.actionButton)).bounds
        #expect(after.right - made.bounds.right == before.right - open.bounds.right)
        // Nothing of the dialog's own is in the area.
        for item in made.items where !item.bounds.isEmpty {
            #expect(item.bounds.right <= area.left || item.bounds.top >= area.bottom || item.bounds.bottom <= area.top)
        }
        // Making room twice makes it once.
        #expect(made.withPreviewArea().bounds == made.bounds)
    }

    @Test func aCustomizationAreaGoesUnderAPreview() throws {
        let made = open.withPreviewArea()
        let anchor = made.customizationAnchor, preview = try #require(made.previewArea)
        #expect(anchor.v >= preview.bottom)
        let custom = made.customized(with: Rect(top: anchor.v, left: anchor.h, bottom: anchor.v + 40, right: anchor.h + 400))
        #expect(custom.previewArea == preview)
    }
}
