import Testing
import GraphiteCore
import GraphiteFiles

@Suite struct IOParamGuestCodecTests {

    private let sample = IOParam(
        queueLink: 0x0102_0304, queueType: -2, trap: 0xA402, commandAddress: 0x0506_0708,
        completion: 0x090A_0B0C, result: -39, namePointer: 0x0D0E_0F10, volume: -100, reference: 0x1234,
        version: -1, permission: 3, miscellaneous: 0x1112_1314, buffer: 0x1516_1718,
        requestCount: 0x1A1B_1C1D, actualCount: -2, positionMode: 0x0D81, positionOffset: 0x2122_2324
    )

    @Test func encodesClassicLayout() throws {
        let bytes = IOParamGuestCodec.encode(sample)
        #expect(bytes.count == 50)
        #expect(bytes == [
            0x01, 0x02, 0x03, 0x04, 0xFF, 0xFE, 0xA4, 0x02,  // qLink, qType, ioTrap
            0x05, 0x06, 0x07, 0x08, 0x09, 0x0A, 0x0B, 0x0C,  // ioCmdAddr, ioCompletion
            0xFF, 0xD9, 0x0D, 0x0E, 0x0F, 0x10,              // ioResult, ioNamePtr
            0xFF, 0x9C, 0x12, 0x34, 0xFF, 0x03,              // ioVRefNum, ioRefNum, ioVersNum, ioPermssn
            0x11, 0x12, 0x13, 0x14, 0x15, 0x16, 0x17, 0x18,  // ioMisc, ioBuffer
            0x1A, 0x1B, 0x1C, 0x1D, 0xFF, 0xFF, 0xFF, 0xFE,  // ioReqCount, ioActCount
            0x0D, 0x81, 0x21, 0x22, 0x23, 0x24,              // ioPosMode, ioPosOffset at byte 46
        ])
        #expect(try IOParamGuestCodec.decode(bytes) == sample)
    }

    @Test func decodesFromAnyOffsetOfALargerBuffer() throws {
        let bytes = IOParamGuestCodec.encode(sample)
        // An odd offset: nothing in the record may need an aligned load.
        #expect(try IOParamGuestCodec.decode(([0xEE] + bytes + [0xEE]).dropFirst()) == sample)
        #expect(throws: MacError.parameter) { try IOParamGuestCodec.decode(bytes.prefix(49)) }
    }

    @Test func resultsAreOnlyTheOutputFields() {
        let results = IOParamGuestCodec.results(sample)
        #expect(results.map(\.offset) == [16, 40, 46])
        #expect(results.map(\.bytes) == [[0xFF, 0xD9], [0xFF, 0xFF, 0xFF, 0xFE], [0x21, 0x22, 0x23, 0x24]])
    }
}
