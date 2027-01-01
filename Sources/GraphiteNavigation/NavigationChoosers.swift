// Navigation Services' other choosers, as models: the dialog that picks a
// file, a folder or a volume, the one that picks a volume, and the one that
// makes a folder. A host draws each and hands it the user's clicks, as it
// does the Open and Save dialogs.
import GraphiteCore
import GraphiteFiles

/// NavChooseObject's dialog: files, folders and volumes, any one of which the
/// Choose button answers.
public struct NavChooseObjectDialog: Sendable {

    /// The list and where it is.
    public var browser: FileBrowser

    public var options: NavDialogOptions

    /// The reply, once the dialog is over.
    public private(set) var reply: NavReplyRecord?

    /// - Parameter filter: NavObjectFilterProc, asked of each file and
    ///   folder: true shows it, false lists it dimmed.
    public init(browser: FileBrowser, options: NavDialogOptions = NavDialogOptions(), filter: FileBrowserFilter? = nil) {
        var browser = browser
        browser.allowsMultipleSelection = false
        browser.types = nil
        browser.files = .enabled
        browser.filter = filter
        browser.filtersFolders = filter != nil
        browser.dimsFilteredItems = true
        browser.showsInvisible = options.flags.contains(.allowInvisibleFiles)
        self.browser = browser
        self.options = options
    }

    /// Whether the dialog is over.
    public var isFinished: Bool { reply != nil }

    /// "Choose", or the options' label.
    public var actionButtonTitle: String { options.actionTitle("Choose") }

    /// What Choose would answer: the selected row.
    public var target: FileSpec? { browser.selectedEntry?.spec }

    /// Whether Choose is enabled: with a row selected.
    public var isActionButtonEnabled: Bool { target != nil }

    /// Whether the Open button is enabled: with a folder or volume
    /// selected.
    public var isOpenButtonEnabled: Bool { browser.selectedEntry?.isContainer == true }

    /// The Open button: shows what's in the selected folder or volume.
    public mutating func open() throws(MacError) -> FilePickerStep<NavReplyRecord> {
        if let reply { return .finished(reply) }
        guard isOpenButtonEnabled, let index = browser.selection.first else { return .idle }
        try browser.open(index)
        return .navigated
    }

    /// A double click on a row: selects it, then opens a folder or volume
    /// and chooses a file.
    public mutating func doubleClick(_ index: Int) throws(MacError) -> FilePickerStep<NavReplyRecord> {
        if let reply { return .finished(reply) }
        try browser.select(index)
        return isOpenButtonEnabled ? try open() : choose()
    }

    /// The Choose button: ends the dialog with the selected row.
    public mutating func choose() -> FilePickerStep<NavReplyRecord> {
        if let reply { return .finished(reply) }
        guard let target else { return .idle }
        return finish(NavReplyRecord(isValid: true, selection: [target]))
    }

    /// The cancel button, Escape or Command-period.
    @discardableResult
    public mutating func cancel() -> FilePickerStep<NavReplyRecord> {
        finish(.canceled)
    }

    private mutating func finish(_ reply: NavReplyRecord) -> FilePickerStep<NavReplyRecord> {
        if self.reply == nil { self.reply = reply }
        return .finished(self.reply ?? reply)
    }
}

/// NavChooseVolume's dialog: the volumes alone, one of which the Choose
/// button answers. There is nowhere to go from its list.
public struct NavChooseVolumeDialog: Sendable {

    /// The list: the desktop's volumes. The volume the browser was looking
    /// at is selected at first. A host changes its selection, and doesn't
    /// take it anywhere else.
    public var browser: FileBrowser

    public var options: NavDialogOptions

    /// The reply, once the dialog is over.
    public private(set) var reply: NavReplyRecord?

    /// - Parameter filter: NavObjectFilterProc. Volumes are always listed,
    ///   so it is kept but never asked.
    public init(browser: FileBrowser, options: NavDialogOptions = NavDialogOptions(), filter: FileBrowserFilter? = nil) {
        var browser = browser
        let current = browser.currentVolume?.reference
        browser.allowsMultipleSelection = false
        browser.types = nil
        browser.files = .hidden
        browser.filter = filter
        browser.listsDesktopItems = false
        browser.goToDesktop()
        if let index = browser.volumes.firstIndex(where: { $0.reference == current }) { try? browser.select(index) }
        self.browser = browser
        self.options = options
    }

    /// Whether the dialog is over.
    public var isFinished: Bool { reply != nil }

