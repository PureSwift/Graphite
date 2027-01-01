import Testing
import GraphiteCore
import GraphiteFiles
import GraphiteNavigation

@Suite struct NavigationServicesTests {

    @Test func defaultOptions() {
        let options = NavDialogOptions()
        #expect(options.flags.rawValue == 0xE4)
        #expect(options.flags.contains(.allowMultipleFiles))
        #expect(options.location == Point(h: -1, v: -1))
        #expect(options.cancelButtonTitle == "Cancel")
    }

    @Test func opensSeveralFiles() throws {
        let tree = PickerTree()
        var dialog = NavGetFileDialog(browser: tree.browser(), types: ["TEXT", "PICT", "APPL", "MooV", "snd "])
        #expect(dialog.browser.names == ["Drafts", "Letter", "Picture"])
        #expect(!dialog.isActionButtonEnabled)
        try dialog.browser.select(1)
        try dialog.browser.select(2, extending: true)
        #expect(dialog.isActionButtonEnabled)
        guard case .finished(let reply) = try dialog.open() else {
            Issue.record("not finished")
            return
        }
        #expect(reply.isValid && !reply.isReplacing)
        #expect(reply.selection.map(\.name) == ["Letter", "Picture"])
        #expect(reply.selection.map { tree.fileSystem.path(of: $0) } == [tree.path("Documents/Letter"), tree.path("Documents/Picture")])
    }

    @Test func doesNotOpenAFolderAmongFiles() throws {
        let tree = PickerTree()
        var dialog = NavGetFileDialog(browser: tree.browser())
        try dialog.browser.select(0)
        try dialog.browser.select(1, extending: true)
        #expect(!dialog.isActionButtonEnabled)
        #expect(try dialog.open() == .idle)
        #expect(try dialog.doubleClick(0) == .navigated)
        #expect(dialog.browser.names == ["Old"])
    }

    @Test func followsTheOptions() throws {
        let tree = PickerTree()
        var options = NavDialogOptions(actionButtonLabel: "Import")
        options.flags.remove(.allowMultipleFiles)
        options.flags.insert(.allowInvisibleFiles)
        var dialog = NavGetFileDialog(browser: tree.browser(), options: options)
        #expect(dialog.actionButtonTitle == "Import")
        #expect(dialog.browser.names.first == ".hidden")
        try dialog.browser.select(1)
        try dialog.browser.select(2, extending: true)
        #expect(dialog.browser.selection == [2])
        #expect(dialog.cancel() == .finished(.canceled))
        #expect(dialog.reply?.isValid == false)
    }

    @Test func marksStationery() throws {
        let tree = PickerTree()
        try tree.fileSystem.setFinderInfo(FinderInfo(type: "TEXT", creator: "ttxt", flags: 0x0800), at: tree.path("Documents/Letter"))
        var dialog = NavGetFileDialog(browser: tree.browser())
        guard case .finished(let reply) = try dialog.doubleClick(dialog.browser.index("Letter")) else {
            Issue.record("not finished")
            return
        }
        #expect(reply.isStationery)
    }

    @Test func savesAndAsksBeforeReplacing() throws {
        let tree = PickerTree()
        var dialog = try NavPutFileDialog(browser: tree.browser(), options: NavDialogOptions(savedFileName: "Letter"), fileType: "TEXT")
        #expect(dialog.fileName == "Letter")
        #expect(dialog.actionButtonTitle == "Save")
        guard case .confirmReplace(let existing) = try dialog.save() else {
            Issue.record("didn't ask")
            return
        }
        #expect(try dialog.confirmReplace(false) == .idle)
        #expect(try dialog.save() == .confirmReplace(existing))
        #expect(try dialog.confirmReplace(true) == .finished(NavReplyRecord(isValid: true, isReplacing: true, selection: [existing])))

        dialog = try NavPutFileDialog(browser: tree.browser())
        #expect(!dialog.isActionButtonEnabled)
        #expect(throws: MacError.badName) { try dialog.setFileName(String(repeating: "n", count: 32)) }
        try dialog.setFileName("Brand New")
        guard case .finished(let reply) = try dialog.save() else {
            Issue.record("not finished")
            return
        }
        #expect(!reply.isReplacing)
        #expect(reply.selection.map { tree.fileSystem.path(of: $0) } == [tree.path("Documents/Brand New")])
    }

