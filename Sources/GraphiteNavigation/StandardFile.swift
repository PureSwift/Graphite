// The Standard File Package: StandardGetFile and CustomGetFile's dialog,
// StandardPutFile and CustomPutFile's, and through them SFGetFile's and
// SFPutFile's. Each is a `FileBrowser` with the dialog's buttons: what the
// default button says and whether it is enabled, what a hit on an item
// does, and the reply when the dialog ends. The host draws the dialog and
// turns events into these calls.

import GraphiteCore
import GraphiteFiles

/// StandardFileReply: what a Standard File dialog answers.
public struct StandardFileReply: Hashable, Sendable {

    /// sfGood: false when the user canceled, and nothing else means
    /// anything.
    public var isGood: Bool

    /// sfReplacing: the file to save exists, and the user agreed to replace
    /// it.
    public var isReplacing: Bool

    /// sfType: the chosen file's type; zero from a save dialog.
    public var type: FourCharCode

    /// sfFile: the file chosen, or the file to save.
    public var file: FileSpec

    /// sfScript: the script of the file's name.
    public var script: Int16

    /// sfFlags: the chosen file's Finder flags.
    public var finderFlags: UInt16

    /// sfIsFolder: the item is a folder, as only a custom dialog's hook
    /// has it be.
    public var isFolder: Bool

    /// sfIsVolume: the item is a volume.
    public var isVolume: Bool

    public init(isGood: Bool, isReplacing: Bool = false, type: FourCharCode = FourCharCode(0), file: FileSpec,
                script: Int16 = ScriptManager.romanScript, finderFlags: UInt16 = 0, isFolder: Bool = false,
                isVolume: Bool = false) {
        self.isGood = isGood
        self.isReplacing = isReplacing
        self.type = type
        self.file = file
        self.script = script
        self.finderFlags = finderFlags
        self.isFolder = isFolder
        self.isVolume = isVolume
    }

    /// The reply of a canceled dialog.
    public static var canceled: StandardFileReply {
        StandardFileReply(isGood: false, file: FileSpec(volume: 0, parent: DirectoryID(0), name: ""))
    }

    /// The reply that chooses a row of the list.
    public init(choosing entry: FileBrowserEntry) {
        self.init(isGood: true, type: entry.type, file: entry.spec, finderFlags: entry.finderFlags,
                  isFolder: entry.kind == .folder, isVolume: entry.kind == .volume)
    }
}

/// SFReply: what SFGetFile and SFPutFile answer, a file by its name in a
/// working directory.
public struct LegacyStandardFileReply: Hashable, Sendable {

    /// good.
    public var isGood: Bool

    /// fType.
    public var type: FourCharCode

    /// vRefNum: the working directory the file is in, or its volume.
    public var volume: Int16

    /// version: always zero.
    public var version: Int16

    /// fName.
    public var name: PascalString

    public init(isGood: Bool, type: FourCharCode = FourCharCode(0), volume: Int16 = 0, version: Int16 = 0,
                name: PascalString = "") {
        self.isGood = isGood
        self.type = type
        self.volume = volume
        self.version = version
        self.name = name
    }

    /// The old reply of a new one. The host opens a working directory for
    /// the file's folder (`reply.file.parent`) and gives its reference
    /// number here; by default the reply names the volume alone.
    public init(_ reply: StandardFileReply, workingDirectory: Int16? = nil) {
        self.init(isGood: reply.isGood, type: reply.type, volume: reply.isGood ? workingDirectory ?? reply.file.volume : 0,
                  name: reply.isGood ? reply.file.name : "")
    }
}

/// What a call on a file picker came to.
public enum FilePickerStep<Reply: Hashable & Sendable>: Hashable, Sendable {
    /// Nothing the host needs to draw again.
    case idle
    /// The list shows another place, or the same one read again.
    case navigated
    /// The file to save exists: the host asks whether to replace it and
    /// answers with `confirmReplace`.
    case confirmReplace(FileSpec)
    /// The dialog is over.
    case finished(Reply)
}

/// A dialog hook, as far as a model has one: called with each item hit
/// before the dialog acts on it, it answers the item to act on instead —
/// the same item, another, or a pseudo-item of `StandardFileHook`.
public typealias StandardFileDialogHook = @Sendable (_ item: Int16, _ browser: FileBrowser) -> Int16

/// StandardGetFile's dialog, and CustomGetFile's.
public struct StandardGetFileDialog: Sendable {

    /// The list and where it is. Navigate and select through it.
    public var browser: FileBrowser

    /// The dialog's box and items.
    public var layout: StandardFileLayout

