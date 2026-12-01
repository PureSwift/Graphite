import Foundation
import Testing
import GraphiteCore
import GraphiteMemory
import GraphiteMixedMode

/// Lines of the Mac OS 9.2.2 capture (ReferenceTests/Retro68,
/// MixedMode-macos-9.2.2-ppc.txt).
private let capture: [String] = {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    let data = try! Data(contentsOf: root.appendingPathComponent("ReferenceTests/Retro68/MixedMode-macos-9.2.2-ppc.txt"))
    return String(decoding: data, as: UTF8.self).split(separator: "\r").map(String.init)
}()

/// The bytes the capture shows after a call's line.
private func capturedBytes(after call: String) -> [UInt8]? {
    guard let index = capture.firstIndex(where: { $0.hasPrefix(call + " ->") }),
          capture[index + 1].hasPrefix("  bytes:") else { return nil }
    let hex = capture[index + 1].dropFirst("  bytes:".count).filter { !$0.isWhitespace }
    return stride(from: 0, to: hex.count, by: 2).map { offset in
        let start = hex.index(hex.startIndex, offsetBy: offset)
        return UInt8(hex[start ..< hex.index(start, offsetBy: 2)], radix: 16)!
    }
}

/// What the capture says a call returned: the letter of a PowerPC target,
/// or the number a 68k one gave.
private func capturedResult(_ call: String) -> String? {
    guard let line = capture.first(where: { $0.hasPrefix(call + " ->") }) else { return nil }
    return line.split(separator: " -> ")[1].split(separator: ";")[0].trimmingCharacters(in: .whitespaces)
}

@Suite struct ProcedureInformationTests {

    @Test func stackBased() throws {
        // uppModalFilterProcInfo: Pascal, a Boolean, three pointers.
        #expect(try ProcedureInformation(rawValue: 0xFD0).layout()
                == .stack(.pascalStackBased, result: .one, parameters: [.four, .four, .four]))
        #expect(try ProcedureInformation(rawValue: 0x3F1).layout()
                == .stack(.cStackBased, result: .four, parameters: [.four, .four]))
        // uppAECoercePtrProcInfo: six parameters and an OSErr.
        #expect(try ProcedureInformation(rawValue: 0x3FFE0).layout()
                == .stack(.pascalStackBased, result: .two, parameters: Array(repeating: .four, count: 6)))
        #expect(try ProcedureInformation(rawValue: 0).layout() == .stack(.pascalStackBased, result: .none, parameters: []))
        #expect(ProcedureInformation.stack(.cStackBased, result: .four, parameters: [.four, .four]).rawValue == 0x3F1)
        let thirteen = ProcedureInformation.stack(parameters: Array(repeating: .two, count: 13))
        #expect(try thirteen.layout() == .stack(.cStackBased, result: .none, parameters: Array(repeating: .two, count: 13)))
    }

    @Test func dispatched() throws {
        #expect(try ProcedureInformation(rawValue: 0xFB9).layout()
                == .dispatched(.d0DispatchedCStackBased, selector: .d0, selectorSize: .two, result: .four, parameters: [.four, .four]))
        #expect(try ProcedureInformation(rawValue: 0xFBE).layout()
                == .dispatched(.stackDispatchedPascalStackBased, selector: .stack, selectorSize: .two,
                               result: .four, parameters: [.four, .four]))
        #expect(try ProcedureInformation(rawValue: 0x7C).layout()
                == .dispatched(.d1DispatchedPascalStackBased, selector: .d1, selectorSize: .one, result: .four, parameters: []))
    }

    @Test func registerBased() throws {
        // A 4-byte result in D1, a long in A0 and a word in D2.
        let value: UInt32 = 2 | 3 << 4 | 1 << 6 | (3 | 4 << 2) << 11 | (2 | 2 << 2) << 16
        #expect(try ProcedureInformation(rawValue: value).layout()
                == .registers(result: .four, resultRegister: .d1, parameters: [
                    RegisterParameter(size: .four, register: .a0), RegisterParameter(size: .two, register: .d2)]))
        // A result in the Z bit, of no size.
        #expect(try ProcedureInformation(rawValue: 2 | 18 << 6).layout()
                == .registers(result: .none, resultRegister: .conditionZ, parameters: []))
        #expect(throws: ProcedureInformationError.resultLocation(.conditionZ)) {
            try ProcedureInformation(rawValue: 2 | 1 << 4 | 18 << 6).layout()
        }
        #expect(throws: ProcedureInformationError.unknownRegister(15)) {
            try ProcedureInformation(rawValue: 2 | 3 << 4 | 15 << 6).layout()
        }
    }

    @Test func specialCases() throws {
        #expect(try ProcedureInformation(rawValue: 15 | 11 << 4).layout() == .specialCase(.gneFilterProc))
        #expect(try ProcedureInformation(rawValue: 15).layout() == .specialCase(.highHook))
        // Mac OS 9.2.2 copied FFFFFFFF into a descriptor; Graphite can't
        // say how to call it.
        #expect(throws: ProcedureInformationError.unknownSpecialCase(0x3F)) {
            try ProcedureInformation(rawValue: 0xFFFF_FFFF).layout()
        }
    }

    @Test func malformed() {
        #expect(throws: ProcedureInformationError.unknownCallingConvention(3)) {
            try ProcedureInformation(rawValue: 3).layout()
        }
        // A parameter after one of no size.
        #expect(throws: ProcedureInformationError.bitsAfterParameters(3 << 8)) {
            try ProcedureInformation(rawValue: 1 | 3 << 8).layout()
        }
        #expect(throws: ProcedureInformationError.bitsAfterParameters(1 << 10)) {
            try ProcedureInformation(rawValue: 15 | 1 << 10).layout()
        }
    }
}

