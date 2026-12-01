// The File Manager's I/O calls on an IOParam, with Graphite deciding every
// result: PBRead, PBSetFPos and PBGetFPos on forks open in a FileSystem.
// The host decodes the guest's parameter block, copies bytes to or from guest
// memory, and writes back the fields `IOParamGuestCodec.results` gives.
//
// A read is a transaction. `read` prepares it without moving the mark; the
// host copies the bytes to ioBuffer, then `commit`s it, which moves the mark
// and gives the result. If the copy faults, the host `abandon`s it and the
// mark stays where it was.
//
// Policies for what Graphite does not support:
// - Asynchronous calls complete at once. The outcome's `completion` is the
//   guest routine the host then calls, if the program gave one.
// - The rdVerify position-mode bit (compare instead of read) fails with
//   paramErr. The cache hint bits (noCache, pleaseCache) are ignored.

import GraphiteCore

public enum FileManagerIO {

    /// ioPosMode bits beyond the positioning mode.
    public enum PositionModeBit {
        /// Stop a read after the byte in ioPosMode's high byte.
        public static let newline: UInt16 = 0x0080
        /// Compare the fork with ioBuffer instead of reading into it.
        public static let readVerify: UInt16 = 0x0040
        public static let noCache: UInt16 = 0x0020
        public static let pleaseCache: UInt16 = 0x0010
    }

    /// A finished call: the parameter block with its results, and the guest
    /// completion routine the host calls for an asynchronous call.
    public struct Outcome: Hashable, Sendable {
        public var param: IOParam
        public var completion: UInt32?

        public var result: MacError { MacError(Int32(param.result)) }
    }

    /// A read whose bytes the host copies to `destination` before committing.
    public struct PendingRead: Sendable {
        public let param: IOParam
        public let asynchronous: Bool
        /// ioBuffer, the guest address the bytes go to.
        public var destination: UInt32 { param.buffer }
        public var bytes: [UInt8] { read.bytes }
        /// Whether the read stopped at the newline character.
        public let stoppedAtNewline: Bool
        let fork: Fork
        let read: Fork.PreparedRead
    }

    public enum ReadStep: Sendable {
        /// Copy the bytes to guest memory, then commit or abandon.
        case copy(PendingRead)
        /// The call failed before any bytes were read.
        case finished(Outcome)
    }

    // MARK: PBRead

    /// PBRead: prepares a read from the fork ioRefNum names, at the position
    /// ioPosMode and ioPosOffset give, of at most ioReqCount bytes.
    public static func read(_ param: IOParam, in files: FileSystem, asynchronous: Bool = false) -> ReadStep {
        func fail(_ error: MacError) -> ReadStep {
            .finished(finish(param, error, actualCount: 0, asynchronous: asynchronous))
        }
        guard let fork = files.fork(param.reference) else { return fail(.referenceNumber) }
        guard param.requestCount >= 0 else { return fail(.parameter) }
        guard param.positionMode & PositionModeBit.readVerify == 0 else { return fail(.parameter) }
        do throws(MacError) {
            let start = try absolutePosition(param, of: fork)
            var read = try fork.prepareRead(count: Int(param.requestCount), from: .start(start))
            var stoppedAtNewline = false
            if param.positionMode & PositionModeBit.newline != 0 {
                let newline = UInt8(truncatingIfNeeded: param.positionMode >> 8)
                if let index = read.bytes.firstIndex(of: newline) {
                    read = try fork.prepareRead(count: index + 1, from: .start(start))
                    stoppedAtNewline = true
                }
            }
            return .copy(PendingRead(param: param, asynchronous: asynchronous,
                                     stoppedAtNewline: stoppedAtNewline, fork: fork, read: read))
        } catch {
            return fail(error)
        }
    }

    /// After the host has copied the bytes: moves the mark past them. The
    /// result is eofErr if the end came before ioReqCount bytes (and no
    /// newline stopped the read), with ioActCount what was read and
    /// ioPosOffset the new mark. If another call moved the mark since the
    /// read was prepared, the read fails and the mark does not move.
    public static func commit(_ pending: PendingRead) -> Outcome {
        do throws(MacError) {
            try pending.fork.commitRead(pending.read)
        } catch {
            return finish(pending.param, error, actualCount: 0, asynchronous: pending.asynchronous)
        }
        let short = pending.bytes.count < Int(pending.param.requestCount) && !pending.stoppedAtNewline
        var param = pending.param
        param.positionOffset = Int32(clamping: pending.fork.position)
        return finish(param, short ? .endOfFile : .success, actualCount: pending.bytes.count,
                      asynchronous: pending.asynchronous)
    }

    /// The host could not copy the bytes (a guest memory fault): the call
    /// fails with the host's error, nothing was read, and the mark stays.
    public static func abandon(_ pending: PendingRead, error: MacError) -> Outcome {
        finish(pending.param, error, actualCount: 0, asynchronous: pending.asynchronous)
    }

    // MARK: PBSetFPos and PBGetFPos

    /// PBSetFPos: moves the mark. Past the logical end of file the mark stops
    /// at the end and the result is eofErr; before the start it is posErr and
    /// the mark does not move. ioPosOffset is the new mark.
    public static func setPosition(_ param: IOParam, in files: FileSystem, asynchronous: Bool = false) -> Outcome {
        guard let fork = files.fork(param.reference) else {
            return finish(param, .referenceNumber, actualCount: nil, asynchronous: asynchronous)
        }
        do throws(MacError) {
            let target = try absolutePosition(param, of: fork)
            let size = fork.size
            try fork.seek(.start(min(target, size)))
            var result = param
            result.positionOffset = Int32(clamping: fork.position)
            return finish(result, target > size ? .endOfFile : .success, actualCount: nil, asynchronous: asynchronous)
        } catch {
            return finish(param, error, actualCount: nil, asynchronous: asynchronous)
        }
    }

    /// PBGetFPos: ioPosOffset is the mark.
    public static func getPosition(_ param: IOParam, in files: FileSystem, asynchronous: Bool = false) -> Outcome {
        guard let fork = files.fork(param.reference) else {
            return finish(param, .referenceNumber, actualCount: nil, asynchronous: asynchronous)
        }
        var result = param
        result.positionOffset = Int32(clamping: fork.position)
        return finish(result, .success, actualCount: nil, asynchronous: asynchronous)
    }

    // MARK: Helpers

    /// The absolute offset ioPosMode and ioPosOffset name: posErr before the
    /// start of the fork.
    static func absolutePosition(_ param: IOParam, of fork: Fork) throws(MacError) -> Int64 {
        let base: Int64
        switch param.positionMode & 3 {
        case 0: return fork.position // fsAtMark: ioPosOffset is not used.
        case 1: base = 0             // fsFromStart
        case 2: base = fork.size     // fsFromLEOF
        default: base = fork.position // fsFromMark
        }
        let (start, overflow) = base.addingReportingOverflow(Int64(param.positionOffset))
        guard !overflow, start >= 0 else { throw .position }
        return start
    }

    static func finish(_ param: IOParam, _ result: MacError, actualCount: Int?, asynchronous: Bool) -> Outcome {
        var param = param
        param.result = Int16(truncatingIfNeeded: result.code)
        if let actualCount { param.actualCount = Int32(clamping: actualCount) }
        let completion = asynchronous && param.completion != 0 ? param.completion : nil
        return Outcome(param: param, completion: completion)
    }
}
