import Testing
import GraphiteFiles

@Suite struct FileNameExtensionTests {

    private func start(_ name: String) -> Int? { FileNameExtension.start(inName: Array(name.utf16)) }

    @Test func theExtensionFollowsTheLastPeriod() {
        #expect(start("Notes.txt") == 6)
        #expect(start("archive.tar.gz") == 12)
        #expect(start("a.b") == 2)
        #expect(FileNameExtension.of("archive.tar.gz") == "gz")
        #expect(FileNameExtension.of("Photo.JPEG") == "JPEG")
    }

    @Test func namesWithoutAnExtension() {
        #expect(start("") == nil)
        #expect(start("Notes") == nil)
        // A leading period hides a file, and a trailing one ends nothing.
        #expect(start(".profile") == nil)
        #expect(start("Notes.") == nil)
        #expect(start(".") == nil)
        #expect(FileNameExtension.of("Notes") == nil)
    }

    @Test func anExtensionHasNoSpaces() {
        #expect(start("Version 1.0 final") == nil)
        #expect(start("Mr. Smith") == nil)
        // Spaces before the period are the name's.
        #expect(start("My Notes.txt") == 9)
        #expect(start("Version 1.0 final.doc") == 18)
    }

    @Test func aHiddenFileMayHaveAnExtension() {
        #expect(start(".hidden.txt") == 8)
    }

    // What LSGetExtensionInfo answers on macOS 27.0.1 for each name; -1 is kLSInvalidExtensionIndex.
    @Test func matchesLaunchServices() {
        let observed: [(String, Int)] = [
            ("Notes.txt", 6), ("archive.tar.gz", 12), ("a.b", 2), ("", -1), ("Notes", -1), (".profile", -1), ("Notes.", -1), (".", -1),
            ("Version 1.0 final", -1), ("Mr. Smith", -1), ("My Notes.txt", 9), ("Version 1.0 final.doc", 18), (".hidden.txt", 8),
            ("a..b", 3), ("a.b c", -1), ("a. b", -1), ("a.\tb", 2), ("name.123", 5), ("x.y-z", 2), ("x.é", 2), ("a.b.", -1), ("..", -1),
            ("..a", -1), ("...a", -1), ("....a", 4), ("..a.b", 4), ("a...b", 4), (".a.b", 3), ("...", -1), ("x..", -1), (".a.", -1),
            ("a.b/c", -1), ("a.b:c", 2), ("a.b,c", 2), ("a.b\\c", 2), ("a.b*c", 2), ("a.b\nc", 2), ("a.b\u{A0}c", 2), ("a.b\u{3000}c", 2),
            (" .a", 2), ("a .b", 3), (". a.b", 4), ("a.~", 2), ("a.(b)", 2),
        ]
        for (name, index) in observed {
            #expect(start(name) ?? -1 == index, "\(name)")
        }
    }

    @Test func theIndexCountsUTF16Units() {
        // An emoji is two units.
        #expect(start("😀.png") == 3)
        #expect(FileNameExtension.of("résumé.pdf") == "pdf")
        let slice = Array("xxNotes.txt".utf16)[2...]
        #expect(FileNameExtension.start(inName: slice) == 6)
    }
}
