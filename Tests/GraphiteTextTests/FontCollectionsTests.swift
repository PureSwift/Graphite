import Testing
import GraphiteCore
import GraphiteText

@Suite struct FontCollectionsTests {

    private let helvetica = FontDescription(name: "Helvetica", size: 12)
    private let times = FontDescription(name: "Times-Roman", family: "Times", face: "Regular", visibleName: "Times Roman", size: 14)

    @Test func collectionsAreNamedInTheOrderAdded() throws {
        var collections = FontCollections()
        #expect(collections.names.isEmpty)
        try collections.add("Project")
        try collections.add("Favorites")
        #expect(collections.names == ["Project", "Favorites"])
        #expect(collections.contains("Project") && !collections.contains("project"))
        #expect(collections.descriptions(in: "Project") == [])
        #expect(collections.descriptions(in: "Other") == nil)
    }

    @Test func aNameIsTakenOnce() throws {
        var collections = FontCollections()
        try collections.add("Project")
        #expect(throws: MacError.duplicateFileName) { try collections.add("Project") }
        #expect(throws: MacError.parameter) { try collections.add("") }
        #expect(collections.names == ["Project"])
    }

    @Test func removingACollectionRemovesWhatItHolds() throws {
        var collections = FontCollections()
        try collections.add("Project")
        try collections.add("Favorites")
        try collections.add(helvetica, to: "Project")
        try collections.remove("Project")
        #expect(collections.names == ["Favorites"])
        #expect(collections.descriptions(in: "Project") == nil)
        #expect(throws: MacError.fileNotFound) { try collections.remove("Project") }
        try collections.add("Project")
        #expect(collections.descriptions(in: "Project") == [])
        #expect(collections.names == ["Favorites", "Project"])
    }

    @Test func descriptionsAreHeldOnceInOrder() throws {
        var collections = FontCollections()
        try collections.add("Project")
        try collections.add(times, to: "Project")
        try collections.add(helvetica, to: "Project")
        try collections.add(times, to: "Project")
        #expect(collections.descriptions(in: "Project") == [times, helvetica])
        // Another size is another description.
        try collections.add(FontDescription(name: "Helvetica", size: 18), to: "Project")
        #expect(collections.descriptions(in: "Project")?.count == 3)
        #expect(throws: MacError.fileNotFound) { try collections.add(helvetica, to: "Other") }
    }

    @Test func removingADescription() throws {
        var collections = FontCollections()
        try collections.add("Project")
        try collections.add("Favorites")
        try collections.add(times, to: "Project")
        try collections.add(helvetica, to: "Project")
        try collections.add(helvetica, to: "Favorites")
        try collections.remove(times, from: "Project")
        #expect(collections.descriptions(in: "Project") == [helvetica])
        #expect(collections.descriptions(in: "Favorites") == [helvetica])
        #expect(throws: MacError.fileNotFound) { try collections.remove(times, from: "Project") }
        #expect(throws: MacError.fileNotFound) { try collections.remove(helvetica, from: "Other") }
    }

    @Test func descriptionsCompareByEveryPart() {
        #expect(FontDescription(name: "Helvetica", size: 12) == helvetica)
        #expect(FontDescription(name: "Helvetica") != helvetica)
        #expect(FontDescription(name: "Helvetica", face: "Bold", size: 12) != helvetica)
        #expect(FontDescription() == FontDescription())
    }
}