    @Test func replacesWithoutAskingWhenToldTo() throws {
        let tree = PickerTree()
        var options = NavDialogOptions(savedFileName: "Letter")
        options.flags.insert(.dontConfirmReplacement)
        var dialog = try NavPutFileDialog(browser: tree.browser(), options: options)
        guard case .finished(let reply) = try dialog.save() else {
            Issue.record("not finished")
            return
        }
        #expect(reply.isReplacing)
        #expect(reply.selection.map(\.name) == ["Letter"])
    }

    @Test func savesIntoAnOpenedFolder() throws {
        let tree = PickerTree()
        var dialog = try NavPutFileDialog(browser: tree.browser(), options: NavDialogOptions(savedFileName: "Copy"))
        try dialog.browser.select(0)
        #expect(dialog.actionButtonTitle == "Open")
        #expect(try dialog.save() == .navigated)
        #expect(try dialog.newFolder(named: "Deeper") == .navigated)
        guard case .finished(let reply) = try dialog.save() else {
            Issue.record("not finished")
            return
        }
        #expect(tree.fileSystem.path(of: reply.selection[0]) == tree.path("Documents/Drafts/Deeper/Copy"))
        #expect(dialog.cancel() == .finished(reply))
    }

    @Test func choosesAFolder() throws {
        let tree = PickerTree()
        var dialog = NavChooseFolderDialog(browser: tree.browser())
        #expect(dialog.actionButtonTitle == "Choose")
        #expect(dialog.browser.names == ["Drafts"])
        // With nothing selected, the folder being looked at.
        #expect(dialog.target.flatMap { tree.fileSystem.path(of: $0) } == tree.path("Documents"))
        #expect(!dialog.isOpenButtonEnabled)
        #expect(try dialog.open() == .idle)

        try dialog.browser.select(0)
        #expect(try dialog.open() == .navigated)
        #expect(dialog.browser.entries.isEmpty)
        guard case .finished(let reply) = dialog.choose() else {
            Issue.record("not finished")
            return
        }
        #expect(reply.selection.map { tree.fileSystem.path(of: $0) } == [tree.path("Documents/Drafts")])
    }

    @Test func choosesAVolumeButNotTheDesktop() throws {
        let tree = PickerTree()
        var dialog = NavChooseFolderDialog(browser: tree.browser(), filter: { $0.name != "Stuff" })
        dialog.browser.goToDesktop()
        // The folder the filter refuses is listed dimmed.
        #expect(dialog.browser.names == ["Test HD", "Stuff"])
        #expect(dialog.browser.entries.map(\.isEnabled) == [true, false])
        #expect(!dialog.isActionButtonEnabled)
        #expect(dialog.choose() == .idle)
        try dialog.browser.select(0)
        let volume = FileSpec(volume: -100, parent: .rootParent, name: "Test HD")
        #expect(dialog.target == volume)
        #expect(try dialog.open() == .navigated)
        #expect(dialog.target == volume)
        #expect(dialog.choose() == .finished(NavReplyRecord(isValid: true, selection: [volume])))
        #expect(dialog.cancel() == .finished(NavReplyRecord(isValid: true, selection: [volume])))
    }

    @Test func asksAboutSavingChanges() {
        let options = NavDialogOptions(clientName: "SimpleText", savedFileName: "Letter")
        var alert = NavAskSaveChangesAlert(action: .closingDocument, options: options)
        #expect(alert.message == "Save changes to the document “Letter” before closing?")
        #expect(NavAskSaveChangesAlert(action: .quittingApplication, options: options).message
            == "Save changes to the document “Letter” before quitting?")
        #expect(NavAskSaveChangesAlert.buttons.map(\.result) == [.dontSave, .cancel, .save])
        #expect(NavAskSaveChangesResult.save.rawValue == 1)
        #expect(NavAskSaveChangesResult.cancel.rawValue == 2)
        #expect(NavAskSaveChangesResult.dontSave.rawValue == 3)

        #expect(alert.result == nil)
        #expect(NavAskSaveChangesAlert.result(forKey: "\r") == .save)
        #expect(NavAskSaveChangesAlert.result(forKey: "\u{1B}") == .cancel)
        #expect(NavAskSaveChangesAlert.result(forKey: ".", command: true) == .cancel)
        #expect(NavAskSaveChangesAlert.result(forKey: "d", command: true) == .dontSave)
        #expect(NavAskSaveChangesAlert.result(forKey: "d") == nil)
        #expect(alert.answer(.dontSave) == .dontSave)
        #expect(alert.answer(.save) == .dontSave)
        #expect(alert.result == .dontSave)
    }
}
