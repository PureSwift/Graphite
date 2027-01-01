// The Standard File Package's dialogs as the program sees them: the item
// numbers a dialog hook is called with, the pseudo-items it can answer to
// make the dialog act, and System 7's two item lists ('DITL' -6042 and
// -6043) with their rectangles. A host draws the items; the file list, the
// path pop-up and the volume's name are user items it fills from a
// `FileBrowser`.

import GraphiteCore
import GraphiteDialogs

/// The items of System 7's dialogs: StandardGetFile's and
/// CustomGetFile's first nine, StandardPutFile's and CustomPutFile's all
/// twelve. A custom dialog's own items are numbered after them.
public enum StandardFileItem {
    /// sfItemOpenButton: Open, or Save.
    public static var openButton: Int16 { 1 }
    /// sfItemCancelButton.
    public static var cancelButton: Int16 { 2 }
    /// sfItemBalloonHelp.
    public static var balloonHelp: Int16 { 3 }
    /// sfItemVolumeUser: the volume's icon and name.
    public static var volumeUser: Int16 { 4 }
    /// sfItemEjectButton.
    public static var ejectButton: Int16 { 5 }
    /// sfItemDesktopButton.
    public static var desktopButton: Int16 { 6 }
    /// sfItemFileListUser: the list of files.
    public static var fileListUser: Int16 { 7 }
    /// sfItemPopUpMenuUser: the path pop-up menu.
    public static var popUpMenuUser: Int16 { 8 }
    /// sfItemDividerLinePict.
    public static var dividerLinePicture: Int16 { 9 }
    /// sfItemFileNameTextEdit: the name to save as.
    public static var fileNameTextEdit: Int16 { 10 }
    /// sfItemPromptStaticText: "Save as:".
    public static var promptStaticText: Int16 { 11 }
    /// sfItemNewFolderUser: the New Folder button.
    public static var newFolderUser: Int16 { 12 }
}

/// The pseudo-items: what a dialog hook is called with that is no item,
/// and what it answers to have Standard File do something.
public enum StandardFileHook {
    /// sfHookFirstCall: before the dialog is shown.
    public static var firstCall: Int16 { -1 }
    /// sfHookLastCall: after it is hidden.
    public static var lastCall: Int16 { -2 }
    /// sfHookCharOffset: a key, its character added to this.
    public static var characterOffset: Int16 { 0x1000 }
    /// sfHookNullEvent.
    public static var nullEvent: Int16 { 100 }
    /// sfHookRebuildList: read the folder again.
    public static var rebuildList: Int16 { 101 }
    /// sfHookFolderPopUp: the path pop-up was clicked.
    public static var folderPopUp: Int16 { 102 }
    /// sfHookOpenFolder: open the selected folder or volume.
    public static var openFolder: Int16 { 103 }
    /// sfHookOpenAlias.
    public static var openAlias: Int16 { 104 }
    /// sfHookGoToDesktop.
    public static var goToDesktop: Int16 { 105 }
    /// sfHookGoToAliasTarget.
    public static var goToAliasTarget: Int16 { 106 }
    /// sfHookGoToParent.
    public static var goToParent: Int16 { 107 }
    /// sfHookGoToNextDrive.
    public static var goToNextDrive: Int16 { 108 }
    /// sfHookGoToPrevDrive.
    public static var goToPreviousDrive: Int16 { 109 }
    /// sfHookChangeSelection: the hook changed the reply's file.
    public static var changeSelection: Int16 { 110 }
    /// sfHookSetActiveOffset: make an item the keyboard's target, its
    /// number added to this.
    public static var setActiveOffset: Int16 { 200 }
}

/// The items of the dialogs before System 7, SFGetFile's and SFPutFile's
/// ('DLOG' -4000 and -3999), which a dlgHook written for them is called
/// with.
public enum LegacyStandardFileItem {
    /// getDlgID.
    public static var getDialogID: Int16 { -4000 }
    /// putDlgID.
    public static var putDialogID: Int16 { -3999 }

    /// getOpen.
    public static var getOpen: Int16 { 1 }
    /// getCancel.
    public static var getCancel: Int16 { 3 }
    /// getEject.
    public static var getEject: Int16 { 5 }
    /// getDrive: the next volume.
    public static var getDrive: Int16 { 6 }
    /// getNmList: the list of files.
    public static var getNameList: Int16 { 7 }
    /// getScroll: the list's scroll bar.
    public static var getScroll: Int16 { 8 }

    /// putSave.
    public static var putSave: Int16 { 1 }
    /// putCancel.
    public static var putCancel: Int16 { 2 }
    /// putEject.
    public static var putEject: Int16 { 5 }
    /// putDrive: the next volume.
    public static var putDrive: Int16 { 6 }
    /// putName: the name to save as.
    public static var putName: Int16 { 7 }
}

/// A Standard File dialog box: its resource ID, its size and its items,
/// numbered from 1 in order.
public struct StandardFileLayout: Sendable {

    /// The 'DLOG' and 'DITL' resources' ID.
    public var dialogID: Int16

    /// The box, with its top left at the origin.
    public var bounds: Rect

    /// The items, in the dialog's local coordinates; item 1 is first.
    public var items: [DialogItem]

    public init(dialogID: Int16, bounds: Rect, items: [DialogItem]) {
        self.dialogID = dialogID
        self.bounds = bounds
        self.items = items
    }

