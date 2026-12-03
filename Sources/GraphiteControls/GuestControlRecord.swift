// A control's record as the guest sees it: 40 bytes of fields and the title as
// a Pascal string, laid out as Mac OS 9.2.2 gave them (ReferenceTests/Retro68/
// ControlRecord-macos-9.2.2-ppc.txt). The next control, the owning window and
// the definition and data handles are addresses in guest memory.

import GraphiteCore

public struct GuestControlRecord: Hashable, Sendable {

    /// The bytes before the title.
    public static let fixedByteCount = 40

    public var nextControl: UInt32 = 0
    public var owner: UInt32 = 0
    public var bounds: Rect = .zero
    public var isVisible = false
    /// contrlHilite: 0, a part code, 254 disabled or 255 inactive.
    public var hilite: UInt8 = 0
    public var value: Int16 = 0
    public var minimum: Int16 = 0
    public var maximum: Int16 = 0
    public var definitionProc: UInt32 = 0
    public var dataHandle: UInt32 = 0
    public var actionProc: UInt32 = 0
    public var referenceConstant: UInt32 = 0
    public var title = PascalString()

    public init() {}

    /// The record's bytes, as many as its handle held: 40 and the title with
    /// its length. A visible control's Boolean is 0xFF.
    public var bytes: [UInt8] {
        var writer = BigEndianWriter(capacity: Self.fixedByteCount + 1 + title.bytes.count)
        writer.write(nextControl)
        writer.write(owner)
        writer.write(bounds)
        writer.write(UInt8(isVisible ? 0xFF : 0))
        writer.write(hilite)
        for word in [value, minimum, maximum] { writer.write(word) }
        for long in [definitionProc, dataHandle, actionProc, referenceConstant] { writer.write(long) }
        writer.write(UInt8(title.bytes.count))
        writer.write(bytes: title.bytes)
        return writer.bytes
    }

    /// A record read from bytes: paramErr where they end before the title does.
    public init(bytes: [UInt8]) throws(MacError) {
        let fixed = Self.fixedByteCount
        guard bytes.count > fixed, bytes.count > fixed + Int(bytes[fixed]) else { throw .parameter }
        self.init()
        func word(_ offset: Int) -> UInt16 { UInt16(bytes[offset]) << 8 | UInt16(bytes[offset + 1]) }
        func long(_ offset: Int) -> UInt32 { UInt32(word(offset)) << 16 | UInt32(word(offset + 2)) }
        func short(_ offset: Int) -> Int16 { Int16(bitPattern: word(offset)) }
        nextControl = long(0)
        owner = long(4)
        bounds = Rect(top: short(8), left: short(10), bottom: short(12), right: short(14))
        isVisible = bytes[16] != 0
        hilite = bytes[17]
        value = short(18)
        minimum = short(20)
        maximum = short(22)
        definitionProc = long(24)
        dataHandle = long(28)
        actionProc = long(32)
        referenceConstant = long(36)
        title = PascalString(bytes: Array(bytes[fixed + 1 ..< fixed + 1 + Int(bytes[fixed])]))
    }
}