    /// "Choose", or the options' label.
    public var actionButtonTitle: String { options.actionTitle("Choose") }

    /// The volume Choose would answer: the selected one. None if the list
    /// was taken off the desktop.
    public var target: FileSpec? { browser.location == .desktop ? browser.selectedEntry?.spec : nil }

    /// Whether Choose is enabled: with a volume selected.
    public var isActionButtonEnabled: Bool { target != nil }

    /// A double click on a row: selects the volume and chooses it.
    public mutating func doubleClick(_ index: Int) throws(MacError) -> FilePickerStep<NavReplyRecord> {
        if let reply { return .finished(reply) }
        try browser.select(index)
        return choose()
    }

    /// The Choose button: ends the dialog with the selected volume.
    public mutating func choose() -> FilePickerStep<NavReplyRecord> {
        if let reply { return .finished(reply) }
        guard let target else { return .idle }
        return finish(NavReplyRecord(isValid: true, selection: [target]))
    }

    /// The cancel button, Escape or Command-period.
    @discardableResult
    public mutating func cancel() -> FilePickerStep<NavReplyRecord> {
        finish(.canceled)
    }

    private mutating func finish(_ reply: NavReplyRecord) -> FilePickerStep<NavReplyRecord> {
        if self.reply == nil { self.reply = reply }
        return .finished(self.reply ?? reply)
    }
}

/// NavNewFolder's dialog: a place to go to and a name, with which the Create
/// button makes a folder there and answers it.
public struct NavNewFolderDialog: Sendable {

    /// The list and where it is: folders to open, files dimmed.
    public var browser: FileBrowser

    public var options: NavDialogOptions

    /// The name in the text field: the options' savedFileName at first, or
    /// "untitled folder". Set it with `setFolderName`.
    public private(set) var folderName: String

    /// The reply, once the dialog is over.
    public private(set) var reply: NavReplyRecord?

    /// A savedFileName no folder could have is left out for the standard
    /// name.
    public init(browser: FileBrowser, options: NavDialogOptions = NavDialogOptions()) {
        var browser = browser
        browser.allowsMultipleSelection = false
        browser.types = nil
        browser.files = .dimmed
        browser.showsInvisible = options.flags.contains(.allowInvisibleFiles)
        self.browser = browser
        self.options = options
        let isNamed = !options.savedFileName.isEmpty && (try? FileBrowser.validatedFileName(options.savedFileName)) != nil
        folderName = isNamed ? options.savedFileName : "untitled folder"
    }

    /// Whether the dialog is over.
    public var isFinished: Bool { reply != nil }

    /// Changes the name in the field and takes the selection off the list.
    /// bdNamErr, and the name stays, for one longer than 31 characters or
    /// with a colon.
    public mutating func setFolderName(_ name: String) throws(MacError) {
        if !name.isEmpty { _ = try FileBrowser.validatedFileName(name) }
        folderName = name
        browser.deselectAll()
    }

    /// "Open" with a folder or volume selected in the list, else "Create"
    /// or the options' label.
    public var actionButtonTitle: String {
        browser.selectedEntry?.isContainer == true ? "Open" : options.actionTitle("Create")
    }

    /// Whether the action button is enabled: with a folder selected, or a
    /// name in the field.
    public var isActionButtonEnabled: Bool {
        browser.selectedEntry?.isContainer == true || !folderName.isEmpty
    }

    /// The action button, or Return. Opens a selected folder; else makes a
    /// folder of the name in the place being looked at, and ends the dialog
    /// with it. dupFNErr, with the dialog still up, if the name is taken.
    public mutating func create() throws(MacError) -> FilePickerStep<NavReplyRecord> {
        if let reply { return .finished(reply) }
        if let index = browser.selection.first, browser.selectedEntry?.isContainer == true {
            try browser.open(index)
            return .navigated
        }
        guard !folderName.isEmpty else { return .idle }
        // The browser goes into the folder it makes, which is then where it is.
        try browser.makeFolder(named: folderName)
        guard case .folder(let path) = browser.location else { return .idle }
        return finish(NavReplyRecord(isValid: true, selection: [browser.fileSystem.spec(forPath: path)]))
    }

    /// The cancel button, Escape or Command-period.
    @discardableResult
    public mutating func cancel() -> FilePickerStep<NavReplyRecord> {
        finish(.canceled)
    }

    private mutating func finish(_ reply: NavReplyRecord) -> FilePickerStep<NavReplyRecord> {
        if self.reply == nil { self.reply = reply }
        return .finished(self.reply ?? reply)
    }
}
