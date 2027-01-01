// Navigation Services' file dialogs as a host draws them: the window's title
// and size and its items, as an item list the Dialog Manager can take. The
// system's own dialogs have no item numbers a program can count on, so the
// numbers and the rectangles here are this package's.

import GraphiteCore
import GraphiteDialogs

/// The items of a Navigation Services file dialog as this package lays them
/// out. The first five are in every dialog.
public enum NavDialogItem {
    /// Open, Save or Choose: the default button.
    public static var actionButton: Int16 { 1 }
    /// Cancel.
    public static var cancelButton: Int16 { 2 }
    /// The list of files, a user item the host fills from the browser.
    public static var fileList: Int16 { 3 }
    /// The path pop-up menu, a user item that shows the place being looked
    /// at.
    public static var pathPopUp: Int16 { 4 }
    /// The options' message, under the list; an empty rectangle with none.
    public static var message: Int16 { 5 }
    /// The Open button of a folder chooser, which shows what's in the
    /// selected folder.
    public static var openButton: Int16 { 6 }
    /// The New Folder button of a save dialog.
    public static var newFolderButton: Int16 { 6 }
    /// The label of a save dialog's name field.
    public static var fileNameLabel: Int16 { 7 }
    /// A save dialog's name field.
    public static var fileName: Int16 { 8 }
}

/// The items of the box that asks for a new folder's name.
public enum NavNewFolderItem {
    /// Create: the default button.
    public static var createButton: Int16 { 1 }
    /// Cancel.
    public static var cancelButton: Int16 { 2 }
    /// The label of the name field.
    public static var nameLabel: Int16 { 3 }
    /// The name field.
    public static var name: Int16 { 4 }
}

/// A Navigation Services file dialog's window: its title, its size and its
/// items, numbered from 1 in order.
public struct NavDialogLayout: Sendable {

    /// The window's title.
    public var title: String

    /// The window's content, with its top left at the origin.
    public var bounds: Rect

    /// The items, in the window's local coordinates; item 1 is first.
    public var items: [DialogItem]

    public init(title: String, bounds: Rect, items: [DialogItem]) {
        self.title = title
        self.bounds = bounds
        self.items = items
    }

    /// The item of a number, as the Dialog Manager numbers them.
    public func item(_ number: Int16) -> DialogItem? {
        items.indices.contains(Int(number) - 1) ? items[Int(number) - 1] : nil
    }

    /// The items as an item list, for a 'DITL' resource's bytes.
    public var itemList: DialogItemList { DialogItemList(items: items) }

    /// The height of a row of the file list.
    public static var rowHeight: Int16 { 16 }

    /// The width of the list's scroll bar, inside its right edge.
    public static var scrollBarWidth: Int16 { 15 }

    /// The rows of the file list that show at once.
    public var visibleRows: Int {
        guard let list = item(NavDialogItem.fileList) else { return 0 }
        return list.bounds.height / Int(Self.rowHeight)
    }

    /// NavGetFile's window.
    public static func getFile(_ dialog: NavGetFileDialog) -> NavDialogLayout {
        make(title: dialog.options.windowTitle(standard: "Open"), action: dialog.actionButtonTitle, options: dialog.options)
    }

    /// NavChooseFolder's window: the Open button is beside the list's foot.
    public static func chooseFolder(_ dialog: NavChooseFolderDialog) -> NavDialogLayout {
        make(title: dialog.options.windowTitle(standard: "Choose a Folder"), action: dialog.actionButtonTitle,
             options: dialog.options, secondButton: "Open")
    }

    /// NavPutFile's window: the name field is under the list, and the New
    /// Folder button beside the list's foot.
    public static func putFile(_ dialog: NavPutFileDialog) -> NavDialogLayout {
        make(title: dialog.options.windowTitle(standard: "Save"), action: dialog.actionButtonTitle, options: dialog.options,
             secondButton: "New Folder", fileName: dialog.fileName)
    }

    /// NavChooseObject's window, with an Open button as a folder chooser's.
    public static func chooseObject(_ dialog: NavChooseObjectDialog) -> NavDialogLayout {
        make(title: dialog.options.windowTitle(standard: "Choose an Object"), action: dialog.actionButtonTitle,
             options: dialog.options, secondButton: "Open")
    }

