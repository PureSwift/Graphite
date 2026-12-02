import GraphiteCore
import Synchronization

/// A Text Services Manager document: text an application takes typing into,
/// which input methods would compose for. Keys arrive as key events, typed
/// with the U.S. layout, so there are no input methods: a document keeps
/// what it was made with and whether it is active.
public final class TSMDocument: Sendable {
    /// The interfaces it supports ('udoc', 'tssm', 'unic'...).
    public let interfaces: [FourCharCode]
    /// The application's reference constant.
    public let refCon: Int
    private let state = Mutex((active: false, usesInputWindow: false))
    private let properties = Mutex<[FourCharCode: [UInt8]]>([:])

    init(interfaces: [FourCharCode], refCon: Int) {
        self.interfaces = interfaces
        self.refCon = refCon
    }

    /// Whether it is the document typing goes to.
    public var isActive: Bool { state.withLock { $0.active } }

    /// Whether input methods compose in a floating window rather than
    /// inline (UseInputWindow).
    public var usesInputWindow: Bool { state.withLock { $0.usesInputWindow } }

    /// TSMSetDocumentProperty: the bytes kept under a tag, replacing any
    /// already there.
    public func setProperty(_ tag: FourCharCode, bytes: [UInt8]) {
        properties.withLock { $0[tag] = bytes }
    }

    /// The bytes kept under a tag, nil if none were set (TSMGetDocumentProperty's
    /// errAEDescNotFound-like -2528).
    public func property(_ tag: FourCharCode) -> [UInt8]? {
        properties.withLock { $0[tag] }
    }

    /// TSMRemoveDocumentProperty: removing a property never set is not an
    /// error.
    public func removeProperty(_ tag: FourCharCode) {
        _ = properties.withLock { $0.removeValue(forKey: tag) }
    }

    fileprivate func setActive(_ active: Bool) { state.withLock { $0.active = active } }
    fileprivate func setUsesInputWindow(_ value: Bool) { state.withLock { $0.usesInputWindow = value } }
}

/// The Text Services Manager's documents: at most one active at a time.
public final class TextServices: Sendable {
    private let documents = Mutex<[ObjectIdentifier: TSMDocument]>([:])

    public init() {}

    /// NewTSMDocument.
    public func newDocument(interfaces: [FourCharCode], refCon: Int) -> TSMDocument {
        let document = TSMDocument(interfaces: interfaces, refCon: refCon)
        documents.withLock { $0[ObjectIdentifier(document)] = document }
        return document
    }

    /// DeleteTSMDocument; a parameter error for a document already deleted.
    public func delete(_ document: TSMDocument) throws(MacError) {
        guard documents.withLock({ $0.removeValue(forKey: ObjectIdentifier(document)) }) != nil else { throw .parameter }
        document.setActive(false)
    }

    /// ActivateTSMDocument: typing goes to it, and no other is active.
    public func activate(_ document: TSMDocument) throws(MacError) {
        let all = try registered(document)
        for other in all where other !== document { other.setActive(false) }
        document.setActive(true)
    }

    /// DeactivateTSMDocument.
    public func deactivate(_ document: TSMDocument) throws(MacError) {
        _ = try registered(document)
        document.setActive(false)
    }

    /// FixTSMDocument: confirms the text being composed, of which there is
    /// none.
    public func fix(_ document: TSMDocument) throws(MacError) {
        _ = try registered(document)
    }

    /// UseInputWindow.
    public func useInputWindow(_ document: TSMDocument, _ value: Bool) throws(MacError) {
        _ = try registered(document)
        document.setUsesInputWindow(value)
    }

    /// The active document, if any.
    public var activeDocument: TSMDocument? {
        documents.withLock { $0.values.first { $0.isActive } }
    }

    private func registered(_ document: TSMDocument) throws(MacError) -> [TSMDocument] {
        let all = documents.withLock { Array($0.values) }
        guard all.contains(where: { $0 === document }) else { throw .parameter }
        return all
    }
}