@Suite struct RoutineDescriptorTests {

    /// Graphite writes the bytes Mac OS 9.2.2's NewRoutineDescriptor did,
    /// whatever the procedure information and ISA.
    @Test(arguments: [(UInt32(0), UInt8(1)), (0xFD0, 1), (0x3F1, 1), (0xFFFF_FFFF, 1),
                      (0xFD0, 0), (0xFD0, 2), (0xFD0, 0x10), (0xFD0, 0x11)])
    func newRoutineDescriptorBytes(information: UInt32, isa: UInt8) throws {
        let hex = String(format: "%08X", information)
        let call = isa == 1
            ? "NewRoutineDescriptor(12345678, \(hex), PowerPC)"
            : "NewRoutineDescriptor(12345678, \(hex), ISA \(String(format: "%02X", isa)))"
        let expected = try #require(capturedBytes(after: call))
        let descriptor = RoutineDescriptor(procedure: 0x1234_5678, procedureInformation: ProcedureInformation(rawValue: information),
                                           isa: InstructionSetArchitecture(rawValue: isa))
        #expect(descriptor.bytes == expected)
        #expect(try RoutineDescriptor(expected) == descriptor)
    }

    @Test func newFatRoutineDescriptorBytes() throws {
        let expected = try #require(capturedBytes(after: "NewFatRoutineDescriptor(11111110, 22222220, 00000FD0)"))
        let descriptor = RoutineDescriptor(m68k: 0x1111_1110, powerPC: 0x2222_2220,
                                           procedureInformation: ProcedureInformation(rawValue: 0xFD0))
        #expect(descriptor.bytes == expected)
        #expect(descriptor.size == 52)
        #expect(try RoutineDescriptor(expected) == descriptor)
    }

    @Test func malformed() {
        let good = RoutineDescriptor(procedure: 0x2000, procedureInformation: ProcedureInformation(rawValue: 0), isa: .powerPC).bytes
        #expect(throws: RoutineDescriptorError.notADescriptor(0x7007)) { try RoutineDescriptor([0x70, 0x07, 0x4E, 0x75]) }
        var version = good
        version[2] = 6
        #expect(throws: RoutineDescriptorError.unsupportedVersion(6)) { try RoutineDescriptor(version) }
        var negative = good
        negative[10] = 0xFF; negative[11] = 0xFF
        #expect(throws: RoutineDescriptorError.noRecords(-1)) { try RoutineDescriptor(negative) }
        var two = good
        two[11] = 1
        #expect(throws: RoutineDescriptorError.truncated(needed: 52, available: 32)) { try RoutineDescriptor(two) }
        #expect(throws: RoutineDescriptorError.truncated(needed: 12, available: 2)) { try RoutineDescriptor([0xAA, 0xFE]) }
    }
}

