// The Process Manager's answers about the programs running: who is running,
// which is the current process and which is in front. The host fills the list
// in; Graphite answers GetCurrentProcess, GetFrontProcess, GetNextProcess,
// GetProcessInformation, SameProcess and SetFrontProcess as Mac OS 9.2.2 did
// (ReferenceTests/Retro68/ProcessManager-macos-9.2.2-ppc.txt).

/// A process serial number: a process's name for as long as it runs.
public struct ProcessSerialNumber: Hashable, Sendable {

    public var high: UInt32
    public var low: UInt32

    public init(high: UInt32 = 0, low: UInt32) {
        self.high = high
        self.low = low
    }

    /// kNoProcess.
    public static var none: ProcessSerialNumber { ProcessSerialNumber(low: 0) }
    /// kSystemProcess.
    public static var system: ProcessSerialNumber { ProcessSerialNumber(low: 1) }
    /// kCurrentProcess: the process that asks.
    public static var current: ProcessSerialNumber { ProcessSerialNumber(low: 2) }
}

/// What GetProcessInformation says about a process: ProcessInfoRec's fields.
public struct ProcessRecord: Sendable {

    public var name: PascalString
    public var number: ProcessSerialNumber
    /// processType: 'APPL' for an application, 'appe' for a background-only one.
    public var type: FourCharCode
    public var signature: FourCharCode
    /// processMode: the SIZE resource's flags and the process's state.
    public var mode: UInt32
    /// processLocation: where its partition begins.
    public var location: UInt32
    public var size: UInt32
    public var freeMemory: UInt32
    /// processLauncher: the process that opened it; kNoProcess for none.
    public var launcher: ProcessSerialNumber
    /// processLaunchDate: ticks, when it was opened.
    public var launchDate: UInt32
    /// processActiveTime: ticks it has run for; zero before it first yields.
    public var activeTime: UInt32
    /// processAppSpec: the application's FSSpec, in parts.
    public var applicationVolume: Int16
    public var applicationParent: Int32
    public var applicationName: PascalString

    public init(name: PascalString, number: ProcessSerialNumber, type: FourCharCode, signature: FourCharCode,
                mode: UInt32, location: UInt32, size: UInt32, freeMemory: UInt32,
                launcher: ProcessSerialNumber = .none, launchDate: UInt32, activeTime: UInt32 = 0,
                applicationVolume: Int16, applicationParent: Int32, applicationName: PascalString? = nil) {
        self.name = name
        self.number = number
        self.type = type
        self.signature = signature
        self.mode = mode
        self.location = location
        self.size = size
        self.freeMemory = freeMemory
        self.launcher = launcher
        self.launchDate = launchDate
        self.activeTime = activeTime
        self.applicationVolume = applicationVolume
        self.applicationParent = applicationParent
        self.applicationName = applicationName ?? name
    }
}

/// The running processes, in the order GetNextProcess walks them.
public struct ProcessManager: Sendable {

    /// sizeof(ProcessInfoRec): the length GetProcessInformation expects in
    /// processInfoLength. A shorter one was paramErr.
    public static var informationRecordLength: UInt32 { 60 }

    public private(set) var processes: [ProcessRecord]
    /// The process that calls: what kCurrentProcess names.
    public let current: ProcessSerialNumber
    public private(set) var front: ProcessSerialNumber

    /// `processes` in launch order, `current` one of them and `front` the process in front.
    public init(processes: [ProcessRecord], current: ProcessSerialNumber, front: ProcessSerialNumber) {
        self.processes = processes
        self.current = current
        self.front = front
    }

    /// GetCurrentProcess.
    public func currentProcess() -> ProcessSerialNumber { current }

    /// GetFrontProcess.
    public func frontProcess() -> ProcessSerialNumber { front }

    /// What a serial number names: kCurrentProcess is the caller; the other
    /// special numbers and numbers nothing is running under name no process.
    private func resolved(_ psn: ProcessSerialNumber) -> ProcessRecord? {
        let number = psn == .current ? current : psn
        return processes.first { $0.number == number }
    }

    /// GetNextProcess: the process after `psn`, kNoProcess giving the first.
    /// The end of the list, and a number that names no process (kCurrentProcess
    /// too), is procNotFound with kNoProcess left in the serial number.
    public func nextProcess(after psn: ProcessSerialNumber) throws(MacError) -> ProcessSerialNumber {
        if psn == .none { if let first = processes.first { return first.number } else { throw .processNotFound } }
        guard let index = processes.firstIndex(where: { $0.number == psn }), index + 1 < processes.count else {
            throw .processNotFound
        }
        return processes[index + 1].number
    }

    /// GetProcessInformation: procNotFound for kSystemProcess, kNoProcess and
    /// numbers that name no process; paramErr for a record of another length.
    public func information(for psn: ProcessSerialNumber, recordLength: UInt32 = informationRecordLength) throws(MacError) -> ProcessRecord {
        guard recordLength == Self.informationRecordLength else { throw .parameter }
        guard let record = resolved(psn) else { throw .processNotFound }
        return record
    }

    /// SameProcess: whether two serial numbers name one process. It is never
    /// an error, and two numbers that name no process are the same if equal.
    public func same(_ a: ProcessSerialNumber, _ b: ProcessSerialNumber) -> Bool {
        (a == .current ? current : a) == (b == .current ? current : b)
    }

    /// SetFrontProcess: procNotFound for a process that isn't running. A
    /// process asked to come forward doesn't until it next calls the Event
    /// Manager, so the front process was still the Finder just after.
    public mutating func setFrontProcess(_ psn: ProcessSerialNumber) throws(MacError) {
        guard resolved(psn) != nil else { throw .processNotFound }
    }

    /// The process comes to the front, as it does once it has asked and run its event loop.
    public mutating func bringToFront(_ psn: ProcessSerialNumber) throws(MacError) {
        guard let record = resolved(psn) else { throw .processNotFound }
        front = record.number
    }
}
