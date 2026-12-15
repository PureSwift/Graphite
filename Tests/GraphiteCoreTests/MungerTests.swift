import GraphiteCore
import Testing

@Test func mungerSearchAndReplace() {
    var bytes: [UInt8] = [0, 1, 2, 1, 2]
    let found = munger(&bytes, offset: 2, target: [1, 2], length: 2, replacement: nil)
    #expect(found == 3)
    let next = munger(&bytes, offset: 0, target: [1, 2], length: 2, replacement: [8])
    #expect(next == 2)
    #expect(bytes == [0, 8, 1, 2])
    let removed = munger(&bytes, offset: 2, target: nil, length: 2, replacement: [])
    #expect(removed == 2)
    let missing = munger(&bytes, offset: 0, target: [3], length: 1, replacement: [4])
    #expect(missing == nil)
    #expect(bytes == [0, 8])
}
