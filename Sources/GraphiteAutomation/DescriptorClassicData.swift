// What Mac OS 9.2.2 keeps in the data handle of a list, a record or an Apple
// event (ReferenceTests/Retro68/AEDescLayout-macos-9.2.2-ppc.txt). Programs
// that write that data themselves depend on it. The layout's own numbers are
// big-endian, and a descriptor's bytes are copied as they are, so one made
// with host numbers goes through toBigEndian() first. An object specifier's
// handle is a record's without the header: its count, a zero and its items
// (ObjectSpecifier-macos-9.2.2-ppc.txt).

import GraphiteCore

public extension Descriptor {

    /// The data handle's bytes for a list, record, object specifier or Apple event;
    /// errAENotAEDesc for another descriptor, and errAEWrongDataType for an
    /// event inside one, whose layout isn't known.
    func classicData() throws(MacError) -> [UInt8] {
        if isAppleEvent { return try classicEventData() }
        guard isList || isKeyed else { throw .notDescriptor }
        var data = ClassicData()
        if type == DescriptorType.objectSpecifier {
            data.long(UInt32(items.count))
            data.long(0)
            try data.append(items, keyed: true, depth: 0)
            return data.bytes
        }
        data.long(0)
        data.long(0)                    // Left over from earlier use on Mac OS.
        data.long(UInt32(ClassicData.listHeader))
        data.long(type.rawValue)
        data.long(UInt32(items.count))
        data.long(0)
        try data.append(items, keyed: !isList, depth: 0)
        return data.bytes
    }

    /// A list, record, object specifier or Apple event from its data handle's bytes;
    /// errAECorruptData for bytes that don't hold what they say they do.
    init(type: FourCharCode, classicData bytes: [UInt8]) throws(MacError) {
        var data = ClassicData(bytes: bytes)
        if type == DescriptorType.appleEvent {
            self = try data.event()
            return
        }
        if type == DescriptorType.objectSpecifier {
            let count = try data.long()
            _ = try data.long()
            self.init(type: type, items: try data.items(count, keyed: true, depth: 0), isKeyed: true)
            return
        }
        let isList = type == DescriptorType.list
        data.position = 8
        let start = try data.long()
        data.position = 16
        let count = try data.long()
        data.position = Int(clamping: start)
        self.init(type: type, items: try data.items(count, keyed: !isList, depth: 0), isKeyed: !isList)
    }

    private func classicEventData() throws(MacError) -> [UInt8] {
        // The class, ID, return ID and target have places of their own.
        let fields = [AppleEvent.Attribute.eventClass, AppleEvent.Attribute.eventID,
                      AppleEvent.Attribute.returnID, AppleEvent.Attribute.address]
        // A transaction ID of kAnyTransactionID is not listed.
        let listed = attributes.filter { item in
            !fields.contains(item.keyword)
                && !(item.keyword == AppleEvent.Attribute.transactionID && item.descriptor.bytes.allSatisfy { $0 == 0 })
        }
        var data = ClassicData()
        data.long(0)
        data.long(0)
        data.long(0)                    // Where the parameters start, once known.
        data.long(UInt32(listed.count))
        data.long(UInt32(items.count))
        data.bytes += [UInt8](repeating: 0, count: ClassicData.eventClassOffset - data.bytes.count)
        for keyword in [AppleEvent.Attribute.eventClass, AppleEvent.Attribute.eventID] {
            let code = attribute(keyword)?.bytes ?? []
            data.bytes += code.count == 4 ? code : [0, 0, 0, 0]
        }
        // An AEReturnID is a short, kept here as a long.
        let returnID = attribute(AppleEvent.Attribute.returnID)?.bytes ?? []
        data.long(returnID.count == 2 ? UInt32(bitPattern: Int32(Int16(bitPattern: UInt16(returnID[0]) << 8 | UInt16(returnID[1])))) : 0)
        let address = attribute(AppleEvent.Attribute.address)
        data.long((address?.type ?? DescriptorType.null).rawValue)
        data.value(address?.bytes ?? [])
        data.long(DescriptorType.appleEvent.rawValue)
        data.long(0x0001_0001)
        for item in listed {
            data.long(item.keyword.rawValue)
            try data.append(item.descriptor, depth: 0)
        }
        data.long(ClassicData.endOfAttributes)
        data.replaceLong(UInt32(data.bytes.count), at: 8)
        try data.append(items, keyed: true, depth: 0)
        return data.bytes
    }
}

/// A data handle's bytes, written or read in order.
private struct ClassicData {

    static let listHeader = 24
    static let eventClassOffset = 50
    /// ';;;;'
    static let endOfAttributes: UInt32 = 0x3B3B_3B3B
    private static let maximumDepth = 32

    var bytes: [UInt8] = []
    var position = 0

    // MARK: Writing

    mutating func long(_ value: UInt32) {
        withUnsafeBytes(of: value.bigEndian) { bytes += $0 }
    }

    mutating func replaceLong(_ value: UInt32, at offset: Int) {
        withUnsafeBytes(of: value.bigEndian) { bytes.replaceSubrange(offset ..< offset + 4, with: $0) }
    }

