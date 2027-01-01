import Testing
import GraphiteNavigation

@Suite struct NavigationAlertsTests {

    @Test func saveChangesAsksAboutTheDocument() {
        let closing = NavAlert.saveChanges(action: .closingDocument, documentName: "Letter")
        #expect(closing.message == "Save changes to the document “Letter” before closing?")
        #expect(closing.defaultButton == NavAlertButton(title: "Save", action: .saveChanges))
        #expect(closing.cancelButton == NavAlertButton(title: "Cancel", action: .cancel))
        #expect(closing.otherButton == NavAlertButton(title: "Don’t Save", action: .dontSaveChanges))
        #expect(!closing.explanation.isEmpty)
        let quitting = NavAlert.saveChanges(action: .quittingApplication, documentName: "Letter")
        #expect(quitting.message == "Save changes to the document “Letter” before quitting?")
    }

    @Test func saveChangesTakesTheProgramsMessage() {
        let custom = NavAlert.saveChanges(action: .other, documentName: "Letter", customMessage: "Save before the timer runs out?")
        #expect(custom.message == "Save before the timer runs out?")
        #expect(custom.otherButton?.action == .dontSaveChanges)
    }

    @Test func discardChangesHasTwoButtons() {
        let alert = NavAlert.discardChanges(documentName: "Letter")
        #expect(alert.message.contains("“Letter”"))
        #expect(alert.defaultButton.action == .discardChanges)
        #expect(alert.cancelButton.action == .cancel)
        #expect(alert.otherButton == nil)
    }

    @Test func reviewDocumentsCountsThem() {
        let counted = NavAlert.reviewDocuments(count: 3)
        #expect(counted.message.hasPrefix("3 documents have unsaved changes."))
        #expect(counted.defaultButton.action == .reviewDocuments)
        #expect(counted.otherButton?.action == .discardDocuments)
        let unknown = NavAlert.reviewDocuments(count: 0)
        #expect(unknown.message.hasPrefix("Some documents have unsaved changes."))
    }

    @Test func itemsAreActions() {
        let save = NavAlert.saveChanges(action: .closingDocument, documentName: "Letter")
        #expect(save.action(forItem: 1) == .saveChanges)
        #expect(save.action(forItem: 2) == .cancel)
        #expect(save.action(forItem: 3) == .dontSaveChanges)
        #expect(save.action(forItem: 0) == .cancel)
        let discard = NavAlert.discardChanges(documentName: "Letter")
        #expect(discard.action(forItem: 1) == .discardChanges)
        #expect(discard.action(forItem: 3) == .cancel)
    }

    @Test func actionsAreTheOlderCallsResults() {
        #expect(NavUserAction.saveChanges.saveChangesResult == .save)
        #expect(NavUserAction.cancel.saveChangesResult == .cancel)
        #expect(NavUserAction.dontSaveChanges.saveChangesResult == .dontSave)
        #expect(NavUserAction.open.saveChangesResult == nil)
        #expect(NavUserAction.discardChanges.discardChangesResult == .discard)
        #expect(NavUserAction.cancel.discardChangesResult == .cancel)
        #expect(NavUserAction.saveChanges.discardChangesResult == nil)
        #expect(NavUserAction.discardDocuments.rawValue == 10)
        #expect(NavAskDiscardChangesResult.cancel.rawValue == 2)
    }

    @Test func asksBeforeReplacingAFile() {
        let alert = NavAlert.replaceFile(named: "Letter")
        #expect(alert.message.contains("“Letter”"))
        #expect(alert.defaultButton == NavAlertButton(title: "Replace", action: .saveAs))
        #expect(alert.cancelButton.action == .cancel)
        #expect(alert.otherButton == nil)
        #expect(alert.action(forItem: 1) == .saveAs)
        #expect(alert.action(forItem: 2) == .cancel)
    }
}
