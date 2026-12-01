// Routine descriptors as the guest keeps them: a 12-byte header that starts
// with the Mixed Mode trap word, then 20-byte routine records, big-endian
// and two-byte aligned. A universal procedure pointer points at one, or, on
// a PowerPC Mac, straight at 68k code.

import GraphiteCore

/// An instruction set and the runtime its code expects: the architecture in
/// the low four bits and the runtime in the high four.
public struct InstructionSetArchitecture: RawRepresentable, Hashable, Sendable {

    public var rawValue: UInt8

    public init(rawValue: UInt8) {
        self.rawValue = rawValue
    }

    /// 68k code with the classic runtime.
    public static let m68k = InstructionSetArchitecture(rawValue: 0x00)

    /// PowerPC code.
    public static let powerPC = InstructionSetArchitecture(rawValue: 0x01)

    /// 68k code with CFM-68k's runtime.
    public static let cfm68k = InstructionSetArchitecture(rawValue: 0x10)
}

/// A routine record's flags.
public struct RoutineFlags: OptionSet, Hashable, Sendable {

    public var rawValue: UInt16

    public init(rawValue: UInt16) {
        self.rawValue = rawValue
    }

    /// The target is an offset from the descriptor's start.
    public static let procDescriptorIsRelative = RoutineFlags(rawValue: 0x01)

    /// The target is a PowerPC fragment the Code Fragment Manager has yet
    /// to prepare.
    public static let fragmentNeedsPreparing = RoutineFlags(rawValue: 0x02)

    /// Run the routine in the native instruction set: what
    /// NewRoutineDescriptor sets on Mac OS 9.
    public static let useNativeISA = RoutineFlags(rawValue: 0x04)

    /// A dispatched routine isn't given its selector.
    public static let dontPassSelector = RoutineFlags(rawValue: 0x08)

    /// The routine a dispatched call goes to when no record has its selector.
    public static let isDispatchedDefaultRoutine = RoutineFlags(rawValue: 0x10)

    /// The flags Inside Macintosh defines.
    public static let known: RoutineFlags = [.procDescriptorIsRelative, .fragmentNeedsPreparing, .useNativeISA,
                                             .dontPassSelector, .isDispatchedDefaultRoutine]
}

/// One routine of a descriptor.
public struct RoutineRecord: Hashable, Sendable {

    public static let size = 20

    public var procedureInformation: ProcedureInformation

    public var reserved1: UInt8

    public var isa: InstructionSetArchitecture

    public var flags: RoutineFlags

    /// An address, or an offset from the descriptor's start: of 68k code,
    /// a PowerPC transition vector, or a fragment to prepare.
    public var procDescriptor: UInt32

    public var reserved2: UInt32

    /// A dispatched routine's selector.
    public var selector: UInt32

    public init(procedureInformation: ProcedureInformation, isa: InstructionSetArchitecture,
                flags: RoutineFlags = [], procDescriptor: UInt32, selector: UInt32 = 0,
                reserved1: UInt8 = 0, reserved2: UInt32 = 0) {
        self.procedureInformation = procedureInformation
        self.reserved1 = reserved1
        self.isa = isa
        self.flags = flags
        self.procDescriptor = procDescriptor
        self.reserved2 = reserved2
        self.selector = selector
    }
}

/// A routine descriptor's own flags.
public struct RoutineDescriptorFlags: OptionSet, Hashable, Sendable {

    public var rawValue: UInt8

    public init(rawValue: UInt8) {
        self.rawValue = rawValue
    }

    /// A dispatched call's selector is the index of its record.
    public static let selectorsAreIndexable = RoutineDescriptorFlags(rawValue: 0x01)
}

/// Bytes that aren't a routine descriptor Graphite takes.
public enum RoutineDescriptorError: Error, Hashable, Sendable {

    /// The first two bytes aren't the Mixed Mode trap, 0xAAFE: on a PowerPC
    /// Mac, a pointer to 68k code.
    case notADescriptor(UInt16)

    /// A version other than 7, the only one there is.
    case unsupportedVersion(UInt8)

    /// A negative routineCount, the index of the last record.
    case noRecords(Int16)

    /// Fewer bytes than the header and records need.
    case truncated(needed: Int, available: Int)

    /// The guest's memory refused a read.
    case memory(MacError)
}

/// A routine descriptor: the target of a universal procedure pointer.
public struct RoutineDescriptor: Hashable, Sendable {

    public static let trapWord: UInt16 = 0xAAFE

    public static let currentVersion: UInt8 = 7

    public static let headerSize = 12

    public var version: UInt8

    public var flags: RoutineDescriptorFlags

    public var reserved1: UInt32

    public var reserved2: UInt8

