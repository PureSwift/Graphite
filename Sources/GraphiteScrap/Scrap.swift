// The Scrap Manager's scraps: named collections of flavors, each a type
// with flags and bytes. A flavor can be promised, with no bytes yet; the
// scrap's promise keeper is asked for them when they are first wanted.
// The clipboard is the scrap named "com.apple.scrap.clipboard". Scraps
// here live in this process; nothing is shared with other programs.

import GraphiteCore

/// A Scrap Manager result code.
public enum ScrapError: Int32, Error, Hashable, Sendable {

    /// noTypeErr (scrapFlavorNotFoundErr): the scrap has no such flavor.
    case flavorNotFound = -102

    /// duplicateScrapFlavorErr: the flavor is already there, and not as a promise.
    case duplicateFlavor = -4989

    /// badScrapRefErr: not a scrap.
    case badScrap = -4990

    /// scrapPromiseNotKeptErr: the keeper didn't put the promised bytes.
    case promiseNotKept = -4992

    /// noScrapPromiseKeeperErr: a flavor is promised and nothing keeps it.
    case noPromiseKeeper = -4993

    /// nilScrapFlavorDataErr: keeping a promise with no bytes.
    case nilFlavorData = -4994

    /// scrapFlavorFlagsMismatchErr: keeping a promise with other flags.
    case flagsMismatch = -4995

    /// scrapFlavorSizeMismatchErr: keeping a promise with another size.
    case sizeMismatch = -4996

    /// illegalScrapFlavorFlagsErr: flags beyond the defined ones.
    case illegalFlags = -4997

    /// illegalScrapFlavorTypeErr: a type of 0.
    case illegalType = -4998

    /// illegalScrapFlavorSizeErr: a size below kScrapFlavorSizeUnknown, or
    /// a negative size with bytes.
    case illegalSize = -4999
}

/// One flavor of a scrap.
public struct ScrapFlavor: Hashable, Sendable {

    /// kScrapFlavorMaskSenderOnly and kScrapFlavorMaskTranslated.
    public static let definedFlags: UInt32 = 0x3

    /// kScrapFlavorSizeUnknown: a promise of bytes whose count isn't known.
    public static let sizeUnknown = -1

    public let type: UInt32

    public let flags: UInt32

    /// How many bytes it has or promises; `sizeUnknown` for a promise of
    /// unknown size.
    public let size: Int

    /// Its bytes; nil while promised.
    public let bytes: [UInt8]?

    public var isPromised: Bool { bytes == nil }
}

/// A named scrap.
public final class Scrap {

    /// kScrapClipboardScrap's name.
    public static let clipboardName = "com.apple.scrap.clipboard"

    /// kScrapFindScrap's name.
    public static let findName = "com.apple.scrap.find"

    public let name: String

    public private(set) var flavors: [ScrapFlavor] = []

    /// What asks for a promised flavor's bytes: it is given the type, and
    /// answers a result code; it should put the flavor before answering.
    public var promiseKeeper: ((UInt32) -> Int32)?

    /// What a clipboard link is told of: the scrap was cleared (nil), or a
    /// flavor was put, new or as the bytes of a promise.
    var changed: ((_ flavor: ScrapFlavor?, _ keptPromise: Bool) -> Void)?

    /// The promised flavors that a linked pasteboard's owner keeps, and
    /// what asks it to.
    var lent: Set<UInt32> = []
    var askLender: ((UInt32) -> Void)?

    public init(name: String) { self.name = name }

    /// Empties the scrap, its promise keeper with it.
    public func clear() {
        empty()
        changed?(nil, false)
    }

    /// Emptied, without telling a link.
    func empty() {
        flavors = []
        promiseKeeper = nil
        lent = []
        standIns = []
    }

    /// The flavors that stand in for ones nobody put: translations a
    /// linked pasteboard offers, which a flavor its owner puts replaces.
    var standIns: Set<UInt32> = []

    /// A flavor from a linked pasteboard: new, promised by that side's
    /// owner, or the bytes of what it promised. One that stands in only
    /// fills its own promise; any other replaces a stand-in. Tells no link.
    func take(_ flavor: ScrapFlavor, standIn: Bool = false) {
        let type = flavor.type
        guard let at = index(of: type) else {
            flavors.append(flavor)
            if flavor.isPromised { lent.insert(type) }
            if standIn { standIns.insert(type) }
            return
        }
        let fills = lent.contains(type) && !flavor.isPromised
        guard standIn ? fills && standIns.contains(type) : fills || standIns.contains(type) else { return }
        flavors[at] = flavor
        if !standIn { standIns.remove(type) }
        if flavor.isPromised { lent.insert(type) } else { lent.remove(type) }
    }

