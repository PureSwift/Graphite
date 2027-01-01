// Navigation Services' alerts as a standard alert takes them: a message,
// an explanation, and up to three buttons, each of which is a user action.
// The Save Changes alert, the Discard Changes alert of Revert, and the
// Review Changes alert of quitting with several unsaved documents.

/// NavUserAction: how the user ended a dialog.
public enum NavUserAction: UInt32, Hashable, Sendable {
    /// kNavUserActionNone: still running, or ended by the program.
    case none = 0
    /// kNavUserActionCancel.
    case cancel = 1
    /// kNavUserActionOpen.
    case open = 2
    /// kNavUserActionSaveAs.
    case saveAs = 3
    /// kNavUserActionChoose.
    case choose = 4
    /// kNavUserActionNewFolder.
    case newFolder = 5
    /// kNavUserActionSaveChanges.
    case saveChanges = 6
    /// kNavUserActionDontSaveChanges.
    case dontSaveChanges = 7
    /// kNavUserActionDiscardChanges.
    case discardChanges = 8
    /// kNavUserActionReviewDocuments.
    case reviewDocuments = 9
    /// kNavUserActionDiscardDocuments.
    case discardDocuments = 10

    /// What NavAskSaveChanges answers for this action of its alert.
    public var saveChangesResult: NavAskSaveChangesResult? {
        switch self {
        case .saveChanges: return .save
        case .cancel: return .cancel
        case .dontSaveChanges: return .dontSave
        default: return nil
        }
    }

    /// What NavAskDiscardChanges answers for this action of its alert.
    public var discardChangesResult: NavAskDiscardChangesResult? {
        switch self {
        case .discardChanges: return .discard
        case .cancel: return .cancel
        default: return nil
        }
    }
}

/// NavAskDiscardChangesResult: the button that ended the Discard Changes
/// alert.
public enum NavAskDiscardChangesResult: UInt32, Hashable, Sendable {
    /// kNavAskDiscardChanges.
    case discard = 1
    /// kNavAskDiscardChangesCancel.
    case cancel = 2
}

/// One of an alert's buttons: its title and the action it stands for.
public struct NavAlertButton: Hashable, Sendable {

    public var title: String

    public var action: NavUserAction

    public init(title: String, action: NavUserAction) {
        self.title = title
        self.action = action
    }
}

/// One of Navigation Services' alerts, ready for a standard alert.
public struct NavAlert: Hashable, Sendable {

    /// What the alert asks.
    public var message: String

    /// The smaller text under it: what the choice costs.
    public var explanation: String

    /// The button Return and Enter press.
    public var defaultButton: NavAlertButton

    /// The button Escape and Command-period press.
    public var cancelButton: NavAlertButton

    /// The third button, apart at the left.
    public var otherButton: NavAlertButton?

    public init(message: String, explanation: String = "", defaultButton: NavAlertButton,
                cancelButton: NavAlertButton = NavAlertButton(title: "Cancel", action: .cancel), otherButton: NavAlertButton? = nil) {
        self.message = message
        self.explanation = explanation
        self.defaultButton = defaultButton
        self.cancelButton = cancelButton
        self.otherButton = otherButton
    }

    /// The alert a save dialog shows when the name is a file's already:
    /// Replace, which goes on with the save, and Cancel, which goes back to
    /// the dialog.
    public static func replaceFile(named name: String) -> NavAlert {
        NavAlert(message: "“\(name)” already exists. Do you want to replace it?",
                 explanation: "Replacing it will overwrite what it holds now.",
                 defaultButton: NavAlertButton(title: "Replace", action: .saveAs))
    }

    /// The Save Changes alert: Save, Cancel and Don't Save. A message of
    /// the program's own, NavCustomAskSaveChanges' or the creation
    /// options', stands in place of the question about the document.
    public static func saveChanges(action: NavAskSaveChangesAction, documentName: String, customMessage: String = "") -> NavAlert {
        var asked = NavAskSaveChangesAlert(action: action)
        asked.documentName = documentName
        return NavAlert(message: customMessage.isEmpty ? asked.message : customMessage,
                        explanation: "If you don’t save, your changes will be lost.",
                        defaultButton: NavAlertButton(title: "Save", action: .saveChanges),
                        otherButton: NavAlertButton(title: "Don’t Save", action: .dontSaveChanges))
    }

    /// The Discard Changes alert, for going back to the saved document:
    /// Discard and Cancel.
    public static func discardChanges(documentName: String) -> NavAlert {
        NavAlert(message: "Discard the changes to the document “\(documentName)”?",
                 explanation: "The document will go back to the version last saved.",
                 defaultButton: NavAlertButton(title: "Discard", action: .discardChanges))
    }

    /// The Review Changes alert, for quitting with several unsaved
    /// documents: Review Changes, Cancel and Discard Changes. A count of
    /// zero is for a program that doesn't know how many there are.
    public static func reviewDocuments(count: Int) -> NavAlert {
        let documents = count > 0 ? "\(count) documents have" : "Some documents have"
        return NavAlert(message: "\(documents) unsaved changes. Review them before quitting?",
                        explanation: "If you don’t review them, all the changes will be lost.",
                        defaultButton: NavAlertButton(title: "Review Changes…", action: .reviewDocuments),
                        otherButton: NavAlertButton(title: "Discard Changes", action: .discardDocuments))
    }

    /// The action of the item a standard alert was ended with: 1 is the
    /// default button, 2 the cancel button and 3 the other one. Anything
    /// else, and 3 with no third button, is a cancel.
    public func action(forItem item: Int) -> NavUserAction {
        switch item {
        case 1: return defaultButton.action
        case 3: return otherButton?.action ?? cancelButton.action
        default: return cancelButton.action
        }
    }
}
