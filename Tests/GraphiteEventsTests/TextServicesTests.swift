import Testing
import GraphiteCore
import GraphiteEvents

@Suite struct TextServicesTests {
    @Test func documentKeepsWhatItWasMadeWith() {
        let services = TextServices()
        let document = services.newDocument(interfaces: ["udoc", "unic"], refCon: 42)
        #expect(document.interfaces == ["udoc", "unic"])
        #expect(document.refCon == 42)
        #expect(!document.isActive)
        #expect(!document.usesInputWindow)
    }

    @Test func oneDocumentIsActive() throws {
        let services = TextServices()
        let first = services.newDocument(interfaces: ["udoc"], refCon: 0)
        let second = services.newDocument(interfaces: ["udoc"], refCon: 0)
        try services.activate(first)
        #expect(services.activeDocument === first)
        try services.activate(second)
        #expect(!first.isActive)
        #expect(services.activeDocument === second)
        try services.deactivate(second)
        #expect(services.activeDocument == nil)
    }

    @Test func inputWindowAndFix() throws {
        let services = TextServices()
        let document = services.newDocument(interfaces: ["udoc"], refCon: 0)
        try services.useInputWindow(document, true)
        #expect(document.usesInputWindow)
        try services.fix(document)
    }

    @Test func deletedDocumentIsAParameterError() throws {
        let services = TextServices()
        let document = services.newDocument(interfaces: ["udoc"], refCon: 0)
        try services.activate(document)
        try services.delete(document)
        #expect(!document.isActive)
        #expect(services.activeDocument == nil)
        #expect(throws: MacError.parameter) { try services.delete(document) }
        #expect(throws: MacError.parameter) { try services.activate(document) }
        #expect(throws: MacError.parameter) { try services.fix(document) }
    }

    @Test func documentKeepsPropertiesUnderTags() {
        let document = TextServices().newDocument(interfaces: ["udoc"], refCon: 0)
        #expect(document.property("prop") == nil)
        document.setProperty("prop", bytes: [1, 2])
        document.setProperty("prop", bytes: [3])
        #expect(document.property("prop") == [3])
        document.removeProperty("prop")
        document.removeProperty("prop")
        #expect(document.property("prop") == nil)
    }
}
