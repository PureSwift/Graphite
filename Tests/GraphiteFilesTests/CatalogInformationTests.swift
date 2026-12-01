import Testing
import GraphiteCore
import GraphiteFiles

@Suite struct CatalogInformationTests {

    // MARK: The guest record

    @Test func fieldsSitAtMultiversalOffsets() throws {
        var param = CatalogInfoParam()
        param.result = -43
        param.volume = -101
        param.directoryIndex = 3
        param.attributes = 0x10
        param.directoryID = 0x0102_0304
        param.dataLogicalLength = 0x1112_1314
        param.dataPhysicalLength = 0x2122_2324
        param.resourceLogicalLength = 0x3132_3334
        param.resourcePhysicalLength = 0x4142_4344
        param.parentID = 0x5152_5354
        param.finderInfo = FinderInfo(bytes: Array(1 ... 32))
        let bytes = param.bytes
        #expect(bytes.count == 108)
        #expect(Array(bytes[16 ..< 18]) == [0xFF, 0xD5])
        #expect(Array(bytes[28 ..< 31]) == [0x00, 0x03, 0x10])
        #expect(Array(bytes[48 ..< 52]) == [0x01, 0x02, 0x03, 0x04])
        // The two-byte-aligned lengths.
        #expect(Array(bytes[54 ..< 58]) == [0x11, 0x12, 0x13, 0x14])
        #expect(Array(bytes[58 ..< 62]) == [0x21, 0x22, 0x23, 0x24])
        #expect(Array(bytes[64 ..< 68]) == [0x31, 0x32, 0x33, 0x34])
        #expect(Array(bytes[68 ..< 72]) == [0x41, 0x42, 0x43, 0x44])
        #expect(Array(bytes[100 ..< 104]) == [0x51, 0x52, 0x53, 0x54])
        // FInfo at 32, FXInfo at 84.
        #expect(Array(bytes[32 ..< 48]) == Array(1 ... 16) && Array(bytes[84 ..< 100]) == Array(17 ... 32))
        // DirInfo's ioDrNmFls shares bytes with HFileInfo's ioFlStBlk.
        param.folderItemCount = 0xABCD
        #expect(Array(param.bytes[52 ..< 54]) == [0xAB, 0xCD])
        #expect(try CatalogInfoParam(bytes: ([0xEE] + bytes).dropFirst()) == CatalogInfoParam(bytes: bytes))
        #expect(throws: MacError.parameter) { try CatalogInfoParam(bytes: bytes.prefix(107)) }
    }

    @Test func resultsSkipTheProgramsIndex() throws {
        var param = CatalogInfoParam()
        param.result = -43
        #expect(param.results.map(\.offset) == [16])
        param.result = 0
        #expect(param.results.map(\.offset) == [16, 24, 30])
        #expect(param.results.map(\.bytes.count) == [2, 4, 78])
    }

    // MARK: PBGetCatInfo

    /// App Disk (-101)
    ///   BBEdit           (16)  'APPL'/'R*ch', data 3 bytes, resource 600 bytes
    ///   Support          (17)
    ///     Read Me        (18)  data 1 byte
    private func mounted() throws -> (FileSystem, TemporaryFolder) {
        let folder = TemporaryFolder()
        let files = FileSystem(defaultFolder: folder.path)
        try files.mount(SnapshotCatalog(volume: -101, name: "App Disk", contents: [
            .file(.init(name: "BBEdit", dataFork: [1, 2, 3], resourceFork: [UInt8](repeating: 9, count: 600),
                        finderInfo: FinderInfo(type: "APPL", creator: "R*ch"))),
            .folder("Support", [.file(.init(name: "Read Me", dataFork: [7]))]),
        ]))
        return (files, folder)
    }

    private func call(_ files: FileSystem, volume: Int16 = -101, directory: UInt32 = 2,
                      index: Int16 = 0, name: PascalString? = nil) -> FileSystem.CatalogInfoOutcome {
        var param = CatalogInfoParam()
        param.volume = volume
        param.directoryID = directory
        param.directoryIndex = index
        return files.getCatalogInfo(param, name: name)
    }