    /// The item of a number, as the Dialog Manager numbers them.
    public func item(_ number: Int16) -> DialogItem? {
        items.indices.contains(Int(number) - 1) ? items[Int(number) - 1] : nil
    }

    /// The number of the item a point is in, the last such first, as
    /// FindDialogItem looks; nil for none.
    public func item(at point: Point) -> Int16? {
        items.lastIndex { $0.bounds.width > 0 && $0.contains(point) }.map { Int16($0 + 1) }
    }

    /// sfGetDialogID.
    public static var getDialogID: Int16 { -6042 }

    /// sfPutDialogID.
    public static var putDialogID: Int16 { -6043 }

    /// The 'PICT' the divider between the buttons draws.
    public static var dividerPictureID: Int16 { 11 }

    /// The height of a row of the file list.
    public static var rowHeight: Int16 { 16 }

    /// The width of the list's scroll bar, inside its right edge.
    public static var scrollBarWidth: Int16 { 15 }

    /// StandardGetFile's dialog: 'DITL' -6042.
    public static var getFile: StandardFileLayout {
        StandardFileLayout(dialogID: getDialogID, bounds: Rect(top: 0, left: 0, bottom: 166, right: 344), items: [
            DialogItem(bounds: Rect(top: 135, left: 252, bottom: 155, right: 332), kind: .button, text: "Open"),
            DialogItem(bounds: Rect(top: 104, left: 252, bottom: 124, right: 332), kind: .button, text: "Cancel"),
            DialogItem(bounds: .zero, kind: .helpItem, resourceID: getDialogID, isEnabled: false),
            DialogItem(bounds: Rect(top: 8, left: 235, bottom: 24, right: 337), kind: .userItem),
            DialogItem(bounds: Rect(top: 32, left: 252, bottom: 52, right: 332), kind: .button, text: "Eject"),
            DialogItem(bounds: Rect(top: 60, left: 252, bottom: 80, right: 332), kind: .button, text: "Desktop"),
            DialogItem(bounds: Rect(top: 29, left: 12, bottom: 159, right: 230), kind: .userItem),
            DialogItem(bounds: Rect(top: 6, left: 12, bottom: 25, right: 230), kind: .userItem),
            DialogItem(bounds: Rect(top: 91, left: 251, bottom: 92, right: 333), kind: .picture,
                       resourceID: dividerPictureID, isEnabled: false),
        ])
    }

    /// StandardPutFile's dialog: 'DITL' -6043.
    public static func putFile(prompt: PascalString = "Save as:", fileName: PascalString = "") -> StandardFileLayout {
        StandardFileLayout(dialogID: putDialogID, bounds: Rect(top: 0, left: 0, bottom: 188, right: 344), items: [
            DialogItem(bounds: Rect(top: 161, left: 252, bottom: 181, right: 332), kind: .button, text: "Save"),
            DialogItem(bounds: Rect(top: 130, left: 252, bottom: 150, right: 332), kind: .button, text: "Cancel"),
            DialogItem(bounds: .zero, kind: .helpItem, resourceID: putDialogID, isEnabled: false),
            DialogItem(bounds: Rect(top: 8, left: 235, bottom: 24, right: 337), kind: .userItem),
            DialogItem(bounds: Rect(top: 32, left: 252, bottom: 52, right: 332), kind: .button, text: "Eject"),
            DialogItem(bounds: Rect(top: 60, left: 252, bottom: 80, right: 332), kind: .button, text: "Desktop"),
            DialogItem(bounds: Rect(top: 29, left: 12, bottom: 127, right: 230), kind: .userItem),
            DialogItem(bounds: Rect(top: 6, left: 12, bottom: 25, right: 230), kind: .userItem),
            DialogItem(bounds: Rect(top: 119, left: 250, bottom: 120, right: 334), kind: .picture,
                       resourceID: dividerPictureID, isEnabled: false),
            DialogItem(bounds: Rect(top: 157, left: 15, bottom: 173, right: 227), kind: .editText, text: fileName),
            DialogItem(bounds: Rect(top: 136, left: 15, bottom: 152, right: 227), kind: .staticText, text: prompt,
                       isEnabled: false),
            DialogItem(bounds: Rect(top: 88, left: 252, bottom: 108, right: 332), kind: .userItem),
        ])
    }

    /// The rows of the file list that show at once.
    public var visibleRows: Int {
        guard let list = item(StandardFileItem.fileListUser) else { return 0 }
        return list.bounds.height / Int(Self.rowHeight)
    }

    /// The rectangle of a row of the file list, scrolled so that `top` is
    /// the first row showing; nil for a row that doesn't show.
    public func rowBounds(_ row: Int, top: Int = 0) -> Rect? {
        guard let list = item(StandardFileItem.fileListUser)?.bounds, row >= top, row - top < visibleRows else { return nil }
        let y = list.top + Int16(row - top) * Self.rowHeight
        return Rect(top: y, left: list.left, bottom: y + Self.rowHeight, right: list.right - Self.scrollBarWidth)
    }

    /// The row of the file list a point is in, whether or not the list has
    /// that many.
    public func row(at point: Point, top: Int = 0) -> Int? {
        guard let list = item(StandardFileItem.fileListUser)?.bounds, list.contains(point),
              point.h < list.right - Self.scrollBarWidth else { return nil }
        let row = (Int(point.v) - Int(list.top)) / Int(Self.rowHeight)
        return row < visibleRows ? top + row : nil
    }
}