    /// A size and that much data, padded to an even length.
    mutating func value(_ data: [UInt8]) {
        long(UInt32(data.count))
        bytes += data
        if data.count & 1 != 0 { bytes.append(0) }
    }

    /// A descriptor's type, size and data. A list or record inside another is
    /// its count, a zero and its items.
    mutating func append(_ descriptor: Descriptor, depth: Int) throws(MacError) {
        if descriptor.isAppleEvent { throw .wrongDataType }
        long(descriptor.type.rawValue)
        guard descriptor.isList || descriptor.isKeyed else {
            value(descriptor.bytes)
            return
        }
        guard depth < Self.maximumDepth else { throw MacError(-108) }
        var inner = ClassicData()
        inner.long(UInt32(descriptor.items.count))
        inner.long(0)
        try inner.append(descriptor.items, keyed: !descriptor.isList, depth: depth + 1)
        value(inner.bytes)
    }

    mutating func append(_ items: [Descriptor.Item], keyed: Bool, depth: Int) throws(MacError) {
        for item in items {
            if keyed { long(item.keyword.rawValue) }
            try append(item.descriptor, depth: depth)
        }
    }

    // MARK: Reading

    mutating func long() throws(MacError) -> UInt32 {
        guard position >= 0, position <= bytes.count - 4 else { throw .corruptData }
        defer { position += 4 }
        return bytes[position ..< position + 4].reduce(0) { $0 << 8 | UInt32($1) }
    }

    mutating func code() throws(MacError) -> FourCharCode { FourCharCode(rawValue: try long()) }

    mutating func value() throws(MacError) -> [UInt8] {
        let size = Int(clamping: try long())
        guard size <= bytes.count - position else { throw .corruptData }
        defer { position += size + (size & 1) }
        return Array(bytes[position ..< position + size])
    }

    mutating func descriptor(depth: Int) throws(MacError) -> Descriptor {
        let type = try code()
        let data = try value()
        guard type == DescriptorType.list || type == DescriptorType.record
                || type == DescriptorType.objectSpecifier else {
            return Descriptor(type: type, bytes: data)
        }
        guard depth < Self.maximumDepth else { throw MacError(-108) }
        var inner = ClassicData(bytes: data)
        let count = try inner.long()
        _ = try inner.long()
        let keyed = type != DescriptorType.list
        return Descriptor(type: type, items: try inner.items(count, keyed: keyed, depth: depth + 1), isKeyed: keyed)
    }

    mutating func items(_ count: UInt32, keyed: Bool, depth: Int) throws(MacError) -> [Descriptor.Item] {
        // Each item takes at least its type and size.
        guard count <= bytes.count / 8 else { throw .corruptData }
        var items: [Descriptor.Item] = []
        for _ in 0 ..< count {
            let keyword = keyed ? try code() : FourCharCode(0)
            items.append(Descriptor.Item(keyword: keyword, descriptor: try descriptor(depth: depth)))
        }
        return items
    }

    /// An event, its numbers big-endian.
    mutating func event() throws(MacError) -> Descriptor {
        position = 8
        let parameters = try long()
        let attributeCount = try long()
        let parameterCount = try long()
        position = Self.eventClassOffset
        func big(_ value: UInt32) -> [UInt8] { withUnsafeBytes(of: value.bigEndian) { Array($0) } }
        var attributes = [
            Descriptor.Item(keyword: AppleEvent.Attribute.eventClass,
                            descriptor: Descriptor(type: DescriptorType.type, bytes: big(try long()))),
            Descriptor.Item(keyword: AppleEvent.Attribute.eventID,
                            descriptor: Descriptor(type: DescriptorType.type, bytes: big(try long()))),
        ]
        let returnID = try long()
        let target = try code()
        let address = try value()
        if !address.isEmpty {
            attributes.append(Descriptor.Item(keyword: AppleEvent.Attribute.address,
                                              descriptor: Descriptor(type: target, bytes: address)))
        }
        attributes.append(Descriptor.Item(keyword: AppleEvent.Attribute.returnID,
                                          descriptor: Descriptor(type: DescriptorType.sInt16,
                                                                 bytes: Array(big(returnID).suffix(2)))))
        guard try code() == DescriptorType.appleEvent else { throw .corruptData }
        _ = try long()
        let listed = try items(attributeCount, keyed: true, depth: 0)
        guard try long() == Self.endOfAttributes else { throw .corruptData }
        if !listed.contains(where: { $0.keyword == AppleEvent.Attribute.transactionID }) {
            attributes.append(Descriptor.Item(keyword: AppleEvent.Attribute.transactionID,
                                              descriptor: Descriptor(type: DescriptorType.sInt32, bytes: big(0))))
        }
        attributes += listed
        position = Int(clamping: parameters)
        return Descriptor(type: DescriptorType.appleEvent, items: try items(parameterCount, keyed: true, depth: 0),
                          attributes: attributes, isKeyed: true)
    }
}
