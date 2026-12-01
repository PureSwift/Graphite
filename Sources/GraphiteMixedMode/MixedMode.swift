// The Mixed Mode Manager's policy, as data: which routine a universal
// procedure pointer calls and where its code is, for the host to run. The
// host runs the code; Graphite decides what code it is.
//
// The rules are Mac OS 9.2.2's, from ReferenceTests/Retro68/
// MixedMode-macos-9.2.2-ppc.txt, for CallUniversalProc from PowerPC code.
// Where Mac OS 9 crashed, or the capture didn't go, Graphite throws rather
// than guess.

import GraphiteCore
import GraphiteMemory

/// The code a universal procedure pointer reaches.
public enum RoutineTarget: Hashable, Sendable {

    /// A 68k entry point. Graphite never treats one as PowerPC code.
    case m68k(entry: UInt32)

    /// A PowerPC transition vector: code and TOC addresses.
    case powerPC(transitionVector: UInt32)

    /// A PowerPC fragment the Code Fragment Manager must prepare first; its
    /// main symbol is the routine.
    case unpreparedFragment(container: UInt32)
}

/// What the host runs for a call through a universal procedure pointer.
public struct MixedModeInvocation: Hashable, Sendable {

    public var target: RoutineTarget

    /// The record that was chosen, or nil for 68k code given without a
    /// descriptor.
    public var record: RoutineRecord?

    public var recordIndex: Int?

    /// The caller's procedure information, which describes the arguments
    /// as the caller passes them. On Mac OS 9 a PowerPC target got them as
    /// given: a dispatched call's selector first, whatever the record's
    /// flags said.
    public var procedureInformation: ProcedureInformation

    public init(target: RoutineTarget, record: RoutineRecord?, recordIndex: Int?,
                procedureInformation: ProcedureInformation) {
        self.target = target
        self.record = record
        self.recordIndex = recordIndex
        self.procedureInformation = procedureInformation
    }
}

/// A universal procedure pointer that Graphite won't resolve.
public enum MixedModeError: Error, Hashable, Sendable {

    case descriptor(RoutineDescriptorError)

    /// The chosen record names an instruction set or runtime Graphite
    /// doesn't run: CFM-68k, or one NewRoutineDescriptor took as given.
    case unsupportedISA(InstructionSetArchitecture)

    /// A PowerPC record with a relative target that doesn't need
    /// preparing: Mac OS 9.2.2 jumped to the offset itself and crashed.
    case relativePreparedPowerPC(offset: UInt32)

    /// A record that needs preparing with an absolute target, or a 68k one
    /// that needs preparing: Inside Macintosh allows neither.
    case preparationWithoutRelativeTarget(RoutineFlags)

    /// A nil universal procedure pointer.
    case nilProcedure
}

public enum MixedMode {

    /// The record CallUniversalProc runs for a PowerPC caller on Mac OS
    /// 9.2.2: record 0 when there's one, and otherwise record 1, whatever
    /// the records' instruction sets, flags and selectors and the
    /// descriptor's flags. That's where a fat descriptor keeps its PowerPC
    /// routine. Mac OS 9 did no dispatching on a selector there.
    public static func recordIndex(forPowerPCCaller descriptor: RoutineDescriptor) -> Int {
        descriptor.records.count > 1 ? 1 : 0
    }

    /// Where a record's code is, for a descriptor at `base`.
    public static func target(of record: RoutineRecord, descriptorAt base: UInt32) throws(MixedModeError) -> RoutineTarget {
        let relative = record.flags.contains(.procDescriptorIsRelative)
        let preparing = record.flags.contains(.fragmentNeedsPreparing)
        let address = relative ? base &+ record.procDescriptor : record.procDescriptor
        switch record.isa {
        case .m68k:
            guard !preparing else { throw .preparationWithoutRelativeTarget(record.flags) }
            return .m68k(entry: address)
        case .powerPC:
            switch (relative, preparing) {
            case (false, false): return .powerPC(transitionVector: address)
            case (true, true): return .unpreparedFragment(container: address)
            case (true, false): throw .relativePreparedPowerPC(offset: record.procDescriptor)
            case (false, true): throw .preparationWithoutRelativeTarget(record.flags)
            }
        default:
            throw .unsupportedISA(record.isa)
        }
    }

