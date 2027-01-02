import Testing
import GraphiteCore
import GraphiteDialogs
import GraphiteNavigation

@Suite struct NavigationCustomizationTests {

    private let open: NavDialogLayout, save: NavDialogLayout

    init() throws {
        let tree = PickerTree()
        open = NavDialogLayout.getFile(NavGetFileDialog(browser: tree.browser()))
        save = NavDialogLayout.putFile(try NavPutFileDialog(browser: tree.browser(), options: NavDialogOptions(savedFileName: "Untitled"),
                                                            fileType: "TEXT", fileCreator: "ttxt"))
    }

    @Test func theAnchorIsWhereTheButtonsAre() throws {
        let action = try #require(open.item(NavDialogItem.actionButton))
        #expect(open.customizationAnchor == Point(v: action.bounds.top, h: 12))
        #expect(save.customizationAnchor.v > open.customizationAnchor.v)
    }

    @Test func aProgramThatAsksForNothingGetsNoArea() {
        var asked: [Rect] = []
        let area = open.negotiateCustomization(onScreenOfWidth: 1024, height: 768) { offered in
            asked.append(offered)
            return offered
        }
        let anchor = open.customizationAnchor
        #expect(area == nil)
        #expect(asked == [Rect(top: anchor.v, left: anchor.h, bottom: 0, right: 0)])
    }

    @Test func aRequestThatFitsIsAskedAboutOnceMore() {
        var asked: [Rect] = []
        let anchor = open.customizationAnchor
        let wanted = Rect(top: anchor.v, left: anchor.h, bottom: anchor.v + 60, right: anchor.h + 300)
        let area = open.negotiateCustomization(onScreenOfWidth: 1024, height: 768) { offered in
            asked.append(offered)
            return offered.bottom == 0 ? wanted : offered
        }
        #expect(area == wanted)
        #expect(asked == [Rect(top: anchor.v, left: anchor.h, bottom: 0, right: 0), wanted])
    }

    @Test func aRequestTooLargeIsCutToTheScreen() {
        let anchor = open.customizationAnchor
        let most = open.largestCustomization(onScreenOfWidth: 640, height: 480)
        #expect(most.width == 640 - 12 - 12 - 40)
        #expect(Int(most.height) == 480 - open.bounds.height - 8 - 40)
        var asked: [Rect] = []
        let area = open.negotiateCustomization(onScreenOfWidth: 640, height: 480) { offered in
            asked.append(offered)
            return offered.bottom == 0 ? Rect(top: anchor.v, left: anchor.h, bottom: anchor.v + 2000, right: anchor.h + 3000) : offered
        }
        let cut = Rect(top: anchor.v, left: anchor.h, bottom: anchor.v + most.height, right: anchor.h + most.width)
        #expect(area == cut)
        #expect(asked.count == 2 && asked.last == cut)
    }

    @Test func aProgramMayAskAgainForLess() {
        let anchor = open.customizationAnchor
        var rounds = 0
        let area = open.negotiateCustomization(onScreenOfWidth: 640, height: 480) { offered in
            rounds += 1
            // Too tall at first; when that is cut, it settles for a strip.
            if offered.bottom == 0 { return Rect(top: anchor.v, left: anchor.h, bottom: anchor.v + 2000, right: anchor.h + 400) }
            if offered.height != 40 { return Rect(top: anchor.v, left: anchor.h, bottom: anchor.v + 40, right: anchor.h + 400) }
            return offered
        }
        #expect(area == Rect(top: anchor.v, left: anchor.h, bottom: anchor.v + 40, right: anchor.h + 400))
        #expect(rounds == 3)
    }

