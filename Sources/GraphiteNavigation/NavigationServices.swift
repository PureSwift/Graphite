// Navigation Services, which Mac OS 8.5 put in Standard File's place:
// NavGetFile, NavPutFile, NavChooseFolder and NavAskSaveChanges. The
// dialogs are the same `FileBrowser` with NavDialogOptions' flags, a
// selection of more than one file, and a NavReplyRecord whose selection is
// a list.

import GraphiteCore
import GraphiteFiles

/// NavDialogOptionFlags.
public struct NavDialogOptionFlags: OptionSet, Hashable, Sendable {

    public var rawValue: UInt32

    public init(rawValue: UInt32) {
        self.rawValue = rawValue
    }

    /// kNavNoTypePopup: no Show or Format pop-up menu.
    public static var noTypePopup: NavDialogOptionFlags { NavDialogOptionFlags(rawValue: 0x0000_0001) }
    /// kNavDontAutoTranslate.
    public static var dontAutoTranslate: NavDialogOptionFlags { NavDialogOptionFlags(rawValue: 0x0000_0002) }
    /// kNavDontAddTranslateItems.
    public static var dontAddTranslateItems: NavDialogOptionFlags { NavDialogOptionFlags(rawValue: 0x0000_0004) }
    /// kNavAllFilesInPopup: "All Documents" in the Show pop-up.
    public static var allFilesInPopup: NavDialogOptionFlags { NavDialogOptionFlags(rawValue: 0x0000_0010) }
    /// kNavAllowStationery.
    public static var allowStationery: NavDialogOptionFlags { NavDialogOptionFlags(rawValue: 0x0000_0020) }
    /// kNavAllowPreviews.
    public static var allowPreviews: NavDialogOptionFlags { NavDialogOptionFlags(rawValue: 0x0000_0040) }
    /// kNavAllowMultipleFiles: more than one file can be selected.
    public static var allowMultipleFiles: NavDialogOptionFlags { NavDialogOptionFlags(rawValue: 0x0000_0080) }
    /// kNavAllowInvisibleFiles.
    public static var allowInvisibleFiles: NavDialogOptionFlags { NavDialogOptionFlags(rawValue: 0x0000_0100) }
    /// kNavDontResolveAliases.
    public static var dontResolveAliases: NavDialogOptionFlags { NavDialogOptionFlags(rawValue: 0x0000_0200) }
    /// kNavSelectDefaultLocation: the default location is selected, not
    /// opened.
    public static var selectDefaultLocation: NavDialogOptionFlags { NavDialogOptionFlags(rawValue: 0x0000_0400) }
    /// kNavSelectAllReadableItem.
    public static var selectAllReadableItem: NavDialogOptionFlags { NavDialogOptionFlags(rawValue: 0x0000_0800) }
    /// kNavSupportPackages.
    public static var supportPackages: NavDialogOptionFlags { NavDialogOptionFlags(rawValue: 0x0000_1000) }
    /// kNavAllowOpenPackages.
    public static var allowOpenPackages: NavDialogOptionFlags { NavDialogOptionFlags(rawValue: 0x0000_2000) }
    /// kNavDontAddRecents.
    public static var dontAddRecents: NavDialogOptionFlags { NavDialogOptionFlags(rawValue: 0x0000_4000) }
    /// kNavDontUseCustomFrame.
    public static var dontUseCustomFrame: NavDialogOptionFlags { NavDialogOptionFlags(rawValue: 0x0000_8000) }
    /// kNavDontConfirmReplacement: a save over a file doesn't ask.
    public static var dontConfirmReplacement: NavDialogOptionFlags { NavDialogOptionFlags(rawValue: 0x0001_0000) }

    /// kNavDefaultNavDlogOptions: what NavGetDefaultDialogOptions sets.
    public static var `default`: NavDialogOptionFlags {
        [.dontAddTranslateItems, .allowStationery, .allowPreviews, .allowMultipleFiles]
    }
}

/// NavDialogOptions, as NavGetDefaultDialogOptions fills it in.
public struct NavDialogOptions: Hashable, Sendable {

    /// version: kNavDialogOptionsVersion, zero.
    public var version: UInt16

    /// dialogOptionFlags.
    public var flags: NavDialogOptionFlags

    /// location: the dialog's top left in global coordinates; (-1, -1)
    /// lets Navigation Services place it.
    public var location: Point

    /// clientName: the program's name, in the window's title.
    public var clientName: String

    /// windowTitle: in place of the default title, if not empty.
    public var windowTitle: String

    /// actionButtonLabel: in place of Open, Save or Choose, if not empty.
    public var actionButtonLabel: String

    /// cancelButtonLabel: in place of Cancel, if not empty.
    public var cancelButtonLabel: String