    public var selectorInfo: UInt8

    /// At least one; the header stores the last one's index.
    public var records: [RoutineRecord]

    public init(records: [RoutineRecord], flags: RoutineDescriptorFlags = [],
                version: UInt8 = currentVersion, reserved1: UInt32 = 0, reserved2: UInt8 = 0, selectorInfo: UInt8 = 0) {
        precondition(!records.isEmpty && records.count <= Int(Int16.max) + 1)
        self.version = version
        self.flags = flags
        self.reserved1 = reserved1
        self.reserved2 = reserved2
        self.selectorInfo = selectorInfo
        self.records = records
    }

    /// What NewRoutineDescriptor gives on Mac OS 9.2.2: one record with
    /// the ISA as passed and kUseNativeISA.
    public init(procedure: UInt32, procedureInformation: ProcedureInformation, isa: InstructionSetArchitecture) {
        self.init(records: [RoutineRecord(procedureInformation: procedureInformation, isa: isa,
                                          flags: .useNativeISA, procDescriptor: procedure)])
    }

    /// What NewFatRoutineDescriptor gives on Mac OS 9.2.2: a 68k record,
    /// then a PowerPC one, neither with any flags.
    public init(m68k: UInt32, powerPC: UInt32, procedureInformation: ProcedureInformation) {
        self.init(records: [
            RoutineRecord(procedureInformation: procedureInformation, isa: .m68k, procDescriptor: m68k),
            RoutineRecord(procedureInformation: procedureInformation, isa: .powerPC, procDescriptor: powerPC),
        ])
    }

    /// The bytes one of `count` records takes.
    public static func size(records count: Int) -> Int {
        headerSize + count * RoutineRecord.size
    }

    public var size: Int { Self.size(records: records.count) }

    /// The header's routineCount: the index of the last record.
    private static func routineCount(_ bytes: [UInt8]) -> Int16 {
        Int16(bitPattern: UInt16(bytes[10]) << 8 | UInt16(bytes[11]))
    }

    /// Reads a descriptor from bytes: at least its header and records.
    public init(_ bytes: [UInt8]) throws(RoutineDescriptorError) {
        guard bytes.count >= 4 else { throw .truncated(needed: Self.headerSize, available: bytes.count) }
        let trap = UInt16(bytes[0]) << 8 | UInt16(bytes[1])
        guard trap == Self.trapWord else { throw .notADescriptor(trap) }
        guard bytes[2] == Self.currentVersion else { throw .unsupportedVersion(bytes[2]) }
        guard bytes.count >= Self.headerSize else { throw .truncated(needed: Self.headerSize, available: bytes.count) }
        let last = Self.routineCount(bytes)
        guard last >= 0 else { throw .noRecords(last) }
        let needed = Self.size(records: Int(last) + 1)
        guard bytes.count >= needed else { throw .truncated(needed: needed, available: bytes.count) }
        func u32(_ offset: Int) -> UInt32 {
            bytes[offset ..< offset + 4].reduce(0) { $0 << 8 | UInt32($1) }
        }
        version = bytes[2]
        flags = RoutineDescriptorFlags(rawValue: bytes[3])
        reserved1 = u32(4)
        reserved2 = bytes[8]
        selectorInfo = bytes[9]
        records = (0 ... Int(last)).map { index in
            let at = Self.headerSize + index * RoutineRecord.size
            return RoutineRecord(procedureInformation: ProcedureInformation(rawValue: u32(at)),
                                 isa: InstructionSetArchitecture(rawValue: bytes[at + 5]),
                                 flags: RoutineFlags(rawValue: UInt16(bytes[at + 6]) << 8 | UInt16(bytes[at + 7])),
                                 procDescriptor: u32(at + 8), selector: u32(at + 16),
                                 reserved1: bytes[at + 4], reserved2: u32(at + 12))
        }
    }

    /// The descriptor's bytes, as the guest keeps them.
    public var bytes: [UInt8] {
        var out: [UInt8] = []
        out.reserveCapacity(size)
        func u16(_ value: UInt16) { out += [UInt8(value >> 8), UInt8(truncatingIfNeeded: value)] }
        func u32(_ value: UInt32) { u16(UInt16(value >> 16)); u16(UInt16(truncatingIfNeeded: value)) }
        u16(Self.trapWord)
        out += [version, flags.rawValue]
        u32(reserved1)
        out += [reserved2, selectorInfo]
        u16(UInt16(records.count - 1))
        for record in records {
            u32(record.procedureInformation.rawValue)
            out += [record.reserved1, record.isa.rawValue]
            u16(record.flags.rawValue)
            u32(record.procDescriptor)
            u32(record.reserved2)
            u32(record.selector)
        }
        return out
    }
}
