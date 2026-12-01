// The guest's memory, as the host gives it to the Memory Manager: checked
// reads and writes of bytes at guest addresses. A heap zone keeps its
// blocks and master pointers in it, so that the guest's own code can follow
// a handle to its block, and keeps everything else about them itself.

import GraphiteCore

public protocol GuestMemory: AnyObject {

    /// The bytes at an address: a fault for addresses the guest can't use.
    func read(_ address: UInt32, count: Int) throws(MacError) -> [UInt8]

    /// Writes bytes at an address: a fault for addresses the guest can't
    /// use.
    func write(_ bytes: [UInt8], at address: UInt32) throws(MacError)

    /// Copies bytes from one place to another, the two maybe overlapping.
    func move(from source: UInt32, to destination: UInt32, count: Int) throws(MacError)
}

public extension GuestMemory {

    func move(from source: UInt32, to destination: UInt32, count: Int) throws(MacError) {
        guard count > 0, source != destination else { return }
        try write(read(source, count: count), at: destination)
    }

    /// Writes zeros.
    func zero(_ address: UInt32, count: Int) throws(MacError) {
        guard count > 0 else { return }
        try write([UInt8](repeating: 0, count: count), at: address)
    }

    /// A big-endian 32-bit value, as a master pointer is.
    func load32(_ address: UInt32) throws(MacError) -> UInt32 {
        try read(address, count: 4).reduce(0) { $0 << 8 | UInt32($1) }
    }

    /// Stores a big-endian 32-bit value.
    func store32(_ value: UInt32, at address: UInt32) throws(MacError) {
        try write([UInt8(value >> 24), UInt8(truncatingIfNeeded: value >> 16),
                   UInt8(truncatingIfNeeded: value >> 8), UInt8(truncatingIfNeeded: value)], at: address)
    }
}

/// Guest memory in a byte array, from a base address: for tests, and hosts
/// that keep the guest's memory so. Addresses outside it are memAdrErr.
public final class ByteGuestMemory: GuestMemory {

    public let base: UInt32

    public private(set) var bytes: [UInt8]

    public init(base: UInt32, count: Int) {
        self.base = base
        self.bytes = [UInt8](repeating: 0, count: count)
    }

    private func offset(_ address: UInt32, _ count: Int) throws(MacError) -> Int {
        guard address >= base, count >= 0 else { throw .memoryAddress }
        let offset = Int(address - base)
        guard offset + count <= bytes.count else { throw .memoryAddress }
        return offset
    }

    public func read(_ address: UInt32, count: Int) throws(MacError) -> [UInt8] {
        let start = try offset(address, count)
        return Array(bytes[start ..< start + count])
    }

    public func write(_ bytes: [UInt8], at address: UInt32) throws(MacError) {
        let start = try offset(address, bytes.count)
        self.bytes.replaceSubrange(start ..< start + bytes.count, with: bytes)
    }
}
