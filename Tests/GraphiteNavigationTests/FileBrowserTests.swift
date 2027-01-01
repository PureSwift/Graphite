import Testing
import GraphiteCore
import GraphiteFiles
import GraphiteNavigation

@Suite struct FileBrowserTests {

    @Test func listsAFolderSortedWithoutInvisibleItems() {
        let tree = PickerTree()
        var browser = tree.browser()
        #expect(browser.location == .folder(tree.path("Documents")))
        #expect(browser.names == ["Drafts", "Letter", "Notes", "Picture"])
        #expect(browser.entries.map(\.kind) == [.folder, .file, .file, .file])
        #expect(browser.entries[1].type == "TEXT")
        browser.showsInvisible = true
        #expect(browser.names == [".hidden", "Drafts", "Letter", "Notes", "Picture"])
    }

    @Test func filtersByTypeAndClosure() {
        let tree = PickerTree()
        var browser = tree.browser()
        browser.types = ["TEXT"]
        #expect(browser.names == ["Drafts", "Letter"])
        browser.types = ["TEXT", "PICT"]
        #expect(browser.names == ["Drafts", "Letter", "Picture"])
        browser.filter = { $0.name != "Letter" }
        #expect(browser.names == ["Drafts", "Picture"])
        // Folders are asked only when the picker says so.
        browser.filter = { $0.name != "Drafts" }
        #expect(browser.names == ["Drafts", "Letter", "Picture"])
        browser.filtersFolders = true
        #expect(browser.names == ["Letter", "Picture"])
        browser.types = []
        #expect(browser.names.isEmpty)
    }

    @Test func dimsWhatTheFilterRefuses() {
        let tree = PickerTree()
        var browser = tree.browser()
        browser.dimsFilteredItems = true
        browser.filter = { $0.name != "Letter" }
        #expect(browser.names == ["Drafts", "Letter", "Notes", "Picture"])
        #expect(browser.entries.map(\.isEnabled) == [true, false, true, true])
        // A dimmed row can't be selected, by a click or by typing its name.
        #expect(throws: MacError.parameter) { try browser.select(1) }
        let typedLetter = browser.select(typing: "Letter")
        #expect(typedLetter && browser.selection == [2])
        // The type list still leaves files out.
        browser.types = ["TEXT"]
        #expect(browser.names == ["Drafts", "Letter"])
        // Folders are dimmed only when the filter is asked about them.
        browser.filter = { $0.name != "Drafts" }
        #expect(browser.entries.map(\.isEnabled) == [true, true])
        browser.filtersFolders = true
        #expect(browser.entries.map(\.isEnabled) == [false, true])
        browser.dimsFilteredItems = false
        #expect(browser.names == ["Letter"])
    }

    @Test func givesATypeToFilesWithoutFinderInfo() {
        let tree = PickerTree()
        var browser = tree.browser()
        browser.types = ["TEXT"]
        browser.fileType = { path, info in info.finderInfo.isEmpty ? "TEXT" : info.finderInfo.type }
        #expect(browser.names == ["Drafts", "Letter", "Notes"])
    }

    @Test func hidesOrDimsFiles() throws {
        let tree = PickerTree()
        var browser = tree.browser()
        browser.files = .dimmed
        #expect(browser.entries.map(\.isEnabled) == [true, false, false, false])
        #expect(throws: MacError.parameter) { try browser.select(1) }
        try browser.select(0)
        #expect(browser.selectedEntry?.name == "Drafts")
        browser.files = .hidden
        #expect(browser.names == ["Drafts"])
    }

    @Test func goesDownAndUp() throws {
        let tree = PickerTree()
        var browser = tree.browser()
        #expect(throws: MacError.parameter) { try browser.open(browser.index("Letter")) }
        try browser.open(browser.index("Drafts"))
        #expect(browser.names == ["Old"])
        #expect(browser.pathMenu.map(\.name) == ["Drafts", "Documents", "Test HD", "Desktop"])
        #expect(browser.currentVolume == tree.volume)

        try browser.goToParent()
        #expect(browser.location == .folder(tree.path("Documents")))
        // The folder come from is selected.
        #expect(browser.selectedEntry?.name == "Drafts")

        try browser.goToParent()
        #expect(browser.location == .folder(tree.path))
        #expect(browser.names == ["Desktop", "Documents", "Floppy"])
        try browser.goToParent()
        #expect(browser.location == .desktop)
        #expect(!browser.canGoToParent)
        try browser.goToParent()
        #expect(browser.location == .desktop)
    }

