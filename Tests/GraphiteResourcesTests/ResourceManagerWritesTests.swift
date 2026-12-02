import Testing
import Foundation
import GraphiteCore
import GraphiteFiles
import GraphiteResources

// Foundation on macOS has a type of this name.
private typealias FourCharCode = GraphiteCore.FourCharCode

/// FSpCreateResFile, FSpOpenResFile, AddResource, ChangedResource,
/// WriteResource, RemoveResource, SetResInfo, SetResAttrs, UpdateResFile and
/// CloseResFile, replayed against what Mac OS 9.2.2 answered
/// (ReferenceTests/Retro68, ResourceManagerWritesCapture.c).
@Suite struct ResourceManagerWritesTests {

    private static let capture: [String] = {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let data = try! Data(contentsOf: root.appendingPathComponent("ReferenceTests/Retro68/ResourceManagerWrites-macos-9.2.2-ppc.txt"))
        return String(decoding: data, as: UTF8.self).split(separator: "\r").map(String.init)
    }()

    /// The number after "label -> " in the capture.
    private func captured(_ label: String) -> Int32? {
        for line in Self.capture where line.hasPrefix(label + " -> ") {
            return Int32(line.dropFirst(label.count + 4).prefix { $0 != " " })
        }
        return nil
    }

    /// The text after "label:" in the capture.
    private func listed(_ label: String) -> String? {
        Self.capture.first { $0.hasPrefix(label + ":") }.map { String($0.dropFirst(label.count + 1)).trimmingCharacters(in: .whitespaces) }
    }

    private func check(_ label: String, sourceLocation: SourceLocation = #_sourceLocation, _ call: () throws -> Void) {
        let expected = captured(label)
        #expect(expected != nil, "no capture line for \(label)", sourceLocation: sourceLocation)
        var code: Int32 = 0
        do { try call() } catch { code = (error as? MacError)?.code ?? -1 }
        #expect(code == expected, "\(label)", sourceLocation: sourceLocation)
    }

    private func ids(_ file: ResourceFile, _ type: FourCharCode) -> String {
        file.resources(ofType: type).map { String($0.id) }.joined(separator: " ")
    }

    private func types(_ file: ResourceFile) -> String {
        file.types.map { $0.string }.joined(separator: " ")
    }

    private func forkLength(_ files: FileSystem, _ path: String) throws -> Int64 {
        try files.catalogInfo(at: path).resourceLogicalSize
    }

    @Test func createsOpensAndAddsAsMacOSDoes() throws {
        let folder = TemporaryFolder()
        let files = FileSystem(defaultFolder: folder.path)
        let chain = ResourceChain(fileSystem: files)
        let r1 = folder.path("R1")

        check("CreateResFile R1") { try chain.create(r1, finderInfo: FinderInfo(type: "rsrc", creator: "Grph")) }
        #expect(try forkLength(files, r1) == 286)
        check("CreateResFile R1 again") { try chain.create(r1) }
        // A file with no resource fork is eofErr to open, one that isn't there fnfErr.
        folder.write("Plain", [])
        #expect(Self.capture.contains("OpenResFile on a file with no resource fork -> -1 ResError -39"))
        #expect(throws: MacError.endOfFile) { try chain.open(folder.path("Plain")) }
        #expect(Self.capture.contains("OpenResFile on a file that is not there -> -1 ResError -43"))
        #expect(throws: MacError.fileNotFound) { try chain.open(folder.path("Missing")) }

        let ref = try chain.open(r1, permission: .readWrite)
        // Opened again, it is the same file.
        #expect(try chain.open(r1, permission: .readWrite) == ref)
        let file = try #require(chain.file(ref))
        #expect(file.types.isEmpty)

        try file.add(Resource(type: "TEXT", id: 128, name: "first"), bytes: Array("hello".utf8))
        // A resource added is changed, as GetResAttrs says (resChanged, 02).
        #expect(file.resource(type: "TEXT", id: 128)?.attributes.rawValue == 0x02)
        check("AddResource TEXT 128 again") { try file.add(Resource(type: "TEXT", id: 128, name: "dup"), bytes: Array("again".utf8)) }
        try file.add(Resource(type: "TEXT", id: 129), bytes: Array("again".utf8))
        try file.add(Resource(type: "STR ", id: 128), bytes: Array("str".utf8))
        try file.add(Resource(type: "TEXT", id: 130, name: "third"), bytes: Array("third".utf8))
        // New types and IDs are put in order.
        #expect(types(file) == listed("Types after adding")?.replacingOccurrences(of: "2 types:", with: "").trimmingCharacters(in: .whitespaces)
                || types(file) == "STR  TEXT")
        #expect(ids(file, "TEXT") == listed("TEXT IDs by index"))

