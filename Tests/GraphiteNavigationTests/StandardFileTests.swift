import Testing
import GraphiteCore
import GraphiteFiles
import GraphiteDialogs
import GraphiteNavigation

@Suite struct StandardFileTests {

    // MARK: StandardGetFile

    @Test func opensAFile() throws {
        let tree = PickerTree()
        var dialog = try StandardGetFileDialog(browser: tree.browser(), types: ["TEXT"])
        #expect(dialog.browser.names == ["Drafts", "Letter"])
        #expect(!dialog.isDefaultButtonEnabled)
        #expect(try dialog.open() == .idle)

        try dialog.browser.select(dialog.browser.index("Letter"))
        #expect(dialog.isDefaultButtonEnabled)
        let documents = try #require(tree.fileSystem.directoryID(ofFolder: tree.path("Documents")))
        let reply = StandardFileReply(isGood: true, type: "TEXT", file: FileSpec(volume: -100, parent: documents, name: "Letter"))
        #expect(try dialog.open() == .finished(reply))
        #expect(dialog.isFinished)
        #expect(dialog.reply?.isFolder == false)
        // The first answer stands.
        #expect(dialog.cancel() == .finished(reply))
    }

    @Test func opensFoldersOnTheWay() throws {
        let tree = PickerTree()
        var dialog = try StandardGetFileDialog(browser: tree.browser())
        #expect(try dialog.doubleClick(dialog.browser.index("Drafts")) == .navigated)
        #expect(dialog.browser.names == ["Old"])
        #expect(!dialog.isDefaultButtonEnabled)
        guard case .finished(let reply) = try dialog.doubleClick(0) else {
            Issue.record("not finished")
            return
        }
        #expect(reply.isGood)
        #expect(reply.file.name == "Old")
        #expect(tree.fileSystem.path(of: reply.file) == tree.path("Documents/Drafts/Old"))
    }

    @Test func cancels() throws {
        let tree = PickerTree()
        var dialog = try StandardGetFileDialog(browser: tree.browser())
        try dialog.browser.select(1)
        #expect(dialog.cancel() == .finished(.canceled))
        #expect(dialog.reply?.isGood == false)
        #expect(try dialog.open() == .finished(.canceled))
        #expect(LegacyStandardFileReply(.canceled) == LegacyStandardFileReply(isGood: false))
    }

