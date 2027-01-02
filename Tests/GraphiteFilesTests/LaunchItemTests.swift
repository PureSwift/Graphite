import Testing
import GraphiteFiles

// The answers are those of LSCopyDisplayNameForURL and LSCopyItemInfoForURL
// on macOS 27.0.1 for items of these names.
@Suite struct LaunchItemTests {

    private func item(_ name: String, _ kind: LaunchItem.Kind = .file) -> LaunchItem { LaunchItem(name: name, kind: kind) }

    @Test func plainFiles() {
        #expect(item("Notes.txt").flags.rawValue == 0x1)
        #expect(item("Notes.txt").pathExtension == "txt")
        #expect(item("Notes.txt").displayName == "Notes.txt")
        #expect(item("archive.tar.gz").pathExtension == "gz")
        #expect(item("Upper.TXT").pathExtension == "TXT")
        #expect(item("no extension").pathExtension == nil)
        #expect(item("no extension").displayName == "no extension")
        #expect(item("trailing.").pathExtension == nil)
        #expect(item("trailing.").displayName == "trailing.")
    }

    @Test func invisibleItems() {
        #expect(item(".hidden").flags.rawValue == 0x41)
        #expect(item(".hidden").pathExtension == nil)
        #expect(item(".hidden").displayName == ".hidden")
        #expect(item(".a.txt").flags.rawValue == 0x41)
        #expect(item(".a.txt").pathExtension == "txt")
        #expect(item(".dotdir", .directory).flags.rawValue == 0x48)
        #expect(item(".dotlink", .symbolicLink).flags.rawValue == 0x70)
    }

    @Test func folders() {
        #expect(item("Folder", .directory).flags.rawValue == 0x8)
        #expect(item("Folder", .directory).displayName == "Folder")
        #expect(item("Dir.txt", .directory).flags.rawValue == 0x8)
        #expect(item("Dir.txt", .directory).pathExtension == "txt")
        #expect(item("Dir.txt", .directory).displayName == "Dir.txt")
        #expect(item("Some.framework", .directory).flags.rawValue == 0x8)
        #expect(item("Plain.bundle", .directory).flags.rawValue == 0xA)
        #expect(item("Plain.bundle", .directory).displayName == "Plain.bundle")
    }

    @Test func symbolicLinks() {
        #expect(item("link-to-file", .symbolicLink).flags.rawValue == 0x30)
        #expect(item("link-to-file", .symbolicLink).displayName == "link-to-file")
        #expect(item("link.txt", .symbolicLink).flags.rawValue == 0x30)
        #expect(item("link.txt", .symbolicLink).pathExtension == "txt")
    }

    @Test func applications() {
        #expect(item("Thing.app", .directory).flags.rawValue == 0x0050_008E)
        #expect(item("Thing.app", .directory).displayName == "Thing")
        #expect(item("Thing.app", .directory).pathExtension == "app")
        #expect(item("Thing.APP", .directory).flags.rawValue == 0x0050_008E)
        #expect(item("Thing.APP", .directory).displayName == "Thing")
        #expect(item("Thing.APP", .directory).pathExtension == "app")
        #expect(item("file.app").flags.rawValue == 0x0050_0085)
        #expect(item("file.app").displayName == "file")
        #expect(item(".Hid.app", .directory).flags.rawValue == 0x0050_00CE)
        #expect(item(".Hid.app", .directory).displayName == ".Hid")
    }

    // What LSCopyKindStringForURL answers on macOS 27.0.1 for items whose
    // extension no application there claims.
    @Test func kinds() {
        #expect(item("x.qqzz").kindString == "Document")
        #expect(item("y.QqZz").kindString == "Document")
        #expect(item("no extension").kindString == "Document")
        #expect(item("trailing.").kindString == "Document")
        #expect(item(".hidden").kindString == "Document")
        #expect(item("Folder", .directory).kindString == "Folder")
        #expect(item("Dir.txt", .directory).kindString == "Folder")
        #expect(item("Some.framework", .directory).kindString == "Folder")
        #expect(item(".dotdir", .directory).kindString == "Folder")
        #expect(item("Thing.app", .directory).kindString == "Application")
        #expect(item("file.app").kindString == "Application")
        #expect(item("link-to-file", .symbolicLink).kindString == "Alias")
    }

    // After LSSetExtensionHiddenForURL, which sets bit 0x0010 of the item's
    // Finder flags, on macOS 27.0.1.
    @Test func hiddenExtensions() {
        func hidden(_ name: String, _ kind: LaunchItem.Kind = .file) -> LaunchItem {
            LaunchItem(name: name, kind: kind, hidesExtension: true)
        }
        #expect(LaunchItem.hidesExtensionFinderFlag == 0x0010)
        #expect(hidden("x.qqzz").displayName == "x")
        #expect(hidden("x.qqzz").flags.rawValue == 0x0010_0001)
        #expect(hidden("x.qqzz").pathExtension == "qqzz")
        #expect(hidden("a.qqzz.txt").displayName == "a.qqzz")
        #expect(hidden("no extension").displayName == "no extension")
        #expect(hidden("no extension").flags.rawValue == 0x0010_0001)
        #expect(hidden("z.a b").displayName == "z.a b")
        #expect(hidden(".a.txt").displayName == ".a")
        #expect(hidden("..x.txt").displayName == "..x")
        #expect(hidden(".hidden").flags.rawValue == 0x0010_0041)
        #expect(hidden("Dir.txt", .directory).displayName == "Dir")
        #expect(hidden("Dir.txt", .directory).flags.rawValue == 0x0010_0008)
        #expect(hidden("Folder", .directory).flags.rawValue == 0x0010_0008)
        #expect(hidden("Thing.app", .directory).displayName == "Thing")
        #expect(item("x.qqzz").displayName == "x.qqzz")
    }

    @Test func aColonIsShownAsASlash() {
        #expect(item("a:b.txt").displayName == "a/b.txt")
        #expect(item("a:b.txt").pathExtension == "txt")
        #expect(item("a:b", .directory).displayName == "a/b")
    }
}
