// A record's and an Apple Event's parameters by keyword: AEPutParamPtr,
// AEPutParamDesc, AESizeOfParam and AEDeleteParam, with the results Mac OS
// 9.2.2 gives (ReferenceTests/Retro68/AppleEventParams-macos-9.2.2-ppc.txt).

import GraphiteCore

public extension Descriptor {

    /// A descriptor that can hold keyed items: a record or an Apple Event. A
    /// list holds items by position, so a keyword put into it is
    /// errAEWrongDataType and one looked up or deleted is errAEDescNotFound;
    /// anything else (a value, the null descriptor) is errAENotAEDesc.
    private func requireKeyed(missing: MacError) throws(MacError) {
        if isKeyed || isAppleEvent { return }
        if isList { throw missing }
        throw .notDescriptor
    }

    /// AEPutParamPtr and AEPutParamDesc: sets the item of a keyword, replacing
    /// one that is there. An attribute of the same keyword is another item.
    mutating func putParameter(_ keyword: FourCharCode, _ descriptor: Descriptor) throws(MacError) {
        try requireKeyed(missing: .wrongDataType)
        self[keyword] = descriptor
    }

    /// AESizeOfParam: the size in bytes of a keyword's item data;
    /// errAEDescNotFound if there is none.
    func sizeOfParameter(_ keyword: FourCharCode) throws(MacError) -> Int {
        try requireKeyed(missing: .descriptorNotFound)
        guard let item = self[keyword] else { throw .descriptorNotFound }
        return item.bytes.count
    }

    /// AEDeleteParam: removes the item of a keyword. errAEDescNotFound if
    /// there is none, so deleting twice fails the second time; attributes are
    /// not parameters, and deleting one is that error as well.
    mutating func deleteParameter(_ keyword: FourCharCode) throws(MacError) {
        try requireKeyed(missing: .descriptorNotFound)
        guard self[keyword] != nil else { throw .descriptorNotFound }
        self[keyword] = nil
    }
}
