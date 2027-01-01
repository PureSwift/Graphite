// The IconRefs of a process, as the layers that export Icon Services hand them
// out: one registry, and each reference by the address a program holds.

import Foundation
import GraphiteCore

/// The registry of a process and the IconRefs that programs hold. An IconRef
/// is the address of its `IconReference`, kept here while it is valid: a
/// released or unregistered one's address means nothing from then on.
public final class IconReferenceTable: @unchecked Sendable {

    /// The one every layer of a process shares.
    public static let shared = IconReferenceTable()

    private let registry = IconRegistry()
    private var references: [UInt: IconReference] = [:]
    private let lock = NSLock()

    public init() {}

    private func locked<Result>(_ body: () throws(MacError) -> Result) throws(MacError) -> Result {
        lock.lock()
        defer {
            references = references.filter { $0.value.isValid }
            lock.unlock()
        }
        return try body()
    }

    private func record(_ reference: IconReference) -> UInt {
        let address = UInt(bitPattern: Unmanaged.passUnretained(reference).toOpaque())
        references[address] = reference
        return address
    }

    /// The IconRef of a reference the registry makes or finds.
    public func address(of make: (IconRegistry) throws(MacError) -> IconReference) throws(MacError) -> UInt {
        try locked { () throws(MacError) in record(try make(registry)) }
    }

    /// Runs `body` with the registry alone, as UnregisterIconRef and the
    /// settings need it.
    public func withRegistry<Result>(_ body: (IconRegistry) throws(MacError) -> Result) throws(MacError) -> Result {
        try locked { () throws(MacError) in try body(registry) }
    }

    /// Runs `body` with a valid IconRef's reference: invalidIconRefErr for
    /// any other address.
    public func with<Result>(_ address: UInt, _ body: (IconReference, IconRegistry) throws(MacError) -> Result) throws(MacError) -> Result {
        try locked { () throws(MacError) in
            guard let reference = references[address], reference.isValid else { throw MacError.invalidIconRef }
            return try body(reference, registry)
        }
    }

    /// IsValidIconRef.
    public func isValid(_ address: UInt) -> Bool {
        (try? with(address) { _, _ in true }) ?? false
    }

    /// CompositeIconRef: the IconRef of one icon over another.
    public func composite(background: UInt, foreground: UInt) throws(MacError) -> UInt {
        try locked { () throws(MacError) in
            guard let back = references[background], let front = references[foreground] else { throw MacError.invalidIconRef }
            return record(try registry.composite(background: back, foreground: front))
        }
    }

    /// IsIconRefComposite: the IconRefs of a composite's parts, nil for an
    /// IconRef that isn't one.
    public func parts(of address: UInt) throws(MacError) -> (background: UInt, foreground: UInt)? {
        try locked { () throws(MacError) in
            guard let reference = references[address], reference.isValid else { throw MacError.invalidIconRef }
            return reference.composite.map { (record($0.background), record($0.foreground)) }
        }
    }

    /// GetIconRefVariant: the IconRef to draw a variant with and its
    /// transform.
    public func variant(of address: UInt, kind: GraphiteCore.FourCharCode) throws(MacError) -> (UInt, IconTransform) {
        try locked { () throws(MacError) in
            guard let reference = references[address], reference.isValid else { throw MacError.invalidIconRef }
            let (result, transform) = try registry.variant(of: reference, kind: kind)
            return (record(result), transform)
        }
    }
}

extension IconReference {

    /// The data an IconRef is hit tested with: a composite's foreground's
    /// where it has a member, else its background's.
    public var plottingData: IconDrawing.Data {
        { type in
            if let composite = self.composite {
                return composite.foreground.member(type) ?? composite.background.member(type)
            }
            return self.member(type)
        }
    }

    /// PlotIconRef: what to composite, in order. A composite is its
    /// background, then its foreground.
    public func plots(in rect: Rect, alignment: IconAlignment = .none, transform: IconTransform = .none) -> [IconPlot] {
        let parts = composite.map { [$0.background, $0.foreground] } ?? [self]
        return parts.compactMap { part in
            IconDrawing.plot(in: rect, alignment: alignment, transform: transform, data: { part.member($0) })
        }
    }

    /// IconRefToRgn: the icon's mask in a rectangle, nil with none. Mac OS X
    /// 10.5.8 looks only at the 1-bit masks here, not the 8-bit ones that hit
    /// testing uses.
    public func maskRegion(in rect: Rect, alignment: IconAlignment = .none) -> Region? {
        let data = plottingData
        let deep = Set(IconKind.sizes.map(\.mask8))
        return IconDrawing.region(iconRect: rect, alignment: alignment) { deep.contains($0) ? nil : data($0) }
    }

    /// IconRefToIconFamily: the members of a selector's sizes; with every
    /// size asked for, the members of no size too.
    public func family(_ selector: IconSelector) -> IconFamily {
        var made = IconFamily()
        for (type, bytes) in data.members where IconKind.selector(of: type).map(selector.contains) ?? (selector == .allAvailable) {
            made.members[type] = bytes
        }
        return made
    }
}