    @Test func describesACatalogFileByName() throws {
        let (files, folder) = try mounted()
        defer { withExtendedLifetime(folder) {} }
        let outcome = call(files, name: "bbedit")
        #expect(outcome.result == .success && outcome.name == nil)
        let param = outcome.param
        #expect(param.attributes == 0)
        #expect(param.directoryID == 16 && param.parentID == 2)
        #expect(param.finderInfo.type == "APPL" && param.finderInfo.creator == "R*ch")
        #expect(param.dataLogicalLength == 3 && param.dataPhysicalLength == 512)
        #expect(param.resourceLogicalLength == 600 && param.resourcePhysicalLength == 1024)
        #expect(param.directoryIndex == 0)
    }

    @Test func describesFoldersAndIndexedItems() throws {
        let (files, folder) = try mounted()
        defer { withExtendedLifetime(folder) {} }
        // A negative index: the folder ioDirID itself, with its name.
        let support = call(files, directory: 17, index: -1)
        #expect(support.result == .success && support.name == "Support")
        #expect(support.param.attributes == CatalogInfoParam.Attribute.directory)
        #expect(support.param.directoryID == 17 && support.param.parentID == 2 && support.param.folderItemCount == 1)
        let root = call(files, index: -1)
        #expect(root.name == "App Disk" && root.param.parentID == 1 && root.param.folderItemCount == 2)
        // Positive indexes walk the folder, returning names; past the end is fnfErr.
        #expect(call(files, index: 1).name == "BBEdit")
        #expect(call(files, index: 2).name == "Support")
        #expect(call(files, index: 3).result == .fileNotFound)
        #expect(call(files, directory: 17, index: 1).param.directoryID == 18)
        // A partial pathname, and an empty name for the folder itself.
        #expect(call(files, name: ":Support:Read Me").param.dataLogicalLength == 1)
        #expect(call(files, directory: 17, name: "").param.directoryID == 17)
    }

    @Test func reportsMissingItems() throws {
        let (files, folder) = try mounted()
        defer { withExtendedLifetime(folder) {} }
        #expect(call(files, name: "Nothing").result == .fileNotFound)
        #expect(call(files, directory: 99, index: 1).result == .directoryNotFound)
        #expect(call(files, name: ":Nowhere:x").result == .directoryNotFound)
        let failed = call(files, name: "Nothing")
        #expect(failed.name == nil && failed.param.results.map(\.offset) == [16])
    }

    @Test func describesPOSIXItemsToo() throws {
        let (files, folder) = try mounted()
        defer { withExtendedLifetime(folder) {} }
        try files.createFile(at: folder.path + "/Notes", finderInfo: FinderInfo(type: "TEXT", creator: "ttxt"))
        let byName = call(files, volume: 0, directory: 0, name: "Notes")
        #expect(byName.result == .success)
        #expect(byName.param.finderInfo.type == "TEXT" && byName.param.attributes & CatalogInfoParam.Attribute.directory == 0)
        let indexed = call(files, volume: 0, directory: 0, index: 1)
        #expect(indexed.result == .success && indexed.name == "Notes")
        #expect(call(files, volume: 0, directory: 0, index: 2).result == .fileNotFound)
        let defaultFolder = call(files, volume: 0, directory: 0, index: -1)
        #expect(defaultFolder.param.attributes == CatalogInfoParam.Attribute.directory)
        #expect(defaultFolder.param.folderItemCount == 1)
    }

    @Test func asynchronousCallsNameTheirCompletion() throws {
        let (files, folder) = try mounted()
        defer { withExtendedLifetime(folder) {} }
        var param = CatalogInfoParam()
        param.volume = -101
        param.directoryID = 2
        param.directoryIndex = 1
        param.completion = 0x0800_3000
        #expect(files.getCatalogInfo(param, asynchronous: true).completion == 0x0800_3000)
        #expect(files.getCatalogInfo(param).completion == nil)
    }
}