    private func index(of type: UInt32) -> Int? { flavors.firstIndex { $0.type == type } }

    /// PutScrapFlavor: a flavor's bytes, or with nil a promise of `size`
    /// bytes. A size of 0 is a flavor with no bytes, not a promise. A
    /// promised flavor is given its bytes by putting it again with the same
    /// flags and, if known, size.
    public func put(type: UInt32, flags: UInt32, size: Int, bytes: [UInt8]?) throws(ScrapError) {
        guard type != 0 else { throw .illegalType }
        guard flags & ~ScrapFlavor.definedFlags == 0 else { throw .illegalFlags }
        guard size >= ScrapFlavor.sizeUnknown, bytes == nil || size >= 0 else { throw .illegalSize }
        let bytes = size == 0 ? [] : bytes.map { Array($0.prefix(size)) }
        let flavor = ScrapFlavor(type: type, flags: flags, size: size, bytes: bytes)
        guard let at = index(of: type) else {
            flavors.append(flavor)
            changed?(flavor, false)
            return
        }
        let held = flavors[at]
        guard held.isPromised else { throw .duplicateFlavor }
        guard held.flags == flags else { throw .flagsMismatch }
        guard held.size == ScrapFlavor.sizeUnknown || held.size == size else { throw .sizeMismatch }
        guard bytes != nil else { throw .nilFlavorData }
        flavors[at] = flavor
        lent.remove(type)
        changed?(flavor, true)
    }

    /// A flavor, its promise kept first if it is one.
    public func flavor(_ type: UInt32, keepingPromise: Bool = true) throws(ScrapError) -> ScrapFlavor {
        guard let at = index(of: type) else { throw .flavorNotFound }
        guard keepingPromise, flavors[at].isPromised else { return flavors[at] }
        if lent.contains(type) {
            askLender?(type)
        } else {
            guard let promiseKeeper else { throw .noPromiseKeeper }
            let status = promiseKeeper(type)
            guard status == 0 else { throw ScrapError(rawValue: status) ?? .promiseNotKept }
        }
        guard let kept = index(of: type), !flavors[kept].isPromised else { throw .promiseNotKept }
        return flavors[kept]
    }

    /// GetScrapFlavorFlags: a flavor's flags, without keeping its promise.
    public func flags(of type: UInt32) throws(ScrapError) -> UInt32 { try flavor(type, keepingPromise: false).flags }

    /// GetScrapFlavorSize: a flavor's size, keeping its promise when the
    /// size isn't known.
    public func size(of type: UInt32) throws(ScrapError) -> Int {
        let held = try flavor(type, keepingPromise: false)
        return held.size == ScrapFlavor.sizeUnknown ? try flavor(type).size : held.size
    }

    /// GetScrapFlavorData: a flavor's bytes, its promise kept.
    public func bytes(of type: UInt32) throws(ScrapError) -> [UInt8] { try flavor(type).bytes ?? [] }

    /// CallInScrapPromises: every promise kept.
    public func keepPromises() throws(ScrapError) {
        for type in flavors.filter(\.isPromised).map(\.type) { _ = try flavor(type) }
    }
}

/// The process's scraps, by name.
public final class ScrapRegistry {

    nonisolated(unsafe) public static let shared = ScrapRegistry()

    public private(set) var scraps: [String: Scrap] = [:]

    public init() {}

    /// The scrap of a name, made empty the first time.
    public func scrap(named name: String) -> Scrap {
        if let found = scraps[name] { return found }
        let made = Scrap(name: name)
        scraps[name] = made
        // The program's clipboard is one, whichever way it is reached, and so is what it last searched for.
        if self === ScrapRegistry.shared {
            if name == Scrap.clipboardName { ClipboardLink.join(made, to: .shared) }
            if name == Scrap.findName { ClipboardLink.join(made, to: .shared, pasteboard: PasteboardStore.find) }
        }
        return made
    }

    /// The clipboard's scrap: GetCurrentScrap's.
    public var clipboard: Scrap { scrap(named: Scrap.clipboardName) }

    /// Whether an object is one of the registry's scraps.
    public func contains(_ scrap: Scrap) -> Bool { scraps[scrap.name] === scrap }
}
