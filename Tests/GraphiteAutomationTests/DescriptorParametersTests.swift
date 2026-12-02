import Testing
import Foundation
import GraphiteCore
import GraphiteAutomation

/// AEPutParamPtr, AESizeOfParam and AEDeleteParam, replayed against what Mac
/// OS 9.2.2 answered (ReferenceTests/Retro68, AppleEventParamsCapture.c).
@Suite struct DescriptorParametersTests {

    private static let capture: [String] = {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let data = try! Data(contentsOf: root.appendingPathComponent("ReferenceTests/Retro68/AppleEventParams-macos-9.2.2-ppc.txt"))
        return String(decoding: data, as: UTF8.self).split(separator: "\r").map(String.init)
    }()

    /// The result the capture has for a label.
    private func captured(_ label: String) -> Int32? {
        for line in Self.capture where line.hasPrefix(label + " -> ") {
            return Int32(line.dropFirst(label.count + 4).prefix { $0 != " " })
        }
        return nil
    }

    private func check(_ label: String, sourceLocation: SourceLocation = #_sourceLocation,
                       _ call: () throws -> Void) {
        let expected = captured(label)
        #expect(expected != nil, "no capture line for \(label)", sourceLocation: sourceLocation)
        var code: Int32 = 0
        do { try call() } catch { code = (error as? MacError)?.code ?? -1 }
        #expect(code == expected, "\(label)", sourceLocation: sourceLocation)
    }

    @Test func eventParametersAsMacOSDoes() throws {
        var event = try AppleEvent(eventClass: "test", eventID: "evnt").descriptor
        let four = Descriptor(type: "long", integer: Int32(11))
        let five = Descriptor(type: "TEXT", bytes: Array("hello".utf8))
        check("PutParamPtr key1") { try event.putParameter("key1", four) }
        check("PutParamPtr key2") { try event.putParameter("key2", five) }
        #expect(event.items.count == 2)
        check("PutParamPtr key1 again") { try event.putParameter("key1", Descriptor(type: "long", integer: Int32(22))) }
        #expect(event.items.count == 2)
        #expect(event["key1"]?.load(as: Int32.self) == 22)
        check("SizeOfParam key1") { let size = try event.sizeOfParameter("key1"); #expect(size == 4) }
        check("SizeOfParam key2") { let size = try event.sizeOfParameter("key2"); #expect(size == 5) }
        check("SizeOfParam missing") { _ = try event.sizeOfParameter("nope") }

        check("DeleteParam key1") { try event.deleteParameter("key1") }
        check("DeleteParam key1 again") { try event.deleteParameter("key1") }
        check("DeleteParam missing") { try event.deleteParameter("nope") }
        #expect(try event.sizeOfParameter("key2") == 5)

        // An attribute is not a parameter.
        check("DeleteParam evcl (an attribute)") { try event.deleteParameter("evcl") }
        check("DeleteParam addr (an attribute)") { try event.deleteParameter("addr") }
        #expect(event.attribute("evcl") != nil)
        check("PutParamPtr evcl (a parameter of that name)") { try event.putParameter("evcl", four) }
        check("DeleteParam evcl (now a parameter too)") { try event.deleteParameter("evcl") }
        #expect(event.attribute("evcl") != nil)
    }

    @Test func recordsListsAndOthers() throws {
        var record = Descriptor.record()
        let value = Descriptor(type: "long", integer: Int32(1))
        check("PutParamPtr rec k001") { try record.putParameter("k001", value) }
        check("DeleteParam rec k001") { try record.deleteParameter("k001") }
        check("DeleteParam rec k001 again") { try record.deleteParameter("k001") }
        #expect(record.count == 0)

        var list = Descriptor.list()
        check("PutParamPtr list k001") { try list.putParameter("k001", value) }
        check("DeleteParam list k001") { try list.deleteParameter("k001") }
        check("SizeOfParam list k001") { _ = try list.sizeOfParameter("k001") }

        var long = value
        check("PutParamPtr on a long") { try long.putParameter("k001", value) }
        check("DeleteParam on a long") { try long.deleteParameter("k001") }
        var null = Descriptor.null
        check("PutParamPtr on a null descriptor") { try null.putParameter("k001", value) }
        check("DeleteParam on a null descriptor") { try null.deleteParameter("k001") }
    }
}
