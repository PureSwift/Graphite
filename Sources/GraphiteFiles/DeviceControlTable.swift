// GetDCtlEntry: the Device Manager's unit table, as Mac OS 9.2.2 keeps it
// (ReferenceTests/Retro68/DeviceManager-macos-9.2.2-ppc.txt). A driver's
// reference number is the complement of its unit number, so -1 is unit 0;
// the table the capture ran on had 96 units, and an entry was there for the
// units with a driver open, and nil for the rest. An entry's dCtlRefNum is
// the number it is looked up by. Which drivers are open belongs to the
// machine, so a table is empty until its owner adds the drivers it has: a
// program that has none gets nil for every number, as it would for a unit
// that has no driver.

import GraphiteCore

/// A device control entry, the part of a DCtlEntry that every driver has.
public struct DeviceControlEntry: Hashable, Sendable {
    /// dCtlRefNum.
    public var referenceNumber: Int16
    /// dCtlFlags: 0x4400 is a RAM-based driver that is open, 0x1F2C a desk accessory's.
    public var flags: UInt16
    /// dCtlDelay.
    public var delay: Int16 = 0
    /// dCtlEMask.
    public var eventMask: UInt16 = 0
    /// dCtlMenu.
    public var menu: Int16 = 0

    public init(referenceNumber: Int16, flags: UInt16, delay: Int16 = 0, eventMask: UInt16 = 0, menu: Int16 = 0) {
        self.referenceNumber = referenceNumber
        self.flags = flags
        self.delay = delay
        self.eventMask = eventMask
        self.menu = menu
    }
}

/// The unit table.
public struct DeviceControlTable: Sendable {

    /// The number of units: 96 on the machine of the capture.
    public let unitCount: Int
    private var entries: [Int16: DeviceControlEntry] = [:]

    public init(unitCount: Int = 96) {
        self.unitCount = unitCount
    }

    /// Opens a driver: its entry is there from now on, under its reference
    /// number. dInstErr (-26) for a number that names no unit of the table.
    public mutating func add(_ entry: DeviceControlEntry) throws(MacError) {
        guard isUnit(entry.referenceNumber) else { throw MacError(-26) }
        entries[entry.referenceNumber] = entry
    }

    /// GetDCtlEntry: the entry of an open driver, nil for a unit that has
    /// none and for a number that is no driver's. The capture's numbers from
    /// 0 up were bytes of other things, which no program should read.
    public func entry(referenceNumber: Int16) -> DeviceControlEntry? {
        isUnit(referenceNumber) ? entries[referenceNumber] : nil
    }

    private func isUnit(_ referenceNumber: Int16) -> Bool {
        referenceNumber < 0 && Int(-1 - Int(referenceNumber)) < unitCount
    }
}
