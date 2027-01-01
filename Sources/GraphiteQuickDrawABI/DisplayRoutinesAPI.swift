// The routine descriptors of the Display Manager's procedures: a UPP is the
// routine's own address, as for QuickDraw's.

import CQuickDraw
import GraphiteCore

private func invoke<Routine>(_ routine: Routine?, _ body: (Routine) -> Void) {
    guard let routine else { return fail() }
    body(routine)
}

// MARK: DMNotification

@c @implementation
public func NewDMNotificationUPP(_ userRoutine: DMNotificationProcPtr?) -> DMNotificationUPP? { userRoutine }

@c @implementation
public func DisposeDMNotificationUPP(_ userUPP: DMNotificationUPP?) {}

@c @implementation
public func InvokeDMNotificationUPP(_ theEvent: UnsafeMutableRawPointer?, _ userUPP: DMNotificationUPP?) {
    invoke(userUPP) { $0(theEvent) }
}

// MARK: DMExtendedNotification

@c @implementation
public func NewDMExtendedNotificationUPP(_ userRoutine: DMExtendedNotificationProcPtr?) -> DMExtendedNotificationUPP? { userRoutine }

@c @implementation
public func DisposeDMExtendedNotificationUPP(_ userUPP: DMExtendedNotificationUPP?) {}

@c @implementation
public func InvokeDMExtendedNotificationUPP(_ userData: UnsafeMutableRawPointer?, _ theMessage: Int16,
    _ notifyData: UnsafeMutableRawPointer?, _ userUPP: DMExtendedNotificationUPP?) {
    invoke(userUPP) { $0(userData, theMessage, notifyData) }
}

// MARK: DMComponentListIterator

@c @implementation
public func NewDMComponentListIteratorUPP(_ userRoutine: DMComponentListIteratorProcPtr?) -> DMComponentListIteratorUPP? { userRoutine }

@c @implementation
public func DisposeDMComponentListIteratorUPP(_ userUPP: DMComponentListIteratorUPP?) {}

@c @implementation
public func InvokeDMComponentListIteratorUPP(_ userData: UnsafeMutableRawPointer?, _ itemIndex: DMListIndexType,
    _ componentInfo: DMComponentListEntryPtr?, _ userUPP: DMComponentListIteratorUPP?) {
    invoke(userUPP) { $0(userData, itemIndex, componentInfo) }
}

// MARK: DMDisplayModeListIterator

@c @implementation
public func NewDMDisplayModeListIteratorUPP(_ userRoutine: DMDisplayModeListIteratorProcPtr?) -> DMDisplayModeListIteratorUPP? { userRoutine }

@c @implementation
public func DisposeDMDisplayModeListIteratorUPP(_ userUPP: DMDisplayModeListIteratorUPP?) {}

@c @implementation
public func InvokeDMDisplayModeListIteratorUPP(_ userData: UnsafeMutableRawPointer?, _ itemIndex: DMListIndexType,
    _ displaymodeInfo: DMDisplayModeListEntryPtr?, _ userUPP: DMDisplayModeListIteratorUPP?) {
    invoke(userUPP) { $0(userData, itemIndex, displaymodeInfo) }
}

// MARK: DMProfileListIterator

@c @implementation
public func NewDMProfileListIteratorUPP(_ userRoutine: DMProfileListIteratorProcPtr?) -> DMProfileListIteratorUPP? { userRoutine }

@c @implementation
public func DisposeDMProfileListIteratorUPP(_ userUPP: DMProfileListIteratorUPP?) {}

@c @implementation
public func InvokeDMProfileListIteratorUPP(_ userData: UnsafeMutableRawPointer?, _ itemIndex: DMListIndexType,
    _ profileInfo: DMProfileListEntryPtr?, _ userUPP: DMProfileListIteratorUPP?) {
    invoke(userUPP) { $0(userData, itemIndex, profileInfo) }
}

// MARK: DMDisplayListIterator

@c @implementation
public func NewDMDisplayListIteratorUPP(_ userRoutine: DMDisplayListIteratorProcPtr?) -> DMDisplayListIteratorUPP? { userRoutine }

@c @implementation
public func DisposeDMDisplayListIteratorUPP(_ userUPP: DMDisplayListIteratorUPP?) {}

@c @implementation
public func InvokeDMDisplayListIteratorUPP(_ userData: UnsafeMutableRawPointer?, _ itemIndex: DMListIndexType,
    _ displaymodeInfo: DisplayListEntryPtr?, _ userUPP: DMDisplayListIteratorUPP?) {
    invoke(userUPP) { $0(userData, itemIndex, displaymodeInfo) }
}
