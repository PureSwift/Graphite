// A user pane's initial value supplies its feature mask. Its callbacks
// remain installed independently of the changing value and reference.
public struct UserPane: Sendable {
    public let features: UInt32
    private var callbacks: [UInt32: UInt] = [:]

    public init(features: UInt32) {
        self.features = features
    }

    public init(initialValue: Int16) {
        self.init(features: UInt32(UInt16(bitPattern: initialValue)))
    }

    public static func supports(_ tag: UInt32) -> Bool {
        switch tag {
        case 0x6472_6177, 0x6869_7474, 0x7472_616B, 0x6964_6C65, // draw, hitt, trak, idle
             0x6B65_7964, 0x6163_7469, 0x666F_6369, 0x6261_636B: // keyd, acti, foci, back
            return true
        default: return false
        }
    }

    public func callback(for tag: UInt32) -> UInt? {
        Self.supports(tag) ? callbacks[tag, default: 0] : nil
    }

    @discardableResult
    public mutating func setCallback(_ address: UInt, for tag: UInt32) -> Bool {
        guard Self.supports(tag) else { return false }
        callbacks[tag] = address == 0 ? nil : address
        return true
    }
}
