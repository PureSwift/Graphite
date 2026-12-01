import Testing
import Foundation
import GraphiteCore
import GraphiteFiles

/// Folders list their items as an HFS catalog does, checked against the order
/// Mac OS 9.2.2's HFS listed two folders in (ReferenceTests/Retro68,
/// CatalogOrderCapture.c).
@Suite struct CatalogOrderTests {

    /// The capture's two folders: every one-byte name HFS accepted, and a list
    /// of longer names, each in the order PBGetCatInfo listed them.
    private func capturedFolders() throws -> [[PascalString]] {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let bytes = [UInt8](try Data(contentsOf: root.appendingPathComponent(
            "ReferenceTests/Retro68/CatalogOrder-macos-9.2.2-ppc.bin")))
        #expect(Array(bytes.prefix(4)) == Array("GCO1".utf8))
        var position = 4
        var folders: [[PascalString]] = []
        for _ in 0 ..< 2 {
            let count = Int(bytes[position]) << 8 | Int(bytes[position + 1])
            position += 2
            var names: [PascalString] = []
            for _ in 0 ..< count {
                let length = Int(bytes[position])
                names.append(PascalString(bytes: Array(bytes[position + 1 ... position + length])))
                position += 1 + length
            }
            folders.append(names)
        }
        #expect(position == bytes.count)
        return folders
    }

    @Test func catalogFoldersListAsHFSDoes() throws {
        for listed in try capturedFolders() {
            // Given in another order, the catalog lists them as HFS did.
            let catalog = try SnapshotCatalog(volume: -101, name: "Disk",
                                              contents: listed.reversed().map { .file(.init(name: $0)) })
            #expect(try catalog.contents(ofFolder: .root).map(\.name) == listed)
            #expect(try catalog.item(at: 1, inFolder: .root).name == listed[0])
        }
        #expect(try capturedFolders().map(\.count) == [214, 23])
    }

    @Test func indexedCatInfoWalksPOSIXFoldersInHFSOrder() throws {
        let folder = TemporaryFolder()
        let files = FileSystem(defaultFolder: folder.path)
        for name in ["zeta", "File2", "Alpha", "File10", "beta"] { try files.createFile(at: folder.path + "/" + name) }
        var names: [PascalString] = []
        for index in 1 ... 5 {
            var param = CatalogInfoParam()
            param.directoryIndex = Int16(index)
            names.append(try #require(files.getCatalogInfo(param).name))
        }
        #expect(names == ["Alpha", "beta", "File10", "File2", "zeta"])
    }
}
