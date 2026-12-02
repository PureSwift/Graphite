import Foundation
import Testing
@testable import GraphiteCore

// Foundation on macOS has types of these names.
private typealias ProcessSerialNumber = GraphiteCore.ProcessSerialNumber
private typealias FourCharCode = GraphiteCore.FourCharCode

/// Lines of the Mac OS 9.2.2 capture (ReferenceTests/Retro68,
/// ProcessManager-macos-9.2.2-ppc.txt).
private let capture: [String] = {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    let data = try! Data(contentsOf: root.appendingPathComponent("ReferenceTests/Retro68/ProcessManager-macos-9.2.2-ppc.txt"))
    return String(decoding: data, as: UTF8.self).split(separator: "\r").map(String.init)
}()

private func hex8(_ value: UInt32) -> String {
    let text = String(value, radix: 16, uppercase: true)
    return String(repeating: "0", count: 8 - text.count) + text
}

private func text(_ psn: ProcessSerialNumber) -> String { "\(hex8(psn.high)):\(hex8(psn.low))" }
private func code(_ value: FourCharCode) -> String { "'\(value.string)'" }

/// The processes the capture found running, as the Process Manager listed them.
private func capturedManager() -> ProcessManager {
    func process(_ name: String, _ number: UInt32, _ type: FourCharCode, _ signature: FourCharCode, _ mode: UInt32,
                 launcher: ProcessSerialNumber = .system, active: UInt32 = 1) -> ProcessRecord {
        ProcessRecord(name: PascalString(name)!, number: ProcessSerialNumber(low: number), type: type, signature: signature,
                      mode: mode, location: 0x1000, size: 0x10_0000, freeMemory: 0x1000, launcher: launcher,
                      launchDate: 1, activeTime: active, applicationVolume: -1, applicationParent: 2)
    }
    let finder = ProcessSerialNumber(low: 0x01F2_0001)
    return ProcessManager(processes: [
        process("Application Switcher", 0x01EA_0001, "appe", "apsw", 0x5CE4),
        process("Control Strip Extension", 0x01EC_0001, "appe", "sdev", 0x5CC8),
        process("DVD AutoLauncher", 0x01EE_0001, "appe", "dval", 0x5DE0),
        process("FBC Indexing Scheduler", 0x01EF_0001, "appe", "fbcb", 0x14E0),
        process("Folder Actions", 0x01F0_0001, "appe", "ssrv", 0x5CC0),
        process("Finder", 0x01F2_0001, "FNDR", "MACS", 0x17BEC, launcher: .none),
        process("File Sharing Extension", 0x0204_0002, "INIT", "hhgg", 0x43EC0, launcher: finder),
        process("ProcessManagerCapture", 0x0227_0001, "APPL", "????", 0x80, launcher: finder, active: 0),
    ], current: ProcessSerialNumber(low: 0x0227_0001), front: finder)
}

/// What the probe wrote for GetProcessInformation, line by line.
private func informationLines(_ label: String, _ psn: ProcessSerialNumber, _ manager: ProcessManager) -> [String] {
    let number = text(psn)
    guard let info = try? manager.information(for: psn) else {
        return ["\(label) \(number): GetProcessInformation -> -600"]
    }
    let tag = "\(label) \(number)"
    return [
        "\(tag): name \"\(info.name.string)\" type \(code(info.type)) signature \(code(info.signature)) mode \(hex8(info.mode)) length 60",
        "\(tag): location \(info.location != 0 ? "set" : "nil") size \(info.size != 0 ? "nonzero" : "zero") "
            + "free \(info.freeMemory != 0 ? "nonzero" : "zero") launcher \(text(info.launcher)) "
            + "launchDate \(info.launchDate != 0 ? "nonzero" : "zero") activeTime \(info.activeTime != 0 ? "nonzero" : "zero")",
        "\(tag): spec vRefNum \(info.applicationVolume != 0 ? "set" : "zero") parID \(info.applicationParent != 0 ? "set" : "zero") "
            + "name \"\(info.applicationName.string)\"",
    ]
}

@Suite struct ProcessManagerTests {

    @Test func matchesTheMacOS9Capture() throws {
        let manager = capturedManager()
        let current = manager.currentProcess()
        let bogus = ProcessSerialNumber(high: 0x1234, low: 0x5678)
        var lines = ["GetCurrentProcess -> 0 \(text(current))"]
        lines += informationLines("self", current, manager)
        let front = manager.frontProcess()
        lines.append("GetFrontProcess -> 0 \(text(front))")
        lines.append("SameProcess self front \(text(current)) \(text(front)) -> 0 result \(manager.same(current, front) ? 1 : 0)")

        var psn = ProcessSerialNumber.none
        var index = 0
        while true {
            do {
                psn = try manager.nextProcess(after: psn)
            } catch {
                #expect(error == .processNotFound)
                lines.append("GetNextProcess[\(index)] -> -600 \(text(.none))")
                break
            }
            lines.append("GetNextProcess[\(index)] -> 0 \(text(psn))")
            lines += informationLines("listed", psn, manager)
            index += 1
        }

        lines += informationLines("kCurrentProcess", .current, manager)
        lines += informationLines("kSystemProcess", .system, manager)
        lines += informationLines("kNoProcess", .none, manager)
        lines += informationLines("bogus", bogus, manager)
        func same(_ label: String, _ a: ProcessSerialNumber, _ b: ProcessSerialNumber) {
            lines.append("SameProcess \(label) \(text(a)) \(text(b)) -> 0 result \(manager.same(a, b) ? 1 : 0)")
        }
        same("self self", current, current)
        same("self kCurrentProcess", current, .current)
        same("kCurrentProcess kCurrentProcess", .current, .current)
        same("self kSystemProcess", current, .system)
        same("self kNoProcess", current, .none)
        same("self bogus", current, bogus)
        same("bogus bogus", bogus, bogus)
        for (label, start) in [("bogus", bogus), ("kCurrentProcess", ProcessSerialNumber.current)] {
            #expect(throws: MacError.self) { try manager.nextProcess(after: start) }
            lines.append("GetNextProcess \(label) -> -600 \(text(.none))")
        }

        #expect(try manager.information(for: current).applicationName.string == "ProcessManagerCapture")
        lines.append("GetProcessInformation without name or spec -> 0 length 60")
        #expect(throws: MacError.parameter) { try manager.information(for: current, recordLength: 4) }
        lines.append("GetProcessInformation with length 4 -> -50 name 0")

        var changing = manager
        try changing.setFrontProcess(current)
        lines.append("SetFrontProcess self -> 0")
        #expect(throws: MacError.processNotFound) { try changing.setFrontProcess(bogus) }
        lines.append("SetFrontProcess bogus -> -600")
        lines.append("GetFrontProcess after -> 0 \(text(changing.frontProcess()))")
        lines.append("SameProcess self front after \(text(current)) \(text(changing.frontProcess())) -> 0 result "
                     + "\(changing.same(current, changing.frontProcess()) ? 1 : 0)")
        lines.append("done")

        #expect(lines == capture)
    }

    @Test func aProcessComesForwardWhenTheHostBringsIt() throws {
        var manager = capturedManager()
        try manager.bringToFront(manager.current)
        #expect(manager.frontProcess() == manager.current)
        #expect(manager.same(manager.current, manager.frontProcess()))
        #expect(throws: MacError.processNotFound) { try manager.bringToFront(.system) }
    }
}
