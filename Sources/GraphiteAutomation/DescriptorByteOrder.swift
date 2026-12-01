// A descriptor's numbers are in the byte order of the program that made
// it: this machine's for a native program, big-endian for a Classic one.
// Converting between the two reverses each scalar field of the types whose
// layout is known, through lists, records, parameters and attributes, so a
// host passing a guest's descriptor in or out needs no rule of its own for
// any one event, attribute or parameter. Text, file URLs, bundle IDs and
// types without a layout here are bytes, kept as they are.

import GraphiteCore

/// The order of a value's bytes.
public enum ByteOrder: Hashable, Sendable {

    case bigEndian

    case littleEndian

    /// This machine's.
    public static var host: ByteOrder {
        UInt16(1).bigEndian == 1 ? .bigEndian : .littleEndian
    }
}

/// Where the scalar fields of a descriptor type's data are.
public struct ScalarLayout: Hashable, Sendable {

    /// The fields' widths in bytes, from the start of the data. Bytes past
    /// them are kept as they are.
    public var fields: [Int]

    /// The fields repeat to the end of the data, as UTF-16 text's code
    /// units do. A trailing part of a field is kept as it is.
    public var repeats: Bool

    /// The data has exactly the fields' bytes, as a number does; data of
    /// another length is left as it is. Otherwise, the data has at least
    /// those bytes, followed by others, as an FSSpec's name follows its
    /// volume and folder; shorter data is left as it is.
    public var isExact: Bool

    public init(fields: [Int], repeats: Bool = false, isExact: Bool = true) {
        self.fields = fields
        self.repeats = repeats
        self.isExact = isExact
    }

    /// One field of a width, as a number is.
    public static func scalar(_ width: Int) -> ScalarLayout { ScalarLayout(fields: [width]) }

    /// The standard types' layouts.
    public static let standard: [FourCharCode: ScalarLayout] = [
        DescriptorType.sInt16: .scalar(2),
        DescriptorType.sInt32: .scalar(4),
        DescriptorType.sInt64: .scalar(8),
        DescriptorType.uInt32: .scalar(4),
        DescriptorType.float: .scalar(4),
        DescriptorType.double: .scalar(8),
        DescriptorType.type: .scalar(4),
        DescriptorType.enumerated: .scalar(4),
        DescriptorType.keyword: .scalar(4),
        DescriptorType.property: .scalar(4),
        DescriptorType.kernelProcessID: .scalar(4),
        // typeFixed, typeLongDateTime.
        "fixd": .scalar(4),
        "ldt ": .scalar(8),
        // A ProcessSerialNumber's two halves.
        DescriptorType.processSerialNumber: ScalarLayout(fields: [4, 4]),
        // typeQDPoint, typeQDRectangle, typeRGBColor.
        "QDpt": ScalarLayout(fields: [2, 2]),
        "qdrt": ScalarLayout(fields: [2, 2, 2, 2]),
        "cRGB": ScalarLayout(fields: [2, 2, 2]),
        // UTF-16 code units.
        DescriptorType.unicodeText: ScalarLayout(fields: [2], repeats: true, isExact: false),
        // An FSSpec's volume and folder ID; its Str63 name is bytes.
        DescriptorType.fsSpec: ScalarLayout(fields: [2, 4], isExact: false),
        // An alias handle's user type and size; the record after them is
        // big-endian on every machine.
        DescriptorType.alias: ScalarLayout(fields: [4, 2], isExact: false),
    ]

    /// The data with each field's bytes reversed.
    func swapped(_ bytes: [UInt8]) -> [UInt8] {
        let width = fields.reduce(0, +)
        guard width > 0 else { return bytes }
        if isExact && !repeats {
            guard bytes.count == width else { return bytes }
        } else if bytes.count < width {
            return bytes
        }
        var result = bytes
        var start = 0
        repeat {
            for field in fields {
                guard start + field <= result.count else { return result }
                result[start ..< start + field].reverse()
                start += field
            }
        } while repeats && start < result.count
        return result
    }
}

public extension Descriptor {

    /// The descriptor with its numbers changed from one byte order to
    /// another: those of its own type's layout, and those of every item and
    /// attribute in it.
    func converted(from source: ByteOrder, to destination: ByteOrder,
                   layouts: [FourCharCode: ScalarLayout] = ScalarLayout.standard) -> Descriptor {
        guard source != destination else { return self }
        return swappingScalars(layouts)
    }

    /// A guest's descriptor, numbers big-endian, in this machine's order.
    func fromBigEndian(layouts: [FourCharCode: ScalarLayout] = ScalarLayout.standard) -> Descriptor {
        converted(from: .bigEndian, to: .host, layouts: layouts)
    }

    /// The descriptor in a guest's big-endian order.
    func toBigEndian(layouts: [FourCharCode: ScalarLayout] = ScalarLayout.standard) -> Descriptor {
        converted(from: .host, to: .bigEndian, layouts: layouts)
    }

    private func swappingScalars(_ layouts: [FourCharCode: ScalarLayout]) -> Descriptor {
        var result = self
        if let layout = layouts[type] { result.bytes = layout.swapped(bytes) }
        for index in result.items.indices {
            result.items[index].descriptor = result.items[index].descriptor.swappingScalars(layouts)
        }
        for index in result.attributes.indices {
            result.attributes[index].descriptor = result.attributes[index].descriptor.swappingScalars(layouts)
        }
        return result
    }
}
