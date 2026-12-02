import Foundation
import Testing
@testable import GraphiteCore

/// Lines of the Mac OS 9.2.2 capture (ReferenceTests/Retro68,
/// NotificationManager-macos-9.2.2-ppc.txt).
private let capture: [String] = {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    let data = try! Data(contentsOf: root.appendingPathComponent("ReferenceTests/Retro68/NotificationManager-macos-9.2.2-ppc.txt"))
    return String(decoding: data, as: UTF8.self).split(separator: "\r").map(String.init)
}()

/// The guest's records, which the host writes the service's links and nmReserved into.
private struct Records {
    struct Record {
        var link: UInt32 = 0
        var type: Int16 = 8
        var reserved: Int16 = 0
        var refCon = 0
        var hasString = false
        var response = "nil"
    }
    static let a: UInt32 = 0x1000, b: UInt32 = 0x1100, c: UInt32 = 0x1200
    var records: [UInt32: Record] = [a: Record(), b: Record(), c: Record()]
    var manager = NotificationManager()
    var lines: [String] = []

    mutating func fresh(_ address: UInt32) { records[address] = Record() }

    func show(_ label: String, _ address: UInt32, other: UInt32? = nil) -> String {
        let r = records[address]!
        let link = r.link == 0 ? "nil" : (r.link == other ? "set (other)" : "set")
        return "\(label): qLink \(link) qType \(r.type) nmFlags 0000 nmPrivate zero nmReserved \(r.reserved) nmMark 0 "
            + "nmIcon nil nmSound nil nmStr \(r.hasString ? "set" : "nil") nmResp \(r.response) nmRefCon \(r.refCon)"
    }

    mutating func record(_ label: String, _ address: UInt32, other: UInt32? = nil) { lines.append(show(label, address, other: other)) }

    mutating func install(_ label: String, _ address: UInt32) {
        do throws(MacError) {
            let installation = try manager.install(at: address, type: records[address]!.type)
            records[address]!.reserved = installation.reserved
            for write in installation.links { records[write.address]!.link = write.link }
            lines.append("\(label) -> 0")
        } catch {
            lines.append("\(label) -> \(error.code)")
        }
    }

    mutating func remove(_ label: String, _ address: UInt32) {
        do throws(MacError) {
            for write in try manager.remove(at: address, type: records[address]!.type) { records[write.address]!.link = write.link }
            lines.append("\(label) -> 0")
        } catch {
            lines.append("\(label) -> \(error.code)")
        }
    }
}

@Suite struct NotificationManagerTests {

    @Test func matchesTheMacOS9Capture() {
        var m = Records()
        let (a, b, c) = (Records.a, Records.b, Records.c)
        m.lines.append("nmType 8 sizeof(NMRec) 36")
        m.records[a]!.refCon = 77
        m.record("A before install", a, other: b)
        m.install("NMInstall A", a)
        m.record("A after install", a, other: b)
        m.install("NMInstall A again", a)
        m.record("A after second install", a, other: b)
        m.install("NMInstall B", b)
        m.record("A with B queued", a, other: b)
        m.record("B with A queued", b, other: a)
        m.remove("NMRemove A", a)
        m.record("A after remove", a, other: b)
        m.record("B after A removed", b, other: a)
        m.remove("NMRemove A again", a)
        m.remove("NMRemove C never installed", c)
        m.remove("NMRemove B", b)
        m.install("NMInstall A after remove", a)
        m.remove("NMRemove A reinstalled", a)

        m.records[c]!.type = 0
        m.install("NMInstall C with qType 0", c)
        m.record("C after install with qType 0", c, other: a)
        m.remove("NMRemove C with qType 0", c)
        m.records[c]!.type = 99
        m.install("NMInstall C with qType 99", c)
        m.record("C after install with qType 99", c, other: a)
        m.remove("NMRemove C with qType 99", c)

        m.fresh(c)
        m.records[c]!.response = "-1"
        m.records[c]!.hasString = true
        m.install("NMInstall C with nmResp -1 and a message", c)
        m.record("C with nmResp -1", c, other: a)
        m.remove("NMRemove C with nmResp -1", c)
        m.remove("NMRemove C with nmResp -1 again", c)

        m.fresh(a); m.fresh(b); m.fresh(c)
        m.install("install A", a); m.install("install B", b); m.install("install C", c)
        m.lines.removeLast(3)
        m.record("A of three", a, other: b)
        m.record("B of three", b, other: c)
        m.record("C of three", c, other: a)
        m.remove("NMRemove B of three", b)
        m.record("A after B removed", a, other: c)
        m.remove("NMRemove A of three", a)
        m.remove("NMRemove C of three", c)
        m.lines.append("done")

        #expect(m.lines == capture)
    }

    @Test func requestsAreQueuedInOrderAndNotTwice() throws {
        var manager = NotificationManager()
        _ = try manager.install(at: 1, type: 8)
        _ = try manager.install(at: 2, type: 8)
        _ = try manager.install(at: 1, type: 8)
        #expect(manager.requests == [1, 2])
        #expect(try manager.remove(at: 1, type: 8).isEmpty)
        #expect(manager.requests == [2])
    }
}