    @Test func takesAtMostFourTypes() {
        let tree = PickerTree()
        #expect(throws: MacError.parameter) {
            try StandardGetFileDialog(browser: tree.browser(), types: ["TEXT", "PICT", "APPL", "MooV", "snd "])
        }
    }

    @Test func actsOnItemsAndPseudoItems() throws {
        let tree = PickerTree()
        var dialog = try StandardGetFileDialog(browser: tree.browser(floppy: true))
        #expect(try dialog.hit(StandardFileItem.fileListUser) == .idle)
        #expect(try dialog.hit(StandardFileItem.ejectButton) == .idle)
        #expect(try dialog.hit(StandardFileHook.goToParent) == .navigated)
        #expect(dialog.browser.location == .folder(tree.path))
        #expect(try dialog.hit(StandardFileHook.goToNextDrive) == .navigated)
        #expect(dialog.browser.currentVolume == tree.floppy)
        #expect(try dialog.hit(StandardFileItem.ejectButton) == .navigated)
        #expect(dialog.browser.volumes == [tree.volume])
        #expect(try dialog.hit(StandardFileItem.desktopButton) == .navigated)
        #expect(dialog.browser.location == .desktop)
        #expect(try dialog.hit(StandardFileItem.desktopButton) == .idle)

        try dialog.browser.select(0)
        #expect(try dialog.hit(StandardFileHook.openFolder) == .navigated)
        #expect(dialog.browser.location == .folder(tree.path))
        tree.file("Added", type: "TEXT")
        #expect(try dialog.hit(StandardFileHook.rebuildList) == .navigated)
        #expect(dialog.browser.names.contains("Added"))
        #expect(try dialog.hit(StandardFileItem.cancelButton) == .finished(.canceled))
    }

    @Test func asksTheHookFirst() throws {
        let tree = PickerTree()
        // A custom dialog whose thirteenth item goes to the desktop, and
        // whose Cancel does nothing.
        var dialog = try StandardGetFileDialog(browser: tree.browser(), dialogHook: { item, _ in
            switch item {
            case 13: StandardFileHook.goToDesktop
            case StandardFileItem.cancelButton: StandardFileHook.nullEvent
            default: item
            }
        })
        #expect(try dialog.hit(13) == .navigated)
        #expect(dialog.browser.location == .desktop)
        #expect(try dialog.hit(StandardFileItem.cancelButton) == .idle)
        #expect(!dialog.isFinished)
    }

    @Test func choosesAFolderForACustomDialog() throws {
        let tree = PickerTree()
        var dialog = try StandardGetFileDialog(browser: tree.browser())
        #expect(throws: MacError.parameter) { try dialog.chooseSelection() }
        try dialog.browser.select(dialog.browser.index("Drafts"))
        guard case .finished(let reply) = try dialog.chooseSelection() else {
            Issue.record("not finished")
            return
        }
        #expect(reply.isFolder && !reply.isVolume)
        #expect(reply.file.name == "Drafts")

        dialog = try StandardGetFileDialog(browser: tree.browser())
        dialog.browser.goToDesktop()
        try dialog.browser.select(0)
        #expect(try dialog.chooseSelection() == .finished(StandardFileReply(
            isGood: true, file: FileSpec(volume: -100, parent: .rootParent, name: "Test HD"), isVolume: true
        )))
    }

    // MARK: StandardPutFile

    @Test func savesANewFile() throws {
        let tree = PickerTree()
        var dialog = try StandardPutFileDialog(browser: tree.browser(), defaultName: "Untitled")
        // Files show dimmed.
        #expect(dialog.browser.entries.map(\.isEnabled) == [true, false, false, false])
        #expect(dialog.fileName == "Untitled")
        #expect(dialog.defaultButtonTitle == "Save")
        #expect(dialog.isDefaultButtonEnabled)

        let documents = try #require(tree.fileSystem.directoryID(ofFolder: tree.path("Documents")))
        let reply = StandardFileReply(isGood: true, file: FileSpec(volume: -100, parent: documents, name: "Untitled"))
        #expect(try dialog.save() == .finished(reply))
        #expect(dialog.reply?.isReplacing == false)
        #expect(LegacyStandardFileReply(reply, workingDirectory: -32000)
            == LegacyStandardFileReply(isGood: true, volume: -32000, name: "Untitled"))
    }

    @Test func keepsTheNameToThirtyOneCharacters() throws {
        let tree = PickerTree()
        var dialog = try StandardPutFileDialog(browser: tree.browser())
        #expect(!dialog.isDefaultButtonEnabled)
        #expect(try dialog.save() == .idle)
        try dialog.setFileName(String(repeating: "x", count: 31))
        #expect(dialog.isDefaultButtonEnabled)
        #expect(throws: MacError.badName) { try dialog.setFileName(String(repeating: "x", count: 32)) }
        #expect(throws: MacError.badName) { try dialog.setFileName("a:b") }
        #expect(dialog.fileName.count == 31)
        try dialog.setFileName("")
        #expect(!dialog.isDefaultButtonEnabled)
        #expect(throws: MacError.badName) {
            try StandardPutFileDialog(browser: tree.browser(), defaultName: String(repeating: "x", count: 40))
        }
    }

    @Test func asksBeforeReplacing() throws {
        let tree = PickerTree()
        var dialog = try StandardPutFileDialog(browser: tree.browser())
        #expect(throws: MacError.parameter) { try dialog.confirmReplace(true) }
        try dialog.setFileName("letter")
        let documents = try #require(tree.fileSystem.directoryID(ofFolder: tree.path("Documents")))
        let existing = FileSpec(volume: -100, parent: documents, name: "Letter")
        #expect(try dialog.save() == .confirmReplace(existing))
        #expect(dialog.pendingReplacement == existing)
        #expect(dialog.replacePrompt == "Replace existing “Letter” ?")
        #expect(!dialog.isDefaultButtonEnabled)

        // Cancel goes back to the dialog.
        #expect(try dialog.confirmReplace(false) == .idle)
        #expect(!dialog.isFinished)
        #expect(dialog.pendingReplacement == nil)

        #expect(try dialog.save() == .confirmReplace(existing))
        #expect(try dialog.confirmReplace(true) == .finished(StandardFileReply(isGood: true, isReplacing: true, file: existing)))
        #expect(dialog.reply?.isReplacing == true)
    }

    @Test func opensAFolderInsteadOfSaving() throws {
        let tree = PickerTree()
        var dialog = try StandardPutFileDialog(browser: tree.browser(), defaultName: "Untitled")
        try dialog.browser.select(0)
        #expect(dialog.defaultButtonTitle == "Open")
        #expect(try dialog.save() == .navigated)
        #expect(dialog.browser.location == .folder(tree.path("Documents/Drafts")))
        #expect(dialog.defaultButtonTitle == "Save")

        // A folder's name typed in opens it too.
        try dialog.browser.goToParent()
        try dialog.setFileName("drafts")
        #expect(dialog.browser.selection.isEmpty)
        #expect(try dialog.save() == .navigated)
        #expect(dialog.browser.location == .folder(tree.path("Documents/Drafts")))

        #expect(try dialog.newFolder(named: "Older") == .navigated)
        try dialog.setFileName("Report")
        guard case .finished(let reply) = try dialog.hit(StandardFileItem.openButton) else {
            Issue.record("not finished")
            return
        }
        #expect(tree.fileSystem.path(of: reply.file) == tree.path("Documents/Drafts/Older/Report"))
    }

    @Test func cancelsASave() throws {
        let tree = PickerTree()
        var dialog = try StandardPutFileDialog(browser: tree.browser(), defaultName: "Letter")
        _ = try dialog.save()
        #expect(try dialog.hit(StandardFileItem.cancelButton) == .finished(.canceled))
        #expect(dialog.pendingReplacement == nil)
        #expect(try dialog.save() == .finished(.canceled))
    }

    // MARK: Layout

    @Test func laysOutTheDialogs() throws {
        let get = StandardFileLayout.getFile
        #expect(get.dialogID == -6042)
        #expect(get.items.count == 9)
        #expect(get.item(StandardFileItem.openButton)?.text == "Open")
        #expect(get.item(StandardFileItem.fileListUser)?.kind == .userItem)
        #expect(get.item(StandardFileItem.fileNameTextEdit) == nil)
        for item in get.items { #expect(item.bounds == .zero || get.bounds.contains(item.bounds)) }

        let put = StandardFileLayout.putFile(fileName: "Untitled")
        #expect(put.dialogID == -6043)
        #expect(put.items.count == 12)
        #expect(put.item(StandardFileItem.openButton)?.text == "Save")
        #expect(put.item(StandardFileItem.fileNameTextEdit)?.kind == .editText)
        #expect(put.item(StandardFileItem.fileNameTextEdit)?.text == "Untitled")
        #expect(put.item(StandardFileItem.promptStaticText)?.text == "Save as:")
        for item in put.items { #expect(item.bounds == .zero || put.bounds.contains(item.bounds)) }

        #expect(get.item(at: Point(h: 260, v: 140)) == StandardFileItem.openButton)
        #expect(get.item(at: Point(h: 240, v: 100)) == nil)
        #expect(get.visibleRows == 8)
        #expect(put.visibleRows == 6)
        let third = try #require(get.rowBounds(2))
        #expect(third == Rect(top: 61, left: 12, bottom: 77, right: 215))
        #expect(get.row(at: Point(h: 20, v: 62)) == 2)
        #expect(get.row(at: Point(h: 20, v: 62), top: 5) == 7)
        // The scroll bar is no row.
        #expect(get.row(at: Point(h: 220, v: 62)) == nil)
        #expect(get.rowBounds(8) == nil)
        #expect(get.rowBounds(9, top: 5) != nil)
    }
}
