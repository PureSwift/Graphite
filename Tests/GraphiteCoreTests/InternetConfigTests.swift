import Foundation
import Testing
@testable import GraphiteCore

/// Not Foundation's, which macOS has too.
private typealias FourCharCode = GraphiteCore.FourCharCode

/// Lines of macOS 27.0.1's answers (ReferenceTests/Carbon, from InternetConfigCapture.c).
private let capture: [String] = {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    let data = try! Data(contentsOf: root.appendingPathComponent("ReferenceTests/Carbon/InternetConfig-macos-27.0.1-arm64.txt"))
    return String(decoding: data, as: UTF8.self).split(separator: "\n").map(String.init)
}()

private func pascal(_ string: String) -> PascalString { PascalString(string)! }

/// InternetConfigCapture.c's calls on a table, over Graphite's.
private struct Replay {
    var map = InternetConfigMap(isBigEndian: false)
    var lines: [String] = []

    static func entry(_ type: FourCharCode, _ creator: FourCharCode, _ flags: UInt32, _ fileExtension: String, _ mime: String,
                      _ name: String) -> InternetConfigMapEntry {
        InternetConfigMapEntry(version: 7, fileType: type, fileCreator: creator, postCreator: "POST",
                               flags: .init(rawValue: flags), fileExtension: pascal(fileExtension), creatorName: pascal("App"),
                               postName: pascal("Post"), mimeType: pascal(mime), name: pascal(name))
    }

    static func hex(_ code: FourCharCode) -> String {
        let digits = String(code.rawValue, radix: 16)
        return String(repeating: "0", count: 8 - digits.count) + digits
    }

    mutating func show(_ label: String, _ position: (InternetConfigMap) throws -> Int) {
        do {
            let e = try map.entry(at: position(map))
            let strings = [e.fileExtension, e.creatorName, e.postName, e.mimeType, e.name].map { "\"\($0.string)\"" }.joined(separator: " ")
            lines.append("\(label): 0 total \(e.totalLength) fixed 22 version \(e.version) type \(Self.hex(e.fileType)) "
                + "creator \(Self.hex(e.fileCreator)) post \(Self.hex(e.postCreator)) flags \(e.flags.rawValue) \(strings)")
        } catch {
            lines.append("\(label): \((error as! MacError).code)")
        }
    }

    mutating func count(_ label: String) {
        let (entries, error) = map.count
        lines.append("count \(label): \(error?.code ?? 0) \(entries), \(map.bytes.count) bytes")
    }

    mutating func bytes(_ label: String) {
        lines.append("\(label) " + map.bytes.map { ($0 < 16 ? "0" : "") + String($0, radix: 16) }.joined())
    }

    mutating func change(_ label: String, _ body: (inout InternetConfigMap) throws -> Void) {
        do { try body(&map); lines.append("\(label): 0") } catch { lines.append("\(label): \((error as! MacError).code)") }
    }

    mutating func name(_ file: String) { show("name \(file)") { try $0.position(forIncoming: pascal(file)) } }

    mutating func type(_ type: FourCharCode, _ creator: FourCharCode, _ file: String) {
        show("type \(Self.hex(type)) \(Self.hex(creator)) \(file)") { try $0.position(forOutgoing: type, creator: creator, name: pascal(file)) }
    }
}

@Suite struct InternetConfigTests {