    /// savedFileName: the name a save dialog starts with, and the document
    /// NavAskSaveChanges asks about.
    public var savedFileName: String

    /// message: the banner under the title.
    public var message: String

    /// preferenceKey: tells apart the dialogs of one program whose places
    /// and sizes are remembered.
    public var preferenceKey: UInt32

    public init(version: UInt16 = 0, flags: NavDialogOptionFlags = .default, location: Point = Point(h: -1, v: -1),
                clientName: String = "", windowTitle: String = "", actionButtonLabel: String = "",
                cancelButtonLabel: String = "", savedFileName: String = "", message: String = "",
                preferenceKey: UInt32 = 0) {
        self.version = version
        self.flags = flags
        self.location = location
        self.clientName = clientName
        self.windowTitle = windowTitle
        self.actionButtonLabel = actionButtonLabel
        self.cancelButtonLabel = cancelButtonLabel
        self.savedFileName = savedFileName
        self.message = message
        self.preferenceKey = preferenceKey
    }

    /// The cancel button's title.
    public var cancelButtonTitle: String { cancelButtonLabel.isEmpty ? "Cancel" : cancelButtonLabel }

    func actionTitle(_ standard: String) -> String { actionButtonLabel.isEmpty ? standard : actionButtonLabel }
}

/// NavReplyRecord: what a Navigation Services dialog answers.
public struct NavReplyRecord: Hashable, Sendable {

    /// version: kNavReplyRecordVersion, zero.
    public var version: UInt16

    /// validRecord: false when the user canceled, and nothing else means
    /// anything.
    public var isValid: Bool

    /// replacing: the file to save exists.
    public var isReplacing: Bool

    /// isStationery: the file to open is a stationery pad.
    public var isStationery: Bool

    /// translationNeeded.
    public var needsTranslation: Bool

    /// selection: the files or the folder chosen, or the file to save; an
    /// AEDescList of FSSpecs to a program.
    public var selection: [FileSpec]

    /// keyScript: the script of the saved file's name.
    public var keyScript: Int16

    public init(version: UInt16 = 0, isValid: Bool, isReplacing: Bool = false, isStationery: Bool = false,
                needsTranslation: Bool = false, selection: [FileSpec] = [], keyScript: Int16 = ScriptManager.romanScript) {
        self.version = version
        self.isValid = isValid
        self.isReplacing = isReplacing
        self.isStationery = isStationery
        self.needsTranslation = needsTranslation
        self.selection = selection
        self.keyScript = keyScript
    }

    /// The reply of a canceled dialog; the call itself answers
    /// userCanceledErr.
    public static var canceled: NavReplyRecord { NavReplyRecord(isValid: false) }
}

/// kIsStationery, of the Finder flags.
private let stationeryFlag: UInt16 = 0x0800

/// NavGetFile's dialog.
public struct NavGetFileDialog: Sendable {

    /// The list and where it is. Navigate and select through it.
    public var browser: FileBrowser

    public var options: NavDialogOptions

    /// The reply, once the dialog is over.
    public private(set) var reply: NavReplyRecord?

    /// - Parameters:
    ///   - types: NavTypeList's types, of any number; nil for every file.
    ///   - filter: NavObjectFilterProc: true shows the file, false lists it
    ///     dimmed.
    public init(browser: FileBrowser, options: NavDialogOptions = NavDialogOptions(), types: [FourCharCode]? = nil,
                filter: FileBrowserFilter? = nil) {
        var browser = browser
        browser.files = .enabled
        browser.types = types
        browser.filter = filter
        browser.dimsFilteredItems = true
        browser.showsInvisible = options.flags.contains(.allowInvisibleFiles)
        browser.allowsMultipleSelection = options.flags.contains(.allowMultipleFiles)
        self.browser = browser
        self.options = options
    }

    /// Whether the dialog is over.
    public var isFinished: Bool { reply != nil }

    /// "Open", or the options' label.
    public var actionButtonTitle: String { options.actionTitle("Open") }

    /// Whether the action button is enabled: with one folder or volume
    /// selected, or files alone.
    public var isActionButtonEnabled: Bool {
        let selected = browser.selectedEntries
        if selected.count == 1 { return true }
        return !selected.isEmpty && !selected.contains { $0.isContainer }
    }

    /// The action button, or Return: opens the one selected folder or
    /// volume, ends the dialog with the selected files.
    public mutating func open() throws(MacError) -> FilePickerStep<NavReplyRecord> {
        if let reply { return .finished(reply) }
        guard isActionButtonEnabled else { return .idle }
        let selected = browser.selectedEntries
        if selected.count == 1, selected[0].isContainer {
            try browser.open(browser.selection[0])
            return .navigated
        }
        return finish(NavReplyRecord(
            isValid: true, isStationery: selected.contains { $0.finderFlags & stationeryFlag != 0 },
            selection: selected.map(\.spec)
        ))
    }