    @Test func choosesFromThePathMenu() throws {
        let tree = PickerTree()
        var browser = tree.browser(startingAt: "Documents/Drafts")
        try browser.choosePathMenuItem(0)
        #expect(browser.location == .folder(tree.path("Documents/Drafts")))
        try browser.choosePathMenuItem(2)
        #expect(browser.location == .folder(tree.path))
        #expect(throws: MacError.parameter) { try browser.choosePathMenuItem(5) }
        try browser.choosePathMenuItem(1)
        #expect(browser.location == .desktop)
    }

    @Test func showsVolumesAndTheDesktopFolderOnTheDesktop() throws {
        let tree = PickerTree()
        var browser = tree.browser()
        #expect(browser.canGoToDesktop)
        browser.goToDesktop()
        #expect(!browser.canGoToDesktop)
        #expect(browser.names == ["Test HD", "On Desk", "Stuff"])
        #expect(browser.entries[0].kind == .volume)
        #expect(browser.entries[0].spec.parent == .rootParent)
        #expect(browser.currentVolume == nil)
        // A folder on the desktop is just below it.
        try browser.open(browser.index("Stuff"))
        #expect(browser.pathMenu.map(\.name) == ["Stuff", "Desktop"])
        browser.goToDesktop()
        try browser.open(0)
        #expect(browser.location == .folder(tree.path))
    }

