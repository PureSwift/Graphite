// The File Manager's I/O calls on an IOParam, with Graphite deciding every
// result: PBRead, PBWrite, PBSetFPos, PBGetFPos, PBGetEOF and PBSetEOF on
// forks open in a FileSystem. The host decodes the guest's parameter block,
// copies bytes to or from guest memory, and writes back the fields an
// outcome's `resultFields` gives.
//
// A read is a transaction. `read` prepares it without moving the mark; the
// host copies the bytes to ioBuffer, then `commit`s it, which moves the mark
// and gives the result. If the copy faults, the host `abandon`s it and the
// mark stays where it was. For a write the host reads ioReqCount bytes from
// ioBuffer first; if that faults, it does not call `write` at all.
//
// As on the Mac, the mark never passes the logical end of file: PBSetFPos
// stops there with eofErr, a read or write positioned past it fails with
// eofErr, and PBSetEOF moves a mark past the new end back to it.
//
// Policies for what Graphite does not support:
// - Asynchronous calls complete at once. The outcome's `completion` is the
//   guest routine the host then calls, if the program gave one.
// - The rdVerify position-mode bit (compare instead of read) fails with
//   paramErr. The cache hint bits (noCache, pleaseCache) are ignored, and so
//   is newline mode on a write.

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
        /// Whether the call returns a value in ioMisc (PBGetEOF).
        public var writesMiscellaneous = false

        public var result: MacError { MacError(Int32(param.result)) }

        /// The fields the host writes back to the guest's parameter block.
        public var resultFields: [(offset: Int, bytes: [UInt8])] {
            IOParamGuestCodec.results(param, includingMiscellaneous: writesMiscellaneous)
        }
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
            guard start <= fork.size else { throw .endOfFile }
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

    // MARK: PBWrite

    /// PBWrite: writes `bytes`, the ioReqCount bytes the host read from
    /// ioBuffer, at the position ioPosMode and ioPosOffset give, extending
    /// the fork as needed. ioActCount is what was written and ioPosOffset the
    /// new mark. wrPermErr if the fork is not open for writing.
    public static func write(_ param: IOParam, bytes: [UInt8], in files: FileSystem,
                             asynchronous: Bool = false) -> Outcome {
        func fail(_ error: MacError) -> Outcome {
            finish(param, error, actualCount: 0, asynchronous: asynchronous)
        }
        guard let fork = files.fork(param.reference) else { return fail(.referenceNumber) }
        guard param.requestCount >= 0, bytes.count == Int(param.requestCount) else { return fail(.parameter) }
        guard fork.canWrite else { return fail(.writePermission) }
        let start: Int64
        do throws(MacError) {
            start = try absolutePosition(param, of: fork)
            guard start <= fork.size else { throw .endOfFile }
        } catch {
            return fail(error)
        }
        var result = param
        let written: Result<Int, MacError> = bytes.withUnsafeBytes { buffer in
            Result { () throws(MacError) in try fork.write(buffer, at: .start(start)) }
        }
        if case .failure(let error) = written {
            // A failed write may have written part of the bytes; the mark is
            // past what was.
            result.positionOffset = Int32(clamping: fork.position)
            return finish(result, error, actualCount: Int(max(0, fork.position - start)), asynchronous: asynchronous)
        }
        result.positionOffset = Int32(clamping: fork.position)
        return finish(result, .success, actualCount: bytes.count, asynchronous: asynchronous)
    }

    // MARK: PBGetEOF and PBSetEOF

    /// PBGetEOF: ioMisc is the fork's logical end of file.
    public static func getEndOfFile(_ param: IOParam, in files: FileSystem, asynchronous: Bool = false) -> Outcome {
        guard let fork = files.fork(param.reference) else {
            return finish(param, .referenceNumber, actualCount: nil, asynchronous: asynchronous)
        }
        var result = param
        result.miscellaneous = UInt32(clamping: fork.size)
        var outcome = finish(result, .success, actualCount: nil, asynchronous: asynchronous)
        outcome.writesMiscellaneous = true
        return outcome
    }

    /// PBSetEOF: sets the fork's logical end of file to ioMisc, extending it
    /// with zeros or cutting it short. A mark past the new end moves to it.
    /// wrPermErr if the fork is not open for writing.
    public static func setEndOfFile(_ param: IOParam, in files: FileSystem, asynchronous: Bool = false) -> Outcome {
        guard let fork = files.fork(param.reference) else {
            return finish(param, .referenceNumber, actualCount: nil, asynchronous: asynchronous)
        }
        let size = Int64(Int32(bitPattern: param.miscellaneous))
        do throws(MacError) {
            guard fork.canWrite else { throw .writePermission }
            try fork.setSize(size)
            if fork.position > size { try fork.seek(.start(size)) }
        } catch {
            return finish(param, error, actualCount: nil, asynchronous: asynchronous)
        }
        return finish(param, .success, actualCount: nil, asynchronous: asynchronous)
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
