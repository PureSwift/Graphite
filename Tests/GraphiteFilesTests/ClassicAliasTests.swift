import Testing
import GraphiteCore
import GraphiteFiles

struct ClassicAliasTests {

    private func record(target: String) -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: ClassicAlias.fixedByteCount)
        bytes[7] = 2
        bytes[10] = 3
        bytes.replaceSubrange(11 ..< 14, with: Array("Art".utf8))
        bytes[49] = 42
        bytes[50] = UInt8(target.utf8.count)
        bytes.replaceSubrange(51 ..< 51 + target.utf8.count, with: Array(target.utf8))
        return bytes
    }

    private func name(_ string: String) -> PascalString { PascalString(bytes: Array(string.utf8)) }

    private func catalog() throws -> SnapshotCatalog {
        try SnapshotCatalog(volume: -100, name: name("Game"), contents: [
            .folder(name("Data"), [.file(.init(name: name("Stego.3df"))), .file(.init(name: name("Stego.skeleton")))]),
        ])
    }

    @Test func readsNames() throws {
        let alias = try ClassicAlias(record: record(target: "Stego.3df"))
        #expect(alias.volumeName == name("Art"))
        #expect(alias.targetName == name("Stego.3df"))
        #expect(alias.parent == DirectoryID(42))
        #expect(!alias.isDirectory)
    }

    @Test func refusesShortRecords() {
        #expect(throws: MacError.parameter) { try ClassicAlias(record: [UInt8](repeating: 0, count: 8)) }
    }

    @Test func findsTheTargetByName() throws {
        let catalog = try catalog()
        let found = try ClassicAlias(record: record(target: "Stego.3df")).resolve(from: nil, in: catalog)
        #expect(found.name == name("Stego.3df"))
        #expect(throws: MacError.fileNotFound) {
            try ClassicAlias(record: record(target: "Rex.3df")).resolve(from: nil, in: catalog)
        }
    }
}
