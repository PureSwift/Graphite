import Testing
import GraphiteCore
import GraphiteFiles
import GraphiteNavigation

@Suite struct NavigationChoosersTests {

    @Test func choosesAFileOrAFolder() throws {
        let tree = PickerTree()
        var dialog = NavChooseObjectDialog(browser: tree.browser())
        #expect(dialog.browser.names == ["Drafts", "Letter", "Notes", "Picture"])
        #expect(!dialog.isActionButtonEnabled && !dialog.isOpenButtonEnabled)
        #expect(dialog.choose() == .idle)
        #expect(try dialog.open() == .idle)
        // A file can be chosen and not opened.
        try dialog.browser.select(1)
        #expect(dialog.isActionButtonEnabled && !dialog.isOpenButtonEnabled)
        #expect(try dialog.open() == .idle)
        // A folder can be either.
        try dialog.browser.select(0)
        #expect(dialog.isActionButtonEnabled && dialog.isOpenButtonEnabled)
        guard case .finished(let reply) = dialog.choose() else {
            Issue.record("not finished")
            return
        }
        #expect(reply.isValid)
        #expect(reply.selection.map { tree.fileSystem.path(of: $0) } == [tree.path("Documents/Drafts")])
        #expect(dialog.isFinished)
    }

    @Test func doubleClickOpensAFolderAndChoosesAFile() throws {
        let tree = PickerTree()
        var dialog = NavChooseObjectDialog(browser: tree.browser())
        #expect(try dialog.doubleClick(0) == .navigated)
        #expect(dialog.browser.names == ["Old"])
        guard case .finished(let reply) = try dialog.doubleClick(0) else {
            Issue.record("not finished")
            return
        }
        #expect(reply.selection.map { tree.fileSystem.path(of: $0) } == [tree.path("Documents/Drafts/Old")])
    }

    @Test func choosesAVolumeOnTheDesktop() throws {
        let tree = PickerTree()
        var dialog = NavChooseObjectDialog(browser: tree.browser())
        dialog.browser.goToDesktop()
        try dialog.browser.select(0)
        #expect(dialog.target == FileSpec(volume: -100, parent: .rootParent, name: "Test HD"))
        #expect(dialog.isOpenButtonEnabled)
    }

    @Test func dimsWhatTheObjectFilterRefuses() throws {
        let tree = PickerTree()
        var dialog = NavChooseObjectDialog(browser: tree.browser(), filter: { $0.name != "Drafts" && $0.name != "Notes" })
        #expect(dialog.browser.entries.map(\.isEnabled) == [false, true, false, true])
        #expect(throws: MacError.parameter) { try dialog.browser.select(0) }
        dialog.cancel()
        #expect(dialog.reply == .canceled)
    }

    @Test func listsOnlyVolumes() throws {
        let tree = PickerTree()
        var dialog = NavChooseVolumeDialog(browser: tree.browser(floppy: true))
        #expect(dialog.browser.location == .desktop)
        #expect(dialog.browser.names == ["Test HD", "Floppy"])
        // The volume the browser was looking at is selected.
        #expect(dialog.browser.selection == [0])
        #expect(dialog.isActionButtonEnabled)
        let moved = dialog.browser.selectNext()
        #expect(moved && dialog.browser.selection == [1])
        #expect(dialog.target == FileSpec(volume: -101, parent: .rootParent, name: "Floppy"))
        let typed = dialog.browser.select(typing: "t")
        #expect(typed && dialog.browser.selection == [0])
        #expect(throws: MacError.parameter) { try dialog.browser.select(2) }
        // Off the desktop there is no volume to choose.
        var away = dialog
        try away.browser.open(0)
        #expect(away.target == nil && away.choose() == .idle)
        guard case .finished(let reply) = try dialog.doubleClick(1) else {
            Issue.record("not finished")
            return
        }
        #expect(reply.selection == [FileSpec(volume: -101, parent: .rootParent, name: "Floppy")])
    }

    @Test func selectsTheVolumeItStartedOn() {
        let tree = PickerTree()
        let dialog = NavChooseVolumeDialog(browser: tree.browser(floppy: true, startingAt: "Floppy"))
        #expect(dialog.browser.selection == [1])
        // Nothing is selected when the browser started on the desktop.
        var onDesktop = tree.browser(floppy: true)
        onDesktop.goToDesktop()
        var other = NavChooseVolumeDialog(browser: onDesktop)
        #expect(other.browser.selection.isEmpty && !other.isActionButtonEnabled)
        #expect(other.choose() == .idle)
        #expect(other.cancel() == .finished(.canceled))
    }

    @Test func makesAFolder() throws {
        let tree = PickerTree()
        var dialog = NavNewFolderDialog(browser: tree.browser())
        #expect(dialog.folderName == "untitled folder")
        #expect(dialog.actionButtonTitle == "Create" && dialog.isActionButtonEnabled)
        // Files are listed dimmed, to show what names are taken.
        #expect(dialog.browser.entries.map(\.isEnabled) == [true, false, false, false])
        try dialog.setFolderName("Projects")
        guard case .finished(let reply) = try dialog.create() else {
            Issue.record("not finished")
            return
        }
        #expect(reply.isValid)
        #expect(reply.selection.map { tree.fileSystem.path(of: $0) } == [tree.path("Documents/Projects")])
        #expect((try? tree.fileSystem.catalogInfo(at: tree.path("Documents/Projects")))?.isDirectory == true)
    }

    @Test func opensASelectedFolderBeforeMakingOne() throws {
        let tree = PickerTree()
        var options = NavDialogOptions()
        options.savedFileName = "Work"
        options.actionButtonLabel = "Make"
        var dialog = NavNewFolderDialog(browser: tree.browser(), options: options)
        #expect(dialog.folderName == "Work" && dialog.actionButtonTitle == "Make")
        try dialog.browser.select(0)
        #expect(dialog.actionButtonTitle == "Open")
        #expect(try dialog.create() == .navigated)
        guard case .finished(let reply) = try dialog.create() else {
            Issue.record("not finished")
            return
        }
        #expect(reply.selection.map { tree.fileSystem.path(of: $0) } == [tree.path("Documents/Drafts/Work")])
    }

    @Test func refusesATakenOrBadFolderName() throws {
        let tree = PickerTree()
        var dialog = NavNewFolderDialog(browser: tree.browser())
        #expect(throws: MacError.badName) { try dialog.setFolderName("a:b") }
        #expect(dialog.folderName == "untitled folder")
        try dialog.setFolderName("Drafts")
        #expect(throws: MacError.duplicateFileName) { try dialog.create() }
        #expect(!dialog.isFinished)
        try dialog.setFolderName("")
        #expect(!dialog.isActionButtonEnabled)
        #expect(try dialog.create() == .idle)
        // A name the options give that no folder could have is left out.
        var options = NavDialogOptions()
        options.savedFileName = "a:b"
        #expect(NavNewFolderDialog(browser: tree.browser(), options: options).folderName == "untitled folder")
    }
}