    public var dialogHook: StandardFileDialogHook?

    /// The reply, once the dialog is over.
    public private(set) var reply: StandardFileReply?

    /// - Parameters:
    ///   - types: SFTypeList: at most four types, or nil for every file, as
    ///     a numTypes of -1 asks. paramErr for more than four.
    ///   - filter: asked of each file the type list lets through; true
    ///     shows it.
    public init(browser: FileBrowser, types: [FourCharCode]? = nil, filter: FileBrowserFilter? = nil,
                layout: StandardFileLayout = .getFile, dialogHook: StandardFileDialogHook? = nil) throws(MacError) {
        guard (types?.count ?? 0) <= Self.maximumTypes else { throw .parameter }
        var browser = browser
        browser.allowsMultipleSelection = false
        browser.files = .enabled
        browser.types = types
        browser.filter = filter
        self.browser = browser
        self.layout = layout
        self.dialogHook = dialogHook
    }

    /// The types an SFTypeList holds.
    public static var maximumTypes: Int { 4 }

    /// Whether the dialog is over.
    public var isFinished: Bool { reply != nil }

    /// "Open", whatever is selected.
    public var defaultButtonTitle: String { "Open" }

    /// Whether Open is enabled: with a row selected.
    public var isDefaultButtonEnabled: Bool { browser.selectedEntry != nil }

    /// The Open button, or Return: opens a selected folder or volume, ends
    /// the dialog with a selected file.
    public mutating func open() throws(MacError) -> FilePickerStep<StandardFileReply> {
        if let reply { return .finished(reply) }
        guard let index = browser.selection.first, let entry = browser.selectedEntry else { return .idle }
        if entry.isContainer {
            try browser.open(index)
            return .navigated
        }
        return finish(StandardFileReply(choosing: entry))
    }

    /// A double click on a row: selects it and opens it.
    public mutating func doubleClick(_ index: Int) throws(MacError) -> FilePickerStep<StandardFileReply> {
        try browser.select(index)
        return try open()
    }

    /// Ends the dialog with the selected row whatever it is, a folder or a
    /// volume too: what a custom dialog's hook does for a "Select Folder"
    /// button. paramErr with nothing selected.
    public mutating func chooseSelection() throws(MacError) -> FilePickerStep<StandardFileReply> {
        guard let entry = browser.selectedEntry else { throw .parameter }
        return finish(StandardFileReply(choosing: entry))
    }

    /// The Cancel button, Escape or Command-period.
    @discardableResult
    public mutating func cancel() -> FilePickerStep<StandardFileReply> {
        finish(.canceled)
    }

    private mutating func finish(_ reply: StandardFileReply) -> FilePickerStep<StandardFileReply> {
        if self.reply == nil { self.reply = reply }
        return .finished(self.reply ?? reply)
    }

    /// A hit on an item, or a pseudo-item from a hook: the hook is asked
    /// first, then the dialog acts.
    public mutating func hit(_ item: Int16) throws(MacError) -> FilePickerStep<StandardFileReply> {
        if let reply { return .finished(reply) }
        let item = dialogHook?(item, browser) ?? item
        switch item {
        case StandardFileItem.openButton: return try open()
        case StandardFileItem.cancelButton: return cancel()
        default: return try browser.standardFileHit(item)
        }
    }
}

/// StandardPutFile's dialog, and CustomPutFile's.
public struct StandardPutFileDialog: Sendable {

    /// The list and where it is: folders to open, files dimmed.
    public var browser: FileBrowser

    /// The dialog's box and items.
    public var layout: StandardFileLayout

    public var dialogHook: StandardFileDialogHook?

    /// The prompt above the name: "Save as:".
    public var prompt: String

    /// The name in the text field. Set it with `setFileName`.
    public private(set) var fileName: String

    /// The file the host is asking about replacing.
    public private(set) var pendingReplacement: FileSpec?

    /// The reply, once the dialog is over.
    public private(set) var reply: StandardFileReply?

    /// - Parameter defaultName: the name the field starts with; bdNamErr if
    ///   it couldn't be a file's.
    public init(browser: FileBrowser, prompt: String = "Save as:", defaultName: String = "",
                dialogHook: StandardFileDialogHook? = nil) throws(MacError) {
        if !defaultName.isEmpty { _ = try FileBrowser.validatedFileName(defaultName) }
        var browser = browser
        browser.allowsMultipleSelection = false
        browser.types = nil
        browser.files = .dimmed
        self.browser = browser
        self.prompt = prompt
        fileName = defaultName
        layout = .putFile(prompt: PascalString(prompt) ?? "Save as:", fileName: PascalString(defaultName) ?? "")
        self.dialogHook = dialogHook
    }