    @Test func startsOnTheDesktopWithoutAFolder() {
        let tree = PickerTree()
        let browser = tree.browser(startingAt: "Nowhere")
        #expect(browser.location == .desktop)
        #expect(throws: MacError.directoryNotFound) {
            var browser = browser
            try browser.go(to: .folder(tree.path("Nowhere")))
        }
    }

    @Test func switchesAndEjectsVolumes() throws {
        let tree = PickerTree()
        var browser = tree.browser(floppy: true)
        // A volume isn't listed as the folder it is mounted on.
        try browser.go(to: .folder(tree.path))
        #expect(browser.names == ["Desktop", "Documents"])
        #expect(browser.canSwitchVolume)
        #expect(!browser.canEject)

        try browser.switchVolume()
        #expect(browser.location == .folder(tree.path("Floppy")))
        #expect(browser.names == ["Read Me"])
        #expect(browser.pathMenu.map(\.name) == ["Floppy", "Desktop"])
        #expect(browser.canEject)
        try browser.switchVolume()
        #expect(browser.location == .folder(tree.path))
        try browser.switchVolume(forward: false)
        #expect(browser.currentVolume == tree.floppy)

        #expect(try browser.eject() == tree.floppy)
        #expect(browser.volumes == [tree.volume])
        #expect(browser.location == .folder(tree.path))
        #expect(!browser.canSwitchVolume)
        #expect(throws: MacError.parameter) { try browser.eject() }

        // On the desktop, the selected volume is the one ejected.
        try browser.insert(tree.floppy)
        #expect(throws: MacError.volumeOnLine) { try browser.insert(tree.floppy) }
        browser.goToDesktop()
        #expect(!browser.canEject)
        try browser.select(browser.index("Floppy"))
        #expect(browser.canEject)
        try browser.eject()
        #expect(browser.location == .desktop)
        #expect(browser.names == ["Test HD", "On Desk", "Stuff"])
    }

    @Test func selectsByNameAndTyping() throws {
        let tree = PickerTree()
        var browser = tree.browser()
        let found = browser.select(named: "letter")
        #expect(found)
        #expect(browser.selectedEntry?.name == "Letter")
        let missing = browser.select(named: "Nothing")
        #expect(!missing)
        #expect(browser.selectedEntry?.name == "Letter")
        browser.select(typing: "n")
        #expect(browser.selectedEntry?.name == "Notes")
        browser.select(typing: "zz")
        #expect(browser.selectedEntry?.name == "Picture")

        // One row at a time, unless the picker allows more.
        try browser.select(0)
        try browser.select(1, extending: true)
        #expect(browser.selection == [1])
        browser.allowsMultipleSelection = true
        try browser.select(3, extending: true)
        try browser.select(2, extending: true)
        #expect(browser.selection == [1, 2, 3])
        #expect(browser.selectedEntry == nil)
        try browser.select(2, extending: true)
        #expect(browser.selection == [1, 3])
        browser.selectAll()
        #expect(browser.selection == [0, 1, 2, 3])
        browser.allowsMultipleSelection = false
        #expect(browser.selection == [0])
        browser.rebuild()
        #expect(browser.selection.isEmpty)
    }

    @Test(arguments: [
        ("Report", true),
        (String(repeating: "a", count: 31), true),
        (String(repeating: "a", count: 32), false),
        ("", false),
        ("a:b", false),
        ("a/b", true),
        ("Résumé", true),
        ("日本語", false),
    ])
    func validatesAFileName(name: String, isValid: Bool) {
        let validated = try? FileBrowser.validatedFileName(name)
        #expect((validated != nil) == isValid)
    }

    @Test func resolvesWhatANameSavesTo() throws {
        let tree = PickerTree()
        var browser = tree.browser()
        let documents = try #require(tree.fileSystem.directoryID(ofFolder: tree.path("Documents")))
        #expect(try browser.saveTarget(named: "New") == .new(FileSpec(volume: -100, parent: documents, name: "New")))
        // In any case, as a Mac's names are.
        #expect(try browser.saveTarget(named: "LETTER") == .existingFile(FileSpec(volume: -100, parent: documents, name: "Letter")))
        #expect(try browser.saveTarget(named: "Drafts") == .folder(path: tree.path("Documents/Drafts")))
        #expect(throws: MacError.badName) { try browser.saveTarget(named: "a:b") }

        // From the desktop, into the desktop folder.
        browser.goToDesktop()
        let desktop = try #require(tree.fileSystem.directoryID(ofFolder: tree.path("Desktop")))
        #expect(try browser.saveTarget(named: "New") == .new(FileSpec(volume: -100, parent: desktop, name: "New")))
    }

    @Test func makesAFolderAndOpensIt() throws {
        let tree = PickerTree()
        var browser = tree.browser()
        try browser.makeFolder(named: "Reports")
        #expect(browser.location == .folder(tree.path("Documents/Reports")))
        #expect(browser.entries.isEmpty)
        try browser.goToParent()
        #expect(browser.names == ["Drafts", "Letter", "Notes", "Picture", "Reports"])
        #expect(throws: MacError.duplicateFileName) { try browser.makeFolder(named: "reports") }
    }

    @Test func arrowKeysMoveTheSelection() throws {
        let tree = PickerTree()
        var browser = tree.browser()
        #expect(browser.names == ["Drafts", "Letter", "Notes", "Picture"])
        // With nothing selected, down takes the first row and up the last.
        let moved1 = browser.selectNext()
        #expect(moved1)
        #expect(browser.selection == [0])
        browser.deselectAll()
        let moved2 = browser.selectNext(forward: false)
        #expect(moved2)
        #expect(browser.selection == [3])
        // At an end the selection stays.
        let moved3 = browser.selectNext()
        #expect(!moved3)
        #expect(browser.selection == [3])
        let moved4 = browser.selectNext(forward: false)
        #expect(moved4)
        #expect(browser.selection == [2])
        try browser.select(0)
        let moved5 = browser.selectNext(forward: false)
        #expect(!moved5)
        #expect(browser.selection == [0])
        // From several rows, down goes on from the last and up from the first.
        browser.allowsMultipleSelection = true
        try browser.select(1)
        try browser.select(2, extending: true)
        let moved6 = browser.selectNext()
        #expect(moved6)
        #expect(browser.selection == [3])
        try browser.select(1)
        try browser.select(2, extending: true)
        let moved7 = browser.selectNext(forward: false)
        #expect(moved7)
        #expect(browser.selection == [0])
        // Dimmed rows are passed over: a save dialog's files.
        browser.files = .dimmed
        let moved8 = browser.selectNext()
        #expect(moved8)
        #expect(browser.selectedEntry?.name == "Drafts")
        let moved9 = browser.selectNext()
        #expect(!moved9)
    }
}
