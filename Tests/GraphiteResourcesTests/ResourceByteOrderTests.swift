import GraphiteResources
import Testing

@Test func menuBarHandleOrder() {
    let stored: [UInt8] = [0, 2, 0, 129, 255, 254, 7, 8]
    let loaded = ResourceByteOrder.loaded(stored, type: "MBAR")
    #if _endian(little)
    #expect(loaded == [2, 0, 129, 0, 254, 255, 7, 8])
    #else
    #expect(loaded == stored)
    #endif
    #expect(ResourceByteOrder.stored(loaded, type: "MBAR") == stored)
    #expect(ResourceByteOrder.loaded(stored, type: "DATA") == stored)
    #expect(ResourceByteOrder.loaded([0, 2, 0], type: "MBAR") == [0, 2, 0])
}

@Test func registeredResourceConverter() {
    let original: [UInt8] = [0, 1, 0, 3]
    let converter: ResourceByteOrder.Flipper = { bytes, reading in
        bytes[0] = reading ? 7 : 0
        return true
    }
    let loaded = ResourceByteOrder.loaded(original, type: "MBAR", flipper: converter)
    #if _endian(little)
    #expect(loaded == [7, 1, 0, 3])
    #else
    #expect(loaded == original)
    #endif
    #expect(ResourceByteOrder.stored(loaded, type: "MBAR", flipper: converter) == original)
}

@Test func appleEventDispatchTableOrder() {
    let stored = Array("aevtodoc".utf8) + [0, 0, 3, 234]
    let loaded = ResourceByteOrder.loaded(stored, type: "aedt")
    #if _endian(little)
    #expect(loaded == Array("tveacodo".utf8) + [234, 3, 0, 0])
    #else
    #expect(loaded == stored)
    #endif
    #expect(ResourceByteOrder.stored(loaded, type: "aedt") == stored)
    #expect(ResourceByteOrder.loaded([1, 2, 3, 4], type: "aedt") == [1, 2, 3, 4])
}
