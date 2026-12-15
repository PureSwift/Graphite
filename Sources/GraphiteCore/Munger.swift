/// Toolbox Utilities' Munger. A nil target identifies the bytes at the
/// offset directly. A nil replacement searches without changing the bytes.
public func munger(_ bytes: inout [UInt8], offset: Int, target: [UInt8]?, length: Int, replacement: [UInt8]?) -> Int? {
    guard offset >= 0, offset <= bytes.count else { return nil }
    var position = offset
    let count = target?.count ?? length
    guard count >= 0, count <= bytes.count - position else { return nil }
    if let target {
        while !bytes[position..<(position + count)].elementsEqual(target) {
            guard position < bytes.count - count else { return nil }
            position += 1
        }
    }
    guard let replacement else { return position }
    bytes.replaceSubrange(position..<(position + count), with: replacement)
    return position + replacement.count
}
