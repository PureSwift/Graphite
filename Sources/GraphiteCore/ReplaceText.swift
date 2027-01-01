/// Text Utilities' ReplaceText: every place a key is found in a text gets a
/// substitute, looking a character at a time. `startsPair` says which bytes
/// begin a two-byte character in the text's script; the byte after one is
/// never taken for the start of the key. The search goes on after each
/// substitute, so a key inside one isn't found. An empty key is found nowhere.
/// Gives how many places changed.
@discardableResult
public func replaceText(_ bytes: inout [UInt8], key: [UInt8], with substitute: [UInt8],
                        startsPair: (UInt8) -> Bool = { _ in false }) -> Int {
    guard !key.isEmpty, bytes.count >= key.count else { return 0 }
    var result: [UInt8] = []
    result.reserveCapacity(bytes.count)
    var position = 0, changes = 0
    while position < bytes.count {
        if bytes.count - position >= key.count, bytes[position ..< position + key.count].elementsEqual(key) {
            result += substitute
            position += key.count
            changes += 1
            continue
        }
        let width = startsPair(bytes[position]) && position + 1 < bytes.count ? 2 : 1
        result += bytes[position ..< position + width]
        position += width
    }
    if changes > 0 { bytes = result }
    return changes
}