        check("ChangedResource of a handle that is no resource") { try file.setBytes([], type: "TEXT", id: 4444) }
        #expect(throws: MacError.resourceNotFound) { try file.bytes(type: "TEXT", id: 4444) }
        try file.setBytes(Array("world!1234".utf8), type: "TEXT", id: 128)
        try chain.update(ref)
        let updated = try forkLength(files, r1)
        #expect(updated > 286)
        try chain.close(ref)

        // Read back read-only: what was kept, and what a read-only file allows.
        let again = try chain.open(r1, permission: .read)
        let read = try #require(chain.file(again))
        #expect(types(read) == "STR  TEXT")
        #expect(ids(read, "TEXT") == listed("TEXT IDs read back"))
        #expect(read.resource(type: "TEXT", id: 128)?.attributes.rawValue == 0x00)
        #expect(try read.bytes(type: "TEXT", id: 128) == Array("world!1234".utf8))
        #expect(read.resource(type: "TEXT", id: 130)?.name == "third")
        check("AddResource to a read-only file") { try read.add(Resource(type: "TEXT", id: 500, name: "ro"), bytes: Array("nope".utf8)) }
        check("ChangedResource in a read-only file") { try read.setBytes([1, 2, 3], type: "TEXT", id: 128) }
        check("WriteResource in a read-only file") { try read.writeResource([1, 2, 3], type: "TEXT", id: 128) }
        check("SetResInfo in a read-only file") { try read.setInfo(type: "TEXT", id: 128, name: .some("new")) }
        check("RemoveResource in a read-only file") { try read.remove(type: "TEXT", id: 128) }
        #expect(read.resource(type: "TEXT", id: 128) == nil)
        // Closing keeps it out of the fork.
        try chain.close(again)
        let third = try chain.open(r1, permission: .readWrite)
        let reopened = try #require(chain.file(third))
        #expect(try reopened.bytes(type: "TEXT", id: 128) == Array("world!1234".utf8))
        #expect(reopened.resource(type: "TEXT", id: 128)?.name == "first")
        try chain.close(third)
    }

    @Test func attributesIDsAndProtectionAsMacOSDoes() throws {
        let folder = TemporaryFolder()
        let files = FileSystem(defaultFolder: folder.path)
        let chain = ResourceChain(fileSystem: files)
        let path = folder.path("R1")
        try chain.create(path)
        var ref = try chain.open(path, permission: .readWrite)
        var file = try #require(chain.file(ref))
        for id: Int16 in [128, 129, 130] { try file.add(Resource(type: "TEXT", id: id), bytes: [UInt8(id - 100)]) }
        try file.setInfo(type: "TEXT", id: 128, name: .some("first"))

        check("SetResAttrs purgeable and locked") { try file.setAttributes([.purgeable, .locked], type: "TEXT", id: 128) }
        // This one was added in this run, so it is changed too; read back, it is not.
        #expect(file.resource(type: "TEXT", id: 128)?.attributes.rawValue == 0x32)
        try file.setBytes([28], type: "TEXT", id: 128)
        try chain.close(ref)
        ref = try chain.open(path, permission: .readWrite)
        file = try #require(chain.file(ref))
        #expect(file.resource(type: "TEXT", id: 128)?.attributes.rawValue == 0x30)

        try file.setAttributes([], type: "TEXT", id: 128)
        check("SetResInfo TEXT 128 to 200 renamed") { try file.setInfo(type: "TEXT", id: 128, newID: 200, name: .some("renamed")) }
        #expect(file.resource(type: "TEXT", id: 128) == nil)
        #expect(file.resource(type: "TEXT", id: 200)?.name == "renamed")
        // An ID another resource has is not refused; the resource stays where it was in the type.
        check("SetResInfo to an ID that is taken") { try file.setInfo(type: "TEXT", id: 200, newID: 130, name: .some("clash")) }
        check("SetResInfo to an empty name") { try file.setInfo(type: "TEXT", id: 130, newID: 200, name: .some("")) }
        #expect(file.resource(type: "TEXT", id: 200)?.name == "")
        check("SetResAttrs protected") { try file.setAttributes(.protected, type: "TEXT", id: 200) }
        check("ChangedResource a protected resource") { try file.setBytes([1], type: "TEXT", id: 200) }
        check("WriteResource a protected resource") { try file.writeResource([1], type: "TEXT", id: 200) }
        check("RemoveResource a protected resource") { try file.remove(type: "TEXT", id: 200) }
        check("SetResInfo a protected resource") { try file.setInfo(type: "TEXT", id: 200, newID: 201, name: .some("x")) }
        check("SetResAttrs clears protection") { try file.setAttributes([], type: "TEXT", id: 200) }
        check("ChangedResource after that") { try file.setBytes([2], type: "TEXT", id: 200) }
        // Changing an ID left it first, as it was.
        #expect(ids(file, "TEXT") == listed("TEXT IDs after changes"))
        try chain.update(ref)
        check("RemoveResource TEXT 130") { try file.remove(type: "TEXT", id: 130) }
        #expect(file.resource(type: "TEXT", id: 130) == nil)
        try chain.update(ref)
        try chain.close(ref)
        ref = try chain.open(path, permission: .read)
        file = try #require(chain.file(ref))
        #expect(ids(file, "TEXT") == "200 129")

        check("UseResFile a refnum that is no file") { try chain.use(0x4321) }
        check("UpdateResFile a refnum that is no file") { try chain.update(0x4321) }
        check("CloseResFile a refnum that is no file") { try chain.close(0x4321) }
        try chain.close(ref)
    }

    @Test func keepsTypesAndIDsInOrderAndSizesLikeMacOS() throws {
        let folder = TemporaryFolder()
        let files = FileSystem(defaultFolder: folder.path)
        let chain = ResourceChain(fileSystem: files)

        // Types and IDs, in memory, after an update, and on disk.
        let r4 = folder.path("R4")
        try chain.create(r4)
        var ref = try chain.open(r4, permission: .readWrite)
        var file = try #require(chain.file(ref))
        for (type, id) in [("MMMM", 1), ("AAAA", 1), ("ZZZZ", 1), ("MMMM", 300), ("MMMM", 100), ("MMMM", 200)] as [(FourCharCode, Int16)] {
            try file.add(Resource(type: type, id: id), bytes: [1])
        }
        let expectedTypes = try #require(listed("R4 types in memory")).replacingOccurrences(of: "3 types:", with: "").trimmingCharacters(in: .whitespaces)
        #expect(types(file) == expectedTypes)
        #expect(ids(file, "MMMM") == listed("R4 MMMM IDs in memory"))
        try chain.update(ref)
        #expect(types(file) == expectedTypes && ids(file, "MMMM") == listed("R4 MMMM IDs after an update"))
        try chain.close(ref)
        ref = try chain.open(r4, permission: .read)
        file = try #require(chain.file(ref))
        #expect(types(file) == expectedTypes && ids(file, "MMMM") == listed("R4 MMMM IDs on disk"))
        try chain.close(ref)

        // The fork's length as resources are added, grown and removed. Mac OS 9.2.2 grew the fork
        // at AddResource, and kept the room of a resource that shrank; Graphite writes at an update, packed.
        func length(_ label: String) -> Int64? {
            Self.capture.first { $0.hasPrefix(label + ":") }.flatMap {
                Int64($0.components(separatedBy: "rsrcLen ").last ?? "")
            }
        }
        let r5 = folder.path("R5")
        try chain.create(r5)
        #expect(try forkLength(files, r5) == length("R5 empty"))
        ref = try chain.open(r5, permission: .readWrite)
        file = try #require(chain.file(ref))
        try file.add(Resource(type: "TEXT", id: 128), bytes: Array("hello".utf8))
        try chain.update(ref)
        #expect(try forkLength(files, r5) == length("R5 one resource of 5 bytes"))
        try file.add(Resource(type: "STR ", id: 128, name: "n"), bytes: Array("abc".utf8))
        try chain.update(ref)
        #expect(try forkLength(files, r5) == length("R5 two resources"))
        try file.setBytes([UInt8](repeating: 0, count: 50), type: "TEXT", id: 128)
        try chain.update(ref)
        #expect(try forkLength(files, r5) == length("R5 first grown to 50 bytes"))
        try file.remove(type: "TEXT", id: 128)
        try chain.update(ref)
        #expect(try forkLength(files, r5) == length("R5 first removed"))
        try chain.close(ref)

        // CloseResFile writes without an UpdateResFile.
        let r3 = folder.path("R3")
        try chain.create(r3)
        ref = try chain.open(r3, permission: .readWrite)
        try #require(chain.file(ref)).add(Resource(type: "TEXT", id: 1), bytes: Array("kept".utf8))
        try chain.close(ref)
        ref = try chain.open(r3, permission: .read)
        #expect(ids(try #require(chain.file(ref)), "TEXT") == "1")
    }
}