    /// What CallUniversalProc from PowerPC code runs for a descriptor at
    /// `base`.
    public static func invocation(of descriptor: RoutineDescriptor, at base: UInt32,
                                  procedureInformation: ProcedureInformation) throws(MixedModeError) -> MixedModeInvocation {
        let index = recordIndex(forPowerPCCaller: descriptor)
        let record = descriptor.records[index]
        return MixedModeInvocation(target: try target(of: record, descriptorAt: base), record: record,
                                   recordIndex: index, procedureInformation: procedureInformation)
    }

    /// What CallUniversalProc from PowerPC code runs for a universal
    /// procedure pointer in guest memory. One that doesn't start with the
    /// Mixed Mode trap is 68k code, as on Mac OS 9.
    public static func invocation(of procedure: UInt32, in memory: any GuestMemory,
                                  procedureInformation: ProcedureInformation) throws(MixedModeError) -> MixedModeInvocation {
        guard procedure != 0 else { throw .nilProcedure }
        let descriptor: RoutineDescriptor
        do {
            descriptor = try read(at: procedure, from: memory)
        } catch .notADescriptor {
            return MixedModeInvocation(target: .m68k(entry: procedure), record: nil, recordIndex: nil,
                                       procedureInformation: procedureInformation)
        } catch {
            throw .descriptor(error)
        }
        return try invocation(of: descriptor, at: procedure, procedureInformation: procedureInformation)
    }

    /// Reads a routine descriptor from guest memory.
    public static func read(at address: UInt32, from memory: any GuestMemory) throws(RoutineDescriptorError) -> RoutineDescriptor {
        let header: [UInt8]
        do {
            let trap = try memory.read(address, count: 2)
            guard trap == [0xAA, 0xFE] else { throw RoutineDescriptorError.notADescriptor(UInt16(trap[0]) << 8 | UInt16(trap[1])) }
            header = try memory.read(address, count: RoutineDescriptor.headerSize)
        } catch let error as RoutineDescriptorError {
            throw error
        } catch let error as MacError {
            throw .memory(error)
        } catch {
            preconditionFailure("\(error)")
        }
        let last = Int16(bitPattern: UInt16(header[10]) << 8 | UInt16(header[11]))
        guard last >= 0 else { throw .noRecords(last) }
        do {
            return try RoutineDescriptor(memory.read(address, count: RoutineDescriptor.size(records: Int(last) + 1)))
        } catch let error as RoutineDescriptorError {
            throw error
        } catch let error as MacError {
            throw .memory(error)
        } catch {
            preconditionFailure("\(error)")
        }
    }

    /// NewRoutineDescriptor: a nonrelocatable block in `zone` holding a
    /// one-record descriptor with kUseNativeISA and the ISA as given. A nil
    /// procedure gives nil, with no error, as on Mac OS 9.2.2.
    public static func newRoutineDescriptor(_ procedure: UInt32, _ information: ProcedureInformation,
                                            _ isa: InstructionSetArchitecture, in zone: HeapZone) throws(MacError) -> UInt32 {
        guard procedure != 0 else { return 0 }
        return try place(RoutineDescriptor(procedure: procedure, procedureInformation: information, isa: isa), in: zone)
    }

    /// NewFatRoutineDescriptor: a 68k record and a PowerPC one, no flags.
    public static func newFatRoutineDescriptor(m68k: UInt32, powerPC: UInt32, _ information: ProcedureInformation,
                                               in zone: HeapZone) throws(MacError) -> UInt32 {
        try place(RoutineDescriptor(m68k: m68k, powerPC: powerPC, procedureInformation: information), in: zone)
    }

    /// DisposeRoutineDescriptor: DisposePtr, so nil is fine.
    public static func disposeRoutineDescriptor(_ descriptor: UInt32, in zone: HeapZone) throws(MacError) {
        guard descriptor != 0 else { return }
        try zone.disposePointer(descriptor)
    }

    private static func place(_ descriptor: RoutineDescriptor, in zone: HeapZone) throws(MacError) -> UInt32 {
        let bytes = descriptor.bytes
        let address = try zone.newPointer(Int32(bytes.count))
        try zone.memory.write(bytes, at: address)
        return address
    }
}