    @Test func theAreaStartsAtTheAnchorWhateverTheProgramSays() {
        let anchor = open.customizationAnchor
        let fitted = open.customization(fitting: Rect(top: 0, left: 0, bottom: anchor.v + 50, right: anchor.h + 200),
                                        onScreenOfWidth: 1024, height: 768)
        #expect(fitted == Rect(top: anchor.v, left: anchor.h, bottom: anchor.v + 50, right: anchor.h + 200))
        // Nothing wide or nothing high is no area.
        #expect(open.customization(fitting: Rect(top: anchor.v, left: anchor.h, bottom: anchor.v + 50, right: anchor.h),
                                   onScreenOfWidth: 1024, height: 768).isEmpty)
        #expect(open.customization(fitting: Rect(top: anchor.v, left: anchor.h, bottom: anchor.v, right: anchor.h + 50),
                                   onScreenOfWidth: 1024, height: 768).isEmpty)
    }

    @Test func aProgramThatNeverSettlesIsStopped() {
        let anchor = open.customizationAnchor
        var rounds = 0
        let area = open.negotiateCustomization(onScreenOfWidth: 1024, height: 768) { _ in
            rounds += 1
            return Rect(top: anchor.v, left: anchor.h, bottom: anchor.v + 40 + Int16(rounds), right: anchor.h + 400)
        }
        #expect(rounds == 16)
        #expect(area == Rect(top: anchor.v, left: anchor.h, bottom: anchor.v + 56, right: anchor.h + 400))
    }

    @Test(arguments: [0, 1]) func theWindowMakesRoom(_ which: Int) throws {
        let layout = which == 0 ? open : save
        let anchor = layout.customizationAnchor
        let area = Rect(top: anchor.v, left: anchor.h, bottom: anchor.v + 60, right: anchor.h + 300)
        let made = layout.customized(with: area)
        #expect(made.items.count == layout.items.count)
        #expect(made.bounds.bottom == layout.bounds.bottom + 68 && made.bounds.right == layout.bounds.right)
        for (before, after) in zip(layout.items, made.items) {
            if before.bounds.isEmpty || before.bounds.top < anchor.v {
                #expect(after.bounds == before.bounds)
            } else {
                #expect(after.bounds == before.bounds.offsetBy(dh: 0, dv: 68))
                // Nothing of the dialog's is in the area.
                #expect(after.bounds.top >= area.bottom)
            }
        }
        let action = try #require(made.item(NavDialogItem.actionButton))
        #expect(action.bounds.bottom <= made.bounds.bottom)
    }

    @Test func aWideAreaWidensTheWindow() throws {
        let anchor = open.customizationAnchor
        let area = Rect(top: anchor.v, left: anchor.h, bottom: anchor.v + 40, right: anchor.h + 500)
        let made = open.customized(with: area)
        let wider = area.right + 12 - open.bounds.right
        #expect(wider > 0 && made.bounds.right == open.bounds.right + wider)
        let before = try #require(open.item(NavDialogItem.actionButton)), after = try #require(made.item(NavDialogItem.actionButton))
        #expect(after.bounds == before.bounds.offsetBy(dh: wider, dv: 48))
        #expect(after.bounds.right == made.bounds.right - 12)
        // The list stays where it was.
        #expect(made.item(NavDialogItem.fileList)?.bounds == open.item(NavDialogItem.fileList)?.bounds)
        #expect(open.customized(with: Rect(top: anchor.v, left: anchor.h, bottom: 0, right: 0)).bounds == open.bounds)
    }

    @Test func aProgramsItemsMoveToTheArea() {
        let list = DialogItemList(items: [
            DialogItem(bounds: Rect(top: 4, left: 0, bottom: 24, right: 120), kind: .checkBox, text: "Read only"),
            DialogItem(bounds: Rect(top: 30, left: 10, bottom: 46, right: 200), kind: .staticText, text: "Format:"),
        ])
        let moved = list.offsetBy(dh: 12, dv: 214)
        #expect(moved.items.map(\.bounds) == [Rect(top: 218, left: 12, bottom: 238, right: 132), Rect(top: 244, left: 22, bottom: 260, right: 212)])
        #expect(moved.items.map(\.kind) == [.checkBox, .staticText])
        #expect(moved.items[0].text == list.items[0].text)
    }
}
