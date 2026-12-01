import Testing
import GraphiteCore
import GraphiteFiles

@Suite struct VolumeInformationTests {

    // MARK: The guest record

    @Test func encodesAtMultiversalOffsets() throws {
        var param = HVolumeParam()
        param.result = -35
        param.volume = -101
        param.filler = 0xAABB_CCDD
        param.volumeIndex = 2
        param.allocationBlockSize = 0x0102_0304
        param.nextCatalogID = 0x1112_1314
        param.backupDate = 0x2122_2324
        param.writeCount = 0x3132_3334
        param.fileCount = 0x4142_4344
        param.folderCount = 0x5152_5354
        param.finderInfo = Array(0 ..< 32)
        let bytes = try HVolumeParamGuestCodec.encode(param)
        #expect(bytes.count == 122)
        #expect(Array(bytes[16 ..< 18]) == [0xFF, 0xDD])
        #expect(Array(bytes[22 ..< 30]) == [0xFF, 0x9B, 0xAA, 0xBB, 0xCC, 0xDD, 0x00, 0x02])
        #expect(Array(bytes[48 ..< 52]) == [0x01, 0x02, 0x03, 0x04])
        // The two-byte-aligned longs.
        #expect(Array(bytes[58 ..< 62]) == [0x11, 0x12, 0x13, 0x14])
        #expect(Array(bytes[72 ..< 76]) == [0x21, 0x22, 0x23, 0x24])
        #expect(Array(bytes[78 ..< 82]) == [0x31, 0x32, 0x33, 0x34])
        #expect(Array(bytes[82 ..< 86]) == [0x41, 0x42, 0x43, 0x44])
        #expect(Array(bytes[86 ..< 90]) == [0x51, 0x52, 0x53, 0x54])
        #expect(Array(bytes[90 ..< 122]) == Array(0 ..< 32))
        #expect(try HVolumeParamGuestCodec.decode(([0xEE] + bytes).dropFirst()) == param)
        #expect(throws: MacError.parameter) { try HVolumeParamGuestCodec.decode(bytes.prefix(121)) }
        param.finderInfo = [1]
        #expect(throws: MacError.parameter) { try HVolumeParamGuestCodec.encode(param) }
    }

    @Test func failedCallsWriteOnlyTheResult() throws {
        var param = HVolumeParam()
        param.result = -35
        #expect(try HVolumeParamGuestCodec.results(param).map(\.offset) == [16])
        param.result = 0
        let fields = try HVolumeParamGuestCodec.results(param)
        #expect(fields.map(\.offset) == [16, 22, 30])
        #expect(fields[2].bytes.count == 92)
    }

    // MARK: PBHGetVInfo

    /// App Disk (-101): BBEdit (3 + 1 bytes) and Read Me in Support (1 byte).
    private func mounted() throws -> (FileSystem, TemporaryFolder) {
        let folder = TemporaryFolder()
        let files = FileSystem(defaultFolder: folder.path, volume: Volume(name: "Macintosh HD", spacePath: folder.path))
        try files.mount(SnapshotCatalog(volume: -101, name: "App Disk", contents: [
            .file(.init(name: "BBEdit", dataFork: [1, 2, 3], resourceFork: [4])),
            .folder("Support", [.file(.init(name: "Read Me", dataFork: [7]))]),
        ]))
        return (files, folder)
    }

    private func info(_ files: FileSystem, index: Int16 = 0, volume: Int16 = 0,
                      name: PascalString? = nil) -> FileSystem.VolumeInformationOutcome {
        var param = HVolumeParam()
        param.volumeIndex = index
        param.volume = volume
        return files.volumeInformation(param, name: name)
    }

    @Test func describesACatalogVolume() throws {
        let (files, folder) = try mounted()
        defer { withExtendedLifetime(folder) {} }
        let outcome = info(files, volume: -101)
        #expect(outcome.result == .success && outcome.name == "App Disk")
        let param = outcome.param
        #expect(param.volume == -101 && param.driveNumber == 2 && param.driverReference == 0)
        #expect(param.signature == 0x4244 && param.fileSystemID == 0)
        #expect(param.attributes == FileSystem.hardwareLockedAttribute)
        #expect(param.rootFileCount == 1 && param.fileCount == 2 && param.folderCount == 1)
        #expect(param.allocationBlockSize == 512 && param.allocationBlocks == 1 && param.freeBlocks == 0)
        #expect(param.nextCatalogID == 19)
    }

    @Test func describesThePOSIXVolume() throws {
        let (files, folder) = try mounted()
        defer { withExtendedLifetime(folder) {} }
        let outcome = info(files, volume: -100)
        #expect(outcome.result == .success && outcome.name == "Macintosh HD")
        #expect(outcome.param.volume == -100 && outcome.param.driveNumber == 1)
        #expect(outcome.param.attributes == 0 && outcome.param.signature == 0x4244)
        #expect(outcome.param.allocationBlocks > 0 && outcome.param.allocationBlockSize >= 512)
    }

    @Test func choosesTheVolumeByIndexNameOrNumber() throws {
        let (files, folder) = try mounted()
        defer { withExtendedLifetime(folder) {} }
        // By position, from 1, in mount order.
        #expect(info(files, index: 1).param.volume == -100)
        #expect(info(files, index: 2).param.volume == -101)
        #expect(info(files, index: 3).result == .noSuchVolume)
        #expect(info(files, index: 3).name == nil)
        // By name, in any case, with or without the rest of a path; the
        // number is used when there is no name.
        #expect(info(files, index: -1, name: "app disk:").param.volume == -101)
        #expect(info(files, index: -1, name: "App Disk:Support:Read Me").param.volume == -101)
        #expect(info(files, index: -1, name: "MACINTOSH HD").param.volume == -100)
        #expect(info(files, index: -1, name: "Nowhere:").result == .noSuchVolume)
        #expect(info(files, index: -1, volume: -101).param.volume == -101)
        #expect(info(files, index: -1, volume: -101, name: "").param.volume == -101)
        // Volume 0 is the default volume, which may be a catalog.
        #expect(info(files).param.volume == -100)
        try files.setDefaultDirectory(volume: -101, directory: .root)
        #expect(info(files).param.volume == -101)
        // A number that is no mounted volume's is the POSIX volume's.
        #expect(info(files, volume: 3).param.volume == -100)
    }

    @Test func asynchronousCallsNameTheirCompletion() throws {
        let (files, folder) = try mounted()
        defer { withExtendedLifetime(folder) {} }
        var param = HVolumeParam()
        param.completion = 0x0800_2000
        param.volumeIndex = 9
        let outcome = files.volumeInformation(param, asynchronous: true)
        #expect(outcome.result == .noSuchVolume && outcome.completion == 0x0800_2000)
        #expect(files.volumeInformation(param).completion == nil)
    }
}