@Suite struct MixedModeTests {

    private let plain = ProcedureInformation(rawValue: 0x3F1)
    private let base: UInt32 = 0x8000

    private func record(_ isa: InstructionSetArchitecture, _ target: UInt32, flags: RoutineFlags = [],
                        selector: UInt32 = 0) -> RoutineRecord {
        RoutineRecord(procedureInformation: plain, isa: isa, flags: flags, procDescriptor: target, selector: selector)
    }

    /// The routine the capture's call ran, from the records it built:
    /// PowerPC targets by letter and 68k ones by the number they return.
    private func ran(_ records: [(InstructionSetArchitecture, String)], flags: [RoutineFlags]? = nil,
                     descriptorFlags: RoutineDescriptorFlags = []) throws -> String {
        let built = records.enumerated().map { index, entry in
            record(entry.0, UInt32(0x1000 + index * 0x10), flags: flags?[index] ?? [], selector: UInt32(index))
        }
        let descriptor = RoutineDescriptor(records: built, flags: descriptorFlags)
        let invocation = try MixedMode.invocation(of: descriptor, at: base, procedureInformation: plain)
        return records[try #require(invocation.recordIndex)].1
    }

    /// The records each captured call built, and Graphite's choice against
    /// what Mac OS 9.2.2 ran.
    @Test func recordSelectionMatchesTheCapture() throws {
        let a = (InstructionSetArchitecture.powerPC, "A"), b = (InstructionSetArchitecture.powerPC, "B")
        let c = (InstructionSetArchitecture.powerPC, "C")
        let m7 = (InstructionSetArchitecture.m68k, "7"), m8 = (InstructionSetArchitecture.m68k, "8")
        let m6 = (InstructionSetArchitecture.m68k, "6")
        let cases: [(String, [(InstructionSetArchitecture, String)], [RoutineFlags]?, RoutineDescriptorFlags)] = [
            ("records 68k 7, PowerPC A", [m7, a], nil, []),
            ("records PowerPC A, 68k 7", [a, m7], nil, []),
            ("records PowerPC A, PowerPC B", [a, b], nil, []),
            ("records 68k 7, 68k 8", [m7, m8], nil, []),
            ("records PowerPC A, B, C", [a, b, c], nil, []),
            ("records 68k 7, PowerPC A, PowerPC B", [m7, a, b], nil, []),
            ("records PowerPC A, PowerPC B, 68k 7", [a, b, m7], nil, []),
            ("records PowerPC A kUseNativeISA, 68k 7", [a, m7], [.useNativeISA, []], []),
            ("records 68k 7 kUseNativeISA, PowerPC A", [m7, a], [.useNativeISA, []], []),
            ("records PowerPC A kUseNativeISA, PowerPC B", [a, b], [.useNativeISA, []], []),
            ("records PowerPC A, PowerPC B kUseNativeISA", [a, b], [[], .useNativeISA], []),
            ("selector 5 (A)", [a, b, c], [[], .dontPassSelector, .isDispatchedDefaultRoutine], []),
            ("selector 7 (none; C is the default)", [a, b, c], [[], .dontPassSelector, .isDispatchedDefaultRoutine], []),
            ("A 0, B 1, C 2, 68k 6 3: selector 3", [a, b, c, m6], nil, []),
            ("selector 4 in 68k 7 and PowerPC A", [m7, a], nil, []),
            ("A 100, B 101, C 102: selector 0", [a, b, c], nil, .selectorsAreIndexable),
            ("A 100, B 101, C 102: selector 2", [a, b, c], nil, .selectorsAreIndexable),
            ("A 0, B 1, C 2: selector 0", [a, b, c], nil, []),
            ("selector 6, no default", [a], nil, []),
        ]
        for (call, records, flags, descriptorFlags) in cases {
            let expected = try #require(capturedResult(call), "\(call) isn't in the capture")
            #expect(try ran(records, flags: flags, descriptorFlags: descriptorFlags) == expected, "\(call)")
        }
        // routineCount 0 with a second record after it: only record 0 counts.
        #expect(capturedResult("records PowerPC A, PowerPC B, routineCount 0") == "A")
        #expect(try ran([a]) == "A")
    }

    @Test func targets() throws {
        #expect(try MixedMode.target(of: record(.m68k, 0x40, flags: .procDescriptorIsRelative), descriptorAt: base)
                == .m68k(entry: base + 0x40))
        #expect(try MixedMode.target(of: record(.m68k, 0x4000), descriptorAt: base) == .m68k(entry: 0x4000))
        #expect(try MixedMode.target(of: record(.powerPC, 0x4000), descriptorAt: base) == .powerPC(transitionVector: 0x4000))
        #expect(try MixedMode.target(of: record(.powerPC, 0x40, flags: [.procDescriptorIsRelative, .fragmentNeedsPreparing]),
                                     descriptorAt: base) == .unpreparedFragment(container: base + 0x40))
        // Mac OS 9.2.2 crashed on this one: the capture stops before its line.
        #expect(capture.last == "# Relative PowerPC, not needing preparation")
        #expect(throws: MixedModeError.relativePreparedPowerPC(offset: 0x40)) {
            try MixedMode.target(of: record(.powerPC, 0x40, flags: .procDescriptorIsRelative), descriptorAt: base)
        }
        #expect(throws: MixedModeError.preparationWithoutRelativeTarget(.fragmentNeedsPreparing)) {
            try MixedMode.target(of: record(.powerPC, 0x4000, flags: .fragmentNeedsPreparing), descriptorAt: base)
        }
        #expect(throws: MixedModeError.unsupportedISA(.cfm68k)) {
            try MixedMode.target(of: record(.cfm68k, 0x4000), descriptorAt: base)
        }
        #expect(throws: MixedModeError.unsupportedISA(InstructionSetArchitecture(rawValue: 2))) {
            try MixedMode.target(of: record(InstructionSetArchitecture(rawValue: 2), 0x4000), descriptorAt: base)
        }
    }

    @Test func guestMemory() throws {
        let memory = ByteGuestMemory(base: 0x1000, count: 4096)
        let zone = HeapZone(memory: memory, range: 0x1000 ..< 0x2000)
        let upp = try MixedMode.newRoutineDescriptor(0x3000, plain, .powerPC, in: zone)
        #expect(try zone.pointerSize(upp) == 32)
        let invocation = try MixedMode.invocation(of: upp, in: memory, procedureInformation: plain)
        #expect(invocation.target == .powerPC(transitionVector: 0x3000))
        #expect(invocation.record?.flags == .useNativeISA)
        #expect(invocation.recordIndex == 0)
        try MixedMode.disposeRoutineDescriptor(upp, in: zone)

        let fat = try MixedMode.newFatRoutineDescriptor(m68k: 0x1800, powerPC: 0x3000, plain, in: zone)
        #expect(try zone.pointerSize(fat) == 52)
        #expect(try MixedMode.invocation(of: fat, in: memory, procedureInformation: plain).target
                == .powerPC(transitionVector: 0x3000))

        // As on Mac OS 9.2.2: no descriptor for a nil procedure, and nil is
        // fine to dispose.
        #expect(try MixedMode.newRoutineDescriptor(0, plain, .powerPC, in: zone) == 0)
        try MixedMode.disposeRoutineDescriptor(0, in: zone)
        #expect(zone.memError == 0)

        // 68k code given without a descriptor ran as 68k code.
        #expect(capturedResult("68k code without a descriptor") == "7")
        let code = try zone.newPointer(4)
        try memory.write([0x70, 0x07, 0x4E, 0x75], at: code)
        let m68k = try MixedMode.invocation(of: code, in: memory, procedureInformation: plain)
        #expect(m68k.target == .m68k(entry: code))
        #expect(m68k.record == nil)

        #expect(throws: MixedModeError.nilProcedure) { try MixedMode.invocation(of: 0, in: memory, procedureInformation: plain) }
        #expect(throws: MixedModeError.descriptor(.memory(.memoryAddress))) {
            try MixedMode.invocation(of: 0x9000, in: memory, procedureInformation: plain)
        }
        // A header whose records run past the guest's memory.
        try memory.write(Array(RoutineDescriptor(m68k: 0, powerPC: 0, procedureInformation: plain).bytes.prefix(12)), at: 0x1FF0)
        #expect(throws: MixedModeError.descriptor(.memory(.memoryAddress))) {
            try MixedMode.invocation(of: 0x1FF0, in: memory, procedureInformation: plain)
        }
    }
}