    /// NavChooseVolume's window: the list and the two buttons.
    public static func chooseVolume(_ dialog: NavChooseVolumeDialog) -> NavDialogLayout {
        make(title: dialog.options.windowTitle(standard: "Choose a Volume"), action: dialog.actionButtonTitle,
             options: dialog.options)
    }

    /// NavNewFolder's window: the new folder's name is in a field under the
    /// list, where a save dialog has the file's.
    public static func newFolder(_ dialog: NavNewFolderDialog) -> NavDialogLayout {
        make(title: dialog.options.windowTitle(standard: "New Folder"), action: dialog.actionButtonTitle,
             options: dialog.options, fileName: dialog.folderName)
    }

    /// The box a save dialog's New Folder button shows, to ask for the
    /// folder's name: `NavNewFolderItem`'s items.
    public static func newFolderName(suggested name: String = "untitled folder") -> NavDialogLayout {
        NavDialogLayout(title: "New Folder", bounds: Rect(top: 0, left: 0, bottom: 106, right: 300), items: [
            DialogItem(bounds: Rect(top: 74, left: 208, bottom: 94, right: 288), kind: .button, text: "Create"),
            DialogItem(bounds: Rect(top: 74, left: 116, bottom: 94, right: 196), kind: .button, text: "Cancel"),
            DialogItem(bounds: Rect(top: 12, left: 12, bottom: 28, right: 288), kind: .staticText, text: "Name of new folder:",
                       isEnabled: false),
            DialogItem(bounds: Rect(top: 38, left: 15, bottom: 54, right: 285), kind: .editText, text: lossy(name)),
        ])
    }

    private static func make(title: String, action: String, options: NavDialogOptions, secondButton: String? = nil,
                             fileName: String? = nil) -> NavDialogLayout {
        let margin: Int16 = 12, width: Int16 = 420, rows: Int16 = 10
        let listBottom = 38 + rows * rowHeight + 2
        var top = listBottom + 8
        // The banner is under the list, and takes no room when there is none.
        var banner = Rect(top: top, left: margin, bottom: top, right: width - margin)
        if !options.message.isEmpty {
            banner.bottom = top + 16
            top += 24
        }
        var nameItems: [DialogItem] = []
        if let fileName {
            nameItems = [
                DialogItem(bounds: Rect(top: top, left: margin, bottom: top + 16, right: 64), kind: .staticText, text: "Name:",
                           isEnabled: false),
                DialogItem(bounds: Rect(top: top, left: 72, bottom: top + 16, right: width - margin - 3), kind: .editText,
                           text: lossy(fileName)),
            ]
            top += 28
        }
        var items = [
            DialogItem(bounds: Rect(top: top, left: width - margin - 80, bottom: top + 20, right: width - margin), kind: .button,
                       text: lossy(action)),
            DialogItem(bounds: Rect(top: top, left: width - margin - 172, bottom: top + 20, right: width - margin - 92),
                       kind: .button, text: lossy(options.cancelButtonTitle)),
            DialogItem(bounds: Rect(top: 38, left: margin, bottom: listBottom, right: width - margin), kind: .userItem),
            DialogItem(bounds: Rect(top: 10, left: margin, bottom: 30, right: 250), kind: .userItem),
            DialogItem(bounds: banner, kind: .staticText, text: lossy(options.message), isEnabled: false),
        ]
        if let secondButton {
            items.append(DialogItem(bounds: Rect(top: top, left: margin, bottom: top + 20, right: margin + 100), kind: .button,
                                    text: lossy(secondButton)))
        } else if fileName != nil {
            items.append(DialogItem(bounds: .zero, kind: .userItem, isEnabled: false))
        }
        items += nameItems
        return NavDialogLayout(title: title, bounds: Rect(top: 0, left: 0, bottom: top + 20 + margin, right: width), items: items)
    }

    /// Text as an item keeps it: Mac OS Roman, cut to what a Pascal string
    /// holds, with a question mark for a character the encoding lacks.
    private static func lossy(_ text: String) -> PascalString {
        PascalString(bytes: text.map { MacRoman.byte($0) ?? UInt8(ascii: "?") })
    }
}

public extension NavDialogOptions {

    /// A file dialog's title: the options' own, else the standard one, with
    /// the program's name after it where the options give one.
    func windowTitle(standard: String) -> String {
        if !windowTitle.isEmpty { return windowTitle }
        return clientName.isEmpty ? standard : "\(standard): \(clientName)"
    }
}
