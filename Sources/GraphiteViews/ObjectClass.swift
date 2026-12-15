// HIObject's classes: a program registers its own under a name, over another,
// and makes objects of them. What an object is sent as it is made and goes
// away is its host's to send, to the classes `lineage` gives in order.

import GraphiteCore

/// A registered class. `Handler` is what its host calls for its events.
public final class ObjectClass<Handler> {

    /// Its reverse DNS name, such as com.apple.hiview.
    public let identifier: String
    public let base: ObjectClass?
    /// None for a class that adds nothing to its base.
    public let handler: Handler?

    /// Objects of this class itself; those of its subclasses are theirs.
    public private(set) var instanceCount = 0
    fileprivate var subclassCount = 0

    fileprivate init(identifier: String, base: ObjectClass?, handler: Handler?) {
        self.identifier = identifier
        self.base = base
        self.handler = handler
    }

    /// From the class without a base to this one, the order objects are
    /// constructed and initialized in. They are destroyed in the other.
    public var lineage: [ObjectClass] { (base?.lineage ?? []) + [self] }

    /// HIObjectIsOfClass: whether it is the class named or comes from it.
    public func isKind(of identifier: String) -> Bool {
        self.identifier == identifier || base?.isKind(of: identifier) == true
    }

    /// HIObjectCreate has made an object of it.
    public func addInstance() { instanceCount += 1 }

    /// One has been destroyed.
    public func removeInstance() { instanceCount = max(0, instanceCount - 1) }

    /// Whether it or a class over it has objects.
    fileprivate func hasInstances(in classes: some Sequence<ObjectClass>) -> Bool {
        classes.contains { $0.instanceCount > 0 && $0.lineage.contains { $0 === self } }
    }
}

public struct ObjectClasses<Handler> {

    private var classes: [String: ObjectClass<Handler>] = [:]

    public init() {}

    public subscript(_ identifier: String) -> ObjectClass<Handler>? { classes[identifier] }

    /// HIObjectRegisterSubclass. `constructs` is whether the handler takes the
    /// construct event, which it has to; a class without a handler needn't.
    @discardableResult
    public mutating func register(_ identifier: String, base: String?, handler: Handler?, constructs: Bool) throws(ViewError)
        -> ObjectClass<Handler> {
        guard classes[identifier] == nil else { throw .classExists }
        guard handler == nil || constructs else { throw .parameter }
        var parent: ObjectClass<Handler>?
        if let base {
            parent = classes[base]
            guard parent != nil else { throw .parameter }
        }
        let new = ObjectClass(identifier: identifier, base: parent, handler: handler)
        parent?.subclassCount += 1
        classes[identifier] = new
        return new
    }

    /// HIObjectUnregisterClass: not while there are objects of it or of its
    /// subclasses, nor while there are those.
    public mutating func unregister(_ type: ObjectClass<Handler>) throws(ViewError) {
        guard classes[type.identifier] === type else { throw .parameter }
        guard !type.hasInstances(in: classes.values) else { throw .classHasInstances }
        guard type.subclassCount == 0 else { throw .classHasSubclasses }
        type.base?.subclassCount -= 1
        classes[type.identifier] = nil
    }
}

/// When an object's delegate gets its events: before the object's own
/// handlers or after them.
public enum DelegatePosition: UInt32, Hashable, Sendable, CaseIterable {
    case before = 1
    case after = 2
}

/// An object's delegates, by what their host calls them.
public struct ObjectDelegates<Object: Equatable> {

    private var lists: [DelegatePosition: [Object]] = [:]

    public init() {}

    /// The last added first.
    public subscript(_ position: DelegatePosition) -> [Object] { lists[position] ?? [] }

    /// HIObjectAddDelegate.
    public mutating func add(_ delegate: Object, at position: DelegatePosition) {
        lists[position, default: []].insert(delegate, at: 0)
    }

    /// HIObjectRemoveDelegate.
    public mutating func remove(_ delegate: Object, at position: DelegatePosition) throws(ViewError) {
        guard let index = lists[position]?.firstIndex(of: delegate) else { throw .delegateNotFound }
        lists[position]?.remove(at: index)
    }
}