    /// A double click on a row: selects it alone and opens it.
    public mutating func doubleClick(_ index: Int) throws(MacError) -> FilePickerStep<NavReplyRecord> {
        try browser.select(index)
        return try open()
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

/// NavPutFile's dialog.
public struct NavPutFileDialog: Sendable {

    /// The list and where it is: folders to open, files dimmed.
    public var browser: FileBrowser

    public var options: NavDialogOptions

    /// fileType: the type of the file to save, which the Format pop-up
    /// shows.
    public var fileType: FourCharCode

    /// fileCreator.
    public var fileCreator: FourCharCode

    /// The name in the text field, the options' savedFileName at first.
    /// Set it with `setFileName`.
    public private(set) var fileName: String

    /// The file the host is asking about replacing.
    public private(set) var pendingReplacement: FileSpec?

    /// The reply, once the dialog is over.
    public private(set) var reply: NavReplyRecord?

    /// bdNamErr if the options' savedFileName couldn't be a file's.
    public init(browser: FileBrowser, options: NavDialogOptions = NavDialogOptions(),
                fileType: FourCharCode = FourCharCode(0), fileCreator: FourCharCode = FourCharCode(0)) throws(MacError) {
        if !options.savedFileName.isEmpty { _ = try FileBrowser.validatedFileName(options.savedFileName) }
        var browser = browser
        browser.allowsMultipleSelection = false
        browser.types = nil
        browser.files = .dimmed
        browser.showsInvisible = options.flags.contains(.allowInvisibleFiles)
        self.browser = browser
        self.options = options
        self.fileType = fileType
        self.fileCreator = fileCreator
        fileName = options.savedFileName
    }

    /// Whether the dialog is over.
    public var isFinished: Bool { reply != nil }

    /// Changes the name in the field and takes the selection off the list.
    /// bdNamErr, and the name stays, for one longer than 31 characters or
    /// with a colon.
    public mutating func setFileName(_ name: String) throws(MacError) {
        if !name.isEmpty { _ = try FileBrowser.validatedFileName(name) }
        fileName = name
        browser.deselectAll()
    }

    /// "Open" with a folder or volume selected in the list, else "Save" or
    /// the options' label.
    public var actionButtonTitle: String {
        browser.selectedEntry?.isContainer == true ? "Open" : options.actionTitle("Save")
    }

    /// Whether the action button is enabled: with a folder selected, or a
    /// name in the field.
    public var isActionButtonEnabled: Bool {
        pendingReplacement == nil && (browser.selectedEntry?.isContainer == true || !fileName.isEmpty)
    }

    /// The action button, or Return. Opens a selected folder; else saves
    /// to the name: a folder of the name is opened, a file of the name has
    /// the host ask about replacing it unless the options say not to, and a
    /// new name ends the dialog.
    public mutating func save() throws(MacError) -> FilePickerStep<NavReplyRecord> {
        if let reply { return .finished(reply) }
        if let pendingReplacement { return .confirmReplace(pendingReplacement) }
        if let index = browser.selection.first, browser.selectedEntry?.isContainer == true {
            try browser.open(index)
            return .navigated
        }
        guard !fileName.isEmpty else { return .idle }
        switch try browser.saveTarget(named: fileName) {
        case .folder(let path):
            try browser.go(to: .folder(path))
            return .navigated
        case .existingFile(let spec):
            if options.flags.contains(.dontConfirmReplacement) {
                return finish(NavReplyRecord(isValid: true, isReplacing: true, selection: [spec]))
            }
            pendingReplacement = spec
            return .confirmReplace(spec)
        case .new(let spec):
            return finish(NavReplyRecord(isValid: true, selection: [spec]))
        }
    }

    /// The answer to the replace alert: Replace ends the dialog with
    /// `isReplacing` set, Cancel goes back to it. paramErr when nothing was
    /// asked.
    public mutating func confirmReplace(_ replace: Bool) throws(MacError) -> FilePickerStep<NavReplyRecord> {
        guard let spec = pendingReplacement else { throw .parameter }
        pendingReplacement = nil
        guard replace else { return .idle }
        return finish(NavReplyRecord(isValid: true, isReplacing: true, selection: [spec]))
    }

    /// The New Folder button, after the host has asked for a name.
    public mutating func newFolder(named name: String) throws(MacError) -> FilePickerStep<NavReplyRecord> {
        try browser.makeFolder(named: name)
        return .navigated
    }

    /// The cancel button, Escape or Command-period.
    @discardableResult
    public mutating func cancel() -> FilePickerStep<NavReplyRecord> {
        pendingReplacement = nil
        return finish(.canceled)
    }

    private mutating func finish(_ reply: NavReplyRecord) -> FilePickerStep<NavReplyRecord> {
        if self.reply == nil { self.reply = reply }
        return .finished(self.reply ?? reply)
    }
}

/// NavChooseFolder's dialog: folders and volumes alone, one of which the
/// Choose button answers.
public struct NavChooseFolderDialog: Sendable {

    /// The list and where it is.
    public var browser: FileBrowser

    public var options: NavDialogOptions

    /// The reply, once the dialog is over.
    public private(set) var reply: NavReplyRecord?

    /// - Parameter filter: NavObjectFilterProc, asked of each folder: true
    ///   shows it, false lists it dimmed.
    public init(browser: FileBrowser, options: NavDialogOptions = NavDialogOptions(), filter: FileBrowserFilter? = nil) {
        var browser = browser
        browser.allowsMultipleSelection = false
        browser.types = nil
        browser.files = .hidden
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

    /// The folder Choose would answer: the selected one, else the one being
    /// looked at; nothing on the desktop with nothing selected.
    public var target: FileSpec? {
        if let selected = browser.selectedEntry { return selected.spec }
        guard case .folder(let path) = browser.location else { return nil }
        if let volume = browser.volumes.first(where: { $0.rootPath == path }) {
            return FileSpec(volume: volume.reference, parent: .rootParent, name: PascalString(volume.name) ?? "")
        }
        return browser.fileSystem.spec(forPath: path)
    }

    /// Whether Choose is enabled.
    public var isActionButtonEnabled: Bool { target != nil }

    /// Whether the Open button is enabled: with a folder or volume
    /// selected.
    public var isOpenButtonEnabled: Bool { browser.selectedEntry != nil }

    /// The Open button, or a double click: shows what's in the selected
    /// folder.
    public mutating func open() throws(MacError) -> FilePickerStep<NavReplyRecord> {
        if let reply { return .finished(reply) }
        guard let index = browser.selection.first else { return .idle }
        try browser.open(index)
        return .navigated
    }

    /// The Choose button: ends the dialog with the target.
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

/// NavAskSaveChangesAction: why the program asks.
public enum NavAskSaveChangesAction: UInt32, Hashable, Sendable {
    /// kNavSaveChangesOther.
    case other = 0
    /// kNavSaveChangesClosingDocument.
    case closingDocument = 1
    /// kNavSaveChangesQuittingApplication.
    case quittingApplication = 2
}

/// NavAskSaveChangesResult: the button that ended the alert.
public enum NavAskSaveChangesResult: UInt32, Hashable, Sendable {
    /// kNavAskSaveChangesSave.
    case save = 1
    /// kNavAskSaveChangesCancel.
    case cancel = 2
    /// kNavAskSaveChangesDontSave.
    case dontSave = 3
}

/// NavAskSaveChanges' alert: three buttons, and what it asks.
public struct NavAskSaveChangesAlert: Hashable, Sendable {

    public var action: NavAskSaveChangesAction

    /// The options' savedFileName: the document asked about.
    public var documentName: String

    /// The options' clientName.
    public var clientName: String

    /// The answer, once a button has ended the alert.
    public private(set) var result: NavAskSaveChangesResult?

    public init(action: NavAskSaveChangesAction, options: NavDialogOptions = NavDialogOptions()) {
        self.action = action
        documentName = options.savedFileName
        clientName = options.clientName
    }

    /// What the alert asks.
    public var message: String {
        let document = "Save changes to the document “\(documentName)”"
        switch action {
        case .closingDocument: return document + " before closing?"
        case .quittingApplication: return document + " before quitting?"
        case .other: return document + "?"
        }
    }

    /// The buttons from left to right, as the alert lays them out: Don't
    /// Save apart at the left, Cancel, and Save the default at the right.
    public static var buttons: [(title: String, result: NavAskSaveChangesResult)] {
        [("Don’t Save", .dontSave), ("Cancel", .cancel), ("Save", .save)]
    }

    /// Return and Enter.
    public static var defaultResult: NavAskSaveChangesResult { .save }

    /// Escape and Command-period.
    public static var cancelResult: NavAskSaveChangesResult { .cancel }

    /// A button, or its key, ends the alert; the first answer stands.
    @discardableResult
    public mutating func answer(_ result: NavAskSaveChangesResult) -> NavAskSaveChangesResult {
        if self.result == nil { self.result = result }
        return self.result ?? result
    }

    /// The key that presses a button: Return and Enter save, Escape
    /// cancels, and Command-D is Don't Save.
    public static func result(forKey character: Character, command: Bool = false) -> NavAskSaveChangesResult? {
        switch character {
        case "\r", "\u{3}": return .save
        case "\u{1B}": return .cancel
        case ".": return command ? .cancel : nil
        case "d", "D": return command ? .dontSave : nil
        default: return nil
        }
    }
}