    /// Whether the dialog is over.
    public var isFinished: Bool { reply != nil }

    /// Changes the name in the field, as typing does, and takes the
    /// selection off the list. bdNamErr, and the name stays, for one longer
    /// than 31 characters or with a colon: the field doesn't take them.
    public mutating func setFileName(_ name: String) throws(MacError) {
        if !name.isEmpty { _ = try FileBrowser.validatedFileName(name) }
        fileName = name
        browser.deselectAll()
    }

    /// "Open" with a folder or volume selected in the list, else "Save".
    public var defaultButtonTitle: String { browser.selectedEntry?.isContainer == true ? "Open" : "Save" }

    /// Whether the default button is enabled: with a folder selected, or a
    /// name in the field.
    public var isDefaultButtonEnabled: Bool {
        pendingReplacement == nil && (browser.selectedEntry?.isContainer == true || !fileName.isEmpty)
    }

    /// The text of the alert that asks about replacing a file.
    public var replacePrompt: String? {
        pendingReplacement.map { "Replace existing “\($0.name.string)” ?" }
    }

    /// The default button, or Return. Opens a selected folder; else saves
    /// to the name: a folder of the name is opened, a file of the name has
    /// the host ask about replacing it, and a new name ends the dialog.
    public mutating func save() throws(MacError) -> FilePickerStep<StandardFileReply> {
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
            pendingReplacement = spec
            return .confirmReplace(spec)
        case .new(let spec):
            return finish(StandardFileReply(isGood: true, file: spec))
        }
    }

    /// The answer to the replace alert: Replace ends the dialog with
    /// sfReplacing set, Cancel goes back to it. paramErr when nothing was
    /// asked.
    public mutating func confirmReplace(_ replace: Bool) throws(MacError) -> FilePickerStep<StandardFileReply> {
        guard let spec = pendingReplacement else { throw .parameter }
        pendingReplacement = nil
        guard replace else { return .idle }
        return finish(StandardFileReply(isGood: true, isReplacing: true, file: spec))
    }

    /// A double click on a row: opens a folder or a volume.
    public mutating func doubleClick(_ index: Int) throws(MacError) -> FilePickerStep<StandardFileReply> {
        try browser.select(index)
        return try save()
    }

    /// The New Folder button, after the host has asked for a name.
    public mutating func newFolder(named name: String) throws(MacError) -> FilePickerStep<StandardFileReply> {
        try browser.makeFolder(named: name)
        return .navigated
    }

    /// The Cancel button, Escape or Command-period.
    @discardableResult
    public mutating func cancel() -> FilePickerStep<StandardFileReply> {
        pendingReplacement = nil
        return finish(.canceled)
    }

    private mutating func finish(_ reply: StandardFileReply) -> FilePickerStep<StandardFileReply> {
        if self.reply == nil { self.reply = reply }
        return .finished(self.reply ?? reply)
    }

    /// A hit on an item, or a pseudo-item from a hook: the hook is asked
    /// first, then the dialog acts. New Folder needs a name, so its item
    /// does nothing here.
    public mutating func hit(_ item: Int16) throws(MacError) -> FilePickerStep<StandardFileReply> {
        if let reply { return .finished(reply) }
        let item = dialogHook?(item, browser) ?? item
        switch item {
        case StandardFileItem.openButton: return try save()
        case StandardFileItem.cancelButton: return cancel()
        default: return try browser.standardFileHit(item)
        }
    }
}

extension FileBrowser {

    /// What the items and pseudo-items that only move the list do.
    mutating func standardFileHit<Reply>(_ item: Int16) throws(MacError) -> FilePickerStep<Reply> {
        switch item {
        case StandardFileItem.ejectButton:
            guard canEject else { return .idle }
            try eject()
        case StandardFileItem.desktopButton, StandardFileHook.goToDesktop:
            guard canGoToDesktop else { return .idle }
            goToDesktop()
        case StandardFileHook.rebuildList:
            rebuild()
        case StandardFileHook.openFolder:
            guard let index = selection.first, selectedEntry?.isContainer == true else { return .idle }
            try open(index)
        case StandardFileHook.goToParent:
            guard canGoToParent else { return .idle }
            try goToParent()
        case StandardFileHook.goToNextDrive:
            try switchVolume(forward: true)
        case StandardFileHook.goToPreviousDrive:
            try switchVolume(forward: false)
        default:
            return .idle
        }
        return .navigated
    }
}
