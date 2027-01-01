import Testing
import GraphiteCore
import GraphiteDialogs
import GraphiteNavigation

@Suite struct NavigationLayoutTests {

    /// Every item that takes room is inside the window, and no two buttons overlap.
    private func checkFits(_ layout: NavDialogLayout) {
        for item in layout.items where item.bounds.height > 0 {
            #expect(item.bounds.top >= 0 && item.bounds.left >= 0)
            #expect(item.bounds.bottom <= layout.bounds.bottom && item.bounds.right <= layout.bounds.right)
        }
        let buttons = layout.items.filter { $0.kind == .button }.map(\.bounds)
        for (index, one) in buttons.enumerated() {
            for other in buttons[(index + 1)...] {
                #expect(one.right <= other.left || other.right <= one.left || one.bottom <= other.top || other.bottom <= one.top)
            }
        }
    }

    @Test func laysOutAnOpenDialog() throws {
        let tree = PickerTree()
        let layout = NavDialogLayout.getFile(NavGetFileDialog(browser: tree.browser()))
        #expect(layout.title == "Open")
        #expect(layout.items.count == 5)
        #expect(layout.item(NavDialogItem.actionButton)?.text == "Open")
        #expect(layout.item(NavDialogItem.cancelButton)?.text == "Cancel")
        #expect(layout.item(NavDialogItem.fileList)?.kind == .userItem)
        #expect(layout.item(NavDialogItem.pathPopUp)?.kind == .userItem)
        #expect(layout.item(NavDialogItem.message)?.bounds.height == 0)
        #expect(layout.visibleRows == 10)
        checkFits(layout)
        // The items make an item list the Dialog Manager can read back.
        let read = try DialogItemList(bytes: layout.itemList.bytes)
        #expect(read.items.map(\.bounds) == layout.items.map(\.bounds))
        #expect(read.items.map(\.kind) == layout.items.map(\.kind))
    }

    @Test func followsTheOptions() {
        let tree = PickerTree()
        var options = NavDialogOptions(clientName: "Editor", actionButtonLabel: "Import", cancelButtonLabel: "Never Mind",
                                       message: "Pick a picture.")
        let plain = NavDialogLayout.getFile(NavGetFileDialog(browser: tree.browser()))
        let layout = NavDialogLayout.getFile(NavGetFileDialog(browser: tree.browser(), options: options))
        #expect(layout.title == "Open: Editor")
        #expect(layout.item(NavDialogItem.actionButton)?.text == "Import")
        #expect(layout.item(NavDialogItem.cancelButton)?.text == "Never Mind")
        #expect(layout.item(NavDialogItem.message)?.text == "Pick a picture.")
        // The banner is under the list and pushes the buttons down.
        let banner = layout.item(NavDialogItem.message)!.bounds, list = layout.item(NavDialogItem.fileList)!.bounds
        #expect(banner.height == 16 && banner.top >= list.bottom)
        #expect(layout.bounds.bottom > plain.bounds.bottom)
        checkFits(layout)
        options.windowTitle = "Import a Picture"
        #expect(NavDialogLayout.getFile(NavGetFileDialog(browser: tree.browser(), options: options)).title == "Import a Picture")
    }

    @Test func laysOutASaveDialog() throws {
        let tree = PickerTree()
        let dialog = try NavPutFileDialog(browser: tree.browser(), options: NavDialogOptions(savedFileName: "Untitled"),
                                          fileType: "TEXT", fileCreator: "ttxt")
        let layout = NavDialogLayout.putFile(dialog)
        #expect(layout.title == "Save")
        #expect(layout.items.count == 8)
        #expect(layout.item(NavDialogItem.actionButton)?.text == "Save")
        #expect(layout.item(NavDialogItem.newFolderButton)?.text == "New Folder")
        #expect(layout.item(NavDialogItem.fileNameLabel)?.kind == .staticText)
        #expect(layout.item(NavDialogItem.fileName)?.kind == .editText)
        #expect(layout.item(NavDialogItem.fileName)?.text == "Untitled")
        #expect(layout.item(NavDialogItem.fileName)!.bounds.top >= layout.item(NavDialogItem.fileList)!.bounds.bottom)
        checkFits(layout)
    }

    @Test func laysOutAFolderChooser() {
        let tree = PickerTree()
        let layout = NavDialogLayout.chooseFolder(NavChooseFolderDialog(browser: tree.browser()))
        #expect(layout.title == "Choose a Folder")
        #expect(layout.items.count == 6)
        #expect(layout.item(NavDialogItem.actionButton)?.text == "Choose")
        #expect(layout.item(NavDialogItem.openButton)?.text == "Open")
        checkFits(layout)
    }

    @Test func laysOutTheOtherChoosers() {
        let tree = PickerTree()
        let object = NavDialogLayout.chooseObject(NavChooseObjectDialog(browser: tree.browser()))
        #expect(object.title == "Choose an Object")
        #expect(object.items.count == 6)
        #expect(object.item(NavDialogItem.openButton)?.text == "Open")
        checkFits(object)
        var options = NavDialogOptions()
        options.clientName = "Repair"
        let volume = NavDialogLayout.chooseVolume(NavChooseVolumeDialog(browser: tree.browser(), options: options))
        #expect(volume.title == "Choose a Volume: Repair")
        #expect(volume.items.count == 5)
        #expect(volume.item(NavDialogItem.actionButton)?.text == "Choose")
        checkFits(volume)
        let folder = NavDialogLayout.newFolder(NavNewFolderDialog(browser: tree.browser()))
        #expect(folder.title == "New Folder")
        #expect(folder.item(NavDialogItem.actionButton)?.text == "Create")
        #expect(folder.item(NavDialogItem.fileName)?.kind == .editText)
        #expect(folder.item(NavDialogItem.fileName)?.text == "untitled folder")
        checkFits(folder)
    }

    @Test func laysOutTheNewFolderBox() {
        let layout = NavDialogLayout.newFolderName()
        #expect(layout.items.count == 4)
        #expect(layout.item(NavNewFolderItem.createButton)?.text == "Create")
        #expect(layout.item(NavNewFolderItem.cancelButton)?.text == "Cancel")
        #expect(layout.item(NavNewFolderItem.nameLabel)?.kind == .staticText)
        #expect(layout.item(NavNewFolderItem.name)?.kind == .editText)
        #expect(layout.item(NavNewFolderItem.name)?.text == "untitled folder")
        #expect(NavDialogLayout.newFolderName(suggested: "Drafts").item(NavNewFolderItem.name)?.text == "Drafts")
        checkFits(layout)
    }

    @Test func keepsTextAnItemCanHold() {
        let tree = PickerTree()
        let options = NavDialogOptions(actionButtonLabel: "Öffnen 開")
        let layout = NavDialogLayout.getFile(NavGetFileDialog(browser: tree.browser(), options: options))
        #expect(layout.item(NavDialogItem.actionButton)?.text.string == "Öffnen ?")
    }
}