    @Test("The table of file mappings answers as macOS's does")
    func mapsAsCaptured() throws {
        var r = Replay()
        let text = Replay.entry("TEXT", "ttxt", 4, ".txt", "text/plain", "Text")
        r.count("empty")
        r.show("index 1 of empty") { try $0.position(at: 1) }
        r.change("add") { $0.append(text) }
        r.count("one")
        r.bytes("bytes")
        r.show("at 0") { _ in 0 }
        let first = r.map.bytes.count
        for entry in [Replay.entry("Gzip", "Gzip", 5, ".gz", "application/x-gzip", "Compressed"),
                      Replay.entry("TARF", "SITx", 5, ".tar", "application/x-tar", "Tar"),
                      Replay.entry("Gzip", "SITx", 5, ".tar.gz", "application/x-gtar", "Tar, compressed"),
                      Replay.entry("OUTG", "ttxt", 20, ".out", "text/x-out", "Outgoing only"),
                      Replay.entry("INCO", "ttxt", 36, ".inc", "text/x-inc", "Incoming only"),
                      Replay.entry("TEXT", "MOSS", 4, ".html", "text/html", "Web page"),
                      Replay.entry("BARE", "ttxt", 4, "", "text/x-bare", "No extension")] { r.map.append(entry) }
        r.count("eight")
        r.show("index 0 position 77") { try $0.position(at: 0) }
        for (index, position) in try r.map.positions().enumerated() {
            r.show("index \(index + 1) position \(position)") { try $0.position(at: index + 1) }
        }
        r.show("at the end") { $0.bytes.count }
        r.show("before the start") { _ in -1 }
        for file in ["read me.txt", "READ ME.TXT", "read me.txt.bak", ".txt", "txt", "a.gz", "a.tar", "a.tar.gz", "a.out", "a.inc", "a.none", ""] {
            r.name(file)
        }
        r.type("TEXT", "ttxt", "")
        r.type("TEXT", "MOSS", "")
        r.type("TEXT", "MOSS", "a.txt")
        r.type("TEXT", "ttxt", "a.html")
        r.type("TEXT", "none", "a.html")
        r.type("TEXT", "none", "")
        r.type("Gzip", "none", "a.gz")
        r.type("Gzip", "SITx", "a.gz")
        r.type("OUTG", "ttxt", "")
        r.type("INCO", "ttxt", "")
        r.type("none", "ttxt", "a.txt")
        r.type(FourCharCode(0), FourCharCode(0), "a.txt")
        r.change("set at 0") { try $0.set(Replay.entry("TEXT", "ttxt", 4, ".text", "text/plain", "Longer text"), at: 0) }
        r.count("set")
        r.show("at 0") { _ in 0 }
        r.show("after it") { _ in first + 8 }
        r.change("delete 0") { try $0.remove(at: 0) }
        r.count("deleted")
        r.show("at 0") { _ in 0 }
        r.change("delete the end") { try $0.remove(at: $0.bytes.count) }
        r.map.append(Replay.entry("TEXT", "ttxt", 4, ".gz", "text/x-second", "Second"))
        r.map.append(Replay.entry("Gzip", "SITx", 5, ".gz", "application/x-other", "Other"))
        r.name("a.gz")
        r.name("a.tar.gz")
        r.type("Gzip", "SITx", "a.gz")
        r.type("Gzip", "none", "a.gz")
        r.type("Gzip", "none", "a.tar.gz")
        r.type("Gzip", "Gzip", "a.tar.gz")
        r.type("Gzip", "SITx", "")
        r.type("Gzip", "none", "")
        var over = InternetConfigMap(isBigEndian: false)
        over.append(text)
        r.map = InternetConfigMap(bytes: over.bytes + [0, 0, 0], isBigEndian: false)
        r.count("with 3 bytes over")

        // Where Graphite differs, or the capture is about macOS itself.
        let left = ["start", "version", "index 9 ", "inside an entry", "add with a longer", "count cut short"]
        let end = try #require(capture.firstIndex { $0.hasPrefix("get missing") })
        let expected = capture[..<end].filter { line in !left.contains { line.hasPrefix($0) } }
        #expect(r.lines.count == expected.count)
        for (line, reference) in zip(r.lines, expected) { #expect(line == reference) }
    }

    @Test("An entry's longer fixed part is passed over, and bad data is refused")
    func readsWithCare() throws {
        let line = try #require(capture.first { $0.hasPrefix("add with a longer") })
        let digits = Array(line.split(separator: " ").last!.utf8)
        let bytes = stride(from: 0, to: digits.count, by: 2).map { UInt8(String(decoding: digits[$0..<$0 + 2], as: UTF8.self), radix: 16)! }
        #expect(try InternetConfigMap(bytes: bytes, isBigEndian: false).entry(at: 0) == Replay.entry("TEXT", "ttxt", 4, ".txt", "text/plain", "Text"))
        // Every length a table can be cut to, and every value of its lengths' low bytes.
        for length in 1..<bytes.count {
            let cut = InternetConfigMap(bytes: Array(bytes[..<length]), isBigEndian: false)
            #expect(throws: MacError.preferenceData) { try cut.positions() }
            #expect(throws: MacError.preferenceData) { try cut.entry(at: 0) }
            #expect(cut.count == (0, .preferenceData))
        }
        for at in 0..<4 {
            for value in UInt8.min...UInt8.max {
                var changed = bytes
                changed[at] = value
                let map = InternetConfigMap(bytes: changed, isBigEndian: false)
                _ = map.count
                _ = try? map.entry(at: 0)
                _ = try? map.position(forIncoming: pascal("a.txt"))
            }
        }
    }

    @Test("A big-endian program's table reads the same")
    func bigEndian() throws {
        let entry = Replay.entry("TEXT", "ttxt", 4, ".txt", "text/plain", "Text")
        var map = InternetConfigMap(isBigEndian: true)
        map.append(entry)
        #expect(Array(map.bytes.prefix(22)) == [0, 52, 0, 22, 0, 7] + Array("TEXTttxtPOST".utf8) + [0, 0, 0, 4])
        #expect(try map.entry(at: 0) == entry)
    }

    @Test("A preference nobody set, as macOS answers")
    func missing() throws {
        var config = InternetConfig(), session = InternetConfig.Session()
        func code(_ body: () throws -> Void) -> Int32 {
            do { try body(); return 0 } catch { return (error as! MacError).code }
        }
        func captured(_ label: String) throws -> Int32 {
            let line = try #require(capture.first { $0.hasPrefix(label + ": ") })
            return try #require(Int32(line.dropFirst(label.count + 2).split(separator: " ")[0]))
        }
        let name = pascal("Graphite Missing")
        #expect(try code { _ = try config.preference(name) } == captured("get missing"))
        #expect(try code { _ = try config.preference(PascalString()) } == captured("get empty key"))
        #expect(try code { try session.end() } == captured("end with no session"))
        #expect(try code { try session.begin(1) } == captured("begin read"))
        #expect(session.permission == .readOnly)
        #expect(try code { try session.end() } == captured("end"))
        #expect(try code { try session.begin(9) } == captured("begin 9"))
        #expect(try code { try config.remove(name) } == captured("delete missing"))
        #expect(try code { _ = try config.key(at: 0) } == captured("index 0"))
    }

    @Test("Preferences are set, locked, counted and deleted as the header says")
    func preferences() throws {
        var config = InternetConfig(), reading = InternetConfig.Session()
        try reading.begin(1)
        let name = pascal("RealName"), other = pascal("Email")
        #expect(throws: MacError.preferencePermission) { try config.set(name, bytes: [1], session: reading) }
        #expect(throws: MacError.parameter) { try config.set(PascalString(), bytes: [1]) }
        #expect(throws: MacError.parameter) { try config.set(name, bytes: nil) }
        #expect(config.count == 0 && config.seed == 0)

        try config.set(name, bytes: [1, 2])
        try config.set(other, bytes: [])
        #expect(config.keys == [name, other] && config.seed == 2)
        #expect(try config.key(at: 2) == other)
        #expect(throws: MacError.preferenceNotFound) { try config.key(at: 3) }

        // The value alone, then the attributes alone.
        try config.set(name, bytes: [3], attributes: .locked)
        #expect(throws: MacError.preferencePermission) { try config.set(name, bytes: [4]) }
        #expect(throws: MacError.preferencePermission) { try config.set(name, bytes: [4], attributes: [.locked, .volatile]) }
        #expect(try config.preference(name) == .init(bytes: [3], attributes: .locked))
        try config.set(name, bytes: nil, attributes: .volatile)
        #expect(try config.preference(name) == .init(bytes: [3], attributes: .volatile))

        // A volatile preference leaves the seed as it is, and so does setting what is there.
        let seed = config.seed
        try config.set(name, bytes: [5])
        try config.set(other, bytes: [])
        #expect(config.seed == seed)
        #expect(throws: MacError.preferencePermission) { try config.remove(other, session: reading) }
        try config.remove(other)
        #expect(config.seed == seed + 1 && config.keys == [name])
        #expect(throws: MacError.preferenceNotFound) { try config.preference(other) }
    }
}
