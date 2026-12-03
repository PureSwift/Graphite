// What CreateObjSpecifier makes (ReferenceTests/Retro68/
// ObjectSpecifier-macos-9.2.2-ppc.txt): a record of the desired class, the
// container, the key form and the key data, in that order, retyped 'obj '.

import GraphiteCore

public extension Descriptor {

    /// An object specifier, with its codes big-endian as Mac OS keeps them.
    static func objectSpecifier(desiredClass: FourCharCode, container: Descriptor,
                                keyForm: FourCharCode, keyData: Descriptor) -> Descriptor {
        func code(_ type: FourCharCode, _ value: FourCharCode) -> Descriptor {
            Descriptor(type: type, bytes: withUnsafeBytes(of: value.rawValue.bigEndian) { Array($0) })
        }
        return Descriptor(type: DescriptorType.objectSpecifier, items: [
            Item(keyword: "want", descriptor: code(DescriptorType.type, desiredClass)),
            Item(keyword: "from", descriptor: container),
            Item(keyword: "form", descriptor: code(DescriptorType.enumerated, keyForm)),
            Item(keyword: "seld", descriptor: keyData),
        ], isKeyed: true)
    }
}
