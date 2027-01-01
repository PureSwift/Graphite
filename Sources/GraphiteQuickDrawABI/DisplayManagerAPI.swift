// The Display Manager, for the one display there is: the screen, always on,
// with one mode of one depth. What would change that is refused, and what
// leaves it as it is succeeds. There are no display components, so their lists
// are empty.

import CQuickDraw
import GraphiteCore
import Graphite2D

private enum Displays {

    /// The screen's display ID. The IDs of displays start here.
    static let screen = DisplayIDType(kFirstDisplayID)

    /// The screen's only mode and depth.
    static let mode: UInt32 = 128
    static var depthMode: UInt32 { UInt32(kDepthMode1) }

    /// The handle a program passes between beginning and ending a change.
    nonisolated(unsafe) static let state = newByteHandle([0, 0, 0, 0])

    /// GrayRgn: what the displays cover.
    nonisolated(unsafe) static let desktop: CRgnHandle = {
        let region = RegionStorage.make()
        RegionStorage.store(Graphite2D.Region(rect: GraphiteCore.Rect(Screen.bounds)), in: region)
        return region
    }()

    nonisolated(unsafe) static var notifications = DisplayNotifications()
    /// DMRegisterNotifyProc's, which would be sent the Display Notice event.
    nonisolated(unsafe) static var plainNotifications = DisplayNotifications()

    static func isScreen(_ device: GDHandle?) -> Bool { device == Devices.main }

    /// No error for the screen, and not found for any other device or ID.
    static func check(_ device: GDHandle?) -> Int16 { isScreen(device) ? QuickDrawError.none : QuickDrawError.displayNotFound }
    static func check(_ display: DisplayIDType) -> Int16 { display == screen ? QuickDrawError.none : QuickDrawError.displayNotFound }
}

private func give<T>(_ value: T, _ result: UnsafeMutablePointer<T>?) -> Int16 {
    guard let result else { return QuickDrawError.parameter }
    result.pointee = value
    return QuickDrawError.none
}

// MARK: The displays

@c @implementation
public func DMGetFirstScreenDevice(_ activeOnly: QDBoolean) -> GDHandle? { Devices.main }

@c @implementation
public func DMGetNextScreenDevice(_ theDevice: GDHandle?, _ activeOnly: QDBoolean) -> GDHandle? { nil }

@c @implementation
public func DMGetDisplayIDByGDevice(_ displayDevice: GDHandle?, _ displayID: UnsafeMutablePointer<DisplayIDType>?,
                                    _ failToMain: QDBoolean) -> Int16 {
    guard Displays.isScreen(displayDevice) || failToMain != boolean(false) else { return QuickDrawError.displayNotFound }
    return give(Displays.screen, displayID)
}

@c @implementation
public func DMGetGDeviceByDisplayID(_ displayID: DisplayIDType, _ displayDevice: UnsafeMutablePointer<GDHandle?>?,
                                    _ failToMain: QDBoolean) -> Int16 {
    guard displayID == Displays.screen || failToMain != boolean(false) else { return QuickDrawError.displayNotFound }
    return give(Devices.main, displayDevice)
}

/// The region is the library's own.
@c @implementation
public func DMGetDeskRegion(_ desktopRegion: UnsafeMutablePointer<RgnHandle?>?) -> Int16 { give(Displays.desktop, desktopRegion) }

/// There is no desktop picture to draw.
@c @implementation
public func DMDrawDesktopRect(_ globalRect: UnsafeMutablePointer<CQuickDraw.Rect>?) {}

@c @implementation
public func DMDrawDesktopRegion(_ globalRgn: RgnHandle?) {}

// MARK: Changing them

@c @implementation
public func DMBeginConfigureDisplays(_ displayState: UnsafeMutablePointer<UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?>?) -> Int16 {
    give(Displays.state, displayState)
}

@c @implementation
public func DMEndConfigureDisplays(_ displayState: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?) -> Int16 {
    displayState == Displays.state ? QuickDrawError.none : QuickDrawError.parameter
}

/// No driver could show another display.
@c @implementation
public func DMAddDisplay(_ newDevice: GDHandle?, _ driver: Int16, _ mode: UInt32, _ reserved: UInt32, _ displayID: UInt32,
                         _ displayComponent: Component?, _ displayState: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?) -> Int16 {
    QuickDrawError.unimplemented
}

@c @implementation
public func DMNewDisplay(_ newDevice: UnsafeMutablePointer<GDHandle?>?, _ driverRefNum: Int16, _ mode: UInt32, _ reserved: UInt32,
                         _ displayID: DisplayIDType, _ displayComponent: Component?,
                         _ displayState: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?) -> Int16 {
    newDevice?.pointee = nil
    return QuickDrawError.unimplemented
}

@c @implementation
public func DMRemoveDisplay(_ removeDevice: GDHandle?, _ displayState: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?) -> Int16 {
    Displays.isScreen(removeDevice) ? QuickDrawError.unimplemented : QuickDrawError.displayNotFound
}

@c @implementation
public func DMDisposeDisplay(_ disposeDevice: GDHandle?, _ displayState: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?) -> Int16 {
    DMRemoveDisplay(disposeDevice, displayState)
}

/// The main display is always at (0, 0).
@c @implementation
public func DMMoveDisplay(_ moveDevice: GDHandle?, _ x: Int16, _ y: Int16,
                          _ displayState: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?) -> Int16 {
    guard Displays.isScreen(moveDevice) else { return QuickDrawError.displayNotFound }
    return x == 0 && y == 0 ? QuickDrawError.none : QuickDrawError.mainDisplayCannotMove
}

@c @implementation
public func DMEnableDisplay(_ enableDevice: GDHandle?, _ displayState: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?) -> Int16 {
    Displays.check(enableDevice)
}

/// Disabling the last display enables it again, as documented.
@c @implementation
public func DMDisableDisplay(_ disableDevice: GDHandle?, _ displayState: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?) -> Int16 {
    Displays.check(disableDevice)
}

@c @implementation
public func DMSetMainDisplay(_ newMainDevice: GDHandle?, _ displayState: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?) -> Int16 {
    Displays.check(newMainDevice)
}

/// Nothing has changed that the user would have to confirm, or to be saved.
@c @implementation
public func DMConfirmConfiguration(_ filterProc: DMModalFilterUPP?, _ confirmFlags: UInt32, _ reserved: UInt32,
                                   _ displayState: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?) -> Int16 { QuickDrawError.none }

@c @implementation
public func DMSaveScreenPrefs(_ reserved1: UInt32, _ saveFlags: UInt32, _ reserved2: UInt32) -> Int16 { QuickDrawError.none }

// MARK: Modes

private func switchInfo() -> VDSwitchInfoRec {
    VDSwitchInfoRec(csMode: UInt16(Displays.depthMode), csData: Displays.mode, csPage: 0, csBaseAddr: Screen.pixels, csReserved: 0)
}

@c @implementation
public func DMGetDisplayMode(_ theDevice: GDHandle?, _ switchInfo: VDSwitchInfoPtr?) -> Int16 {
    guard Displays.isScreen(theDevice) else { return QuickDrawError.displayNotFound }
    return give(GraphiteQuickDrawABI.switchInfo(), switchInfo)
}

@c @implementation
public func DMSetDisplayMode(_ theDevice: GDHandle?, _ mode: UInt32, _ depthMode: UnsafeMutablePointer<UInt32>?, _ reserved: UInt32,
                             _ displayState: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?) -> Int16 {
    guard Displays.isScreen(theDevice) else { return QuickDrawError.displayNotFound }
    guard mode == Displays.mode, depthMode.map({ $0.pointee == Displays.depthMode }) ?? true else { return QuickDrawError.parameter }
    return QuickDrawError.none
}

/// The switch flags' bit for a depth the mode doesn't have.
private let depthNotAvailable: UInt32 = 1 << 1

@c @implementation
public func DMCheckDisplayMode(_ theDevice: GDHandle?, _ mode: UInt32, _ depthMode: UInt32, _ switchFlags: UnsafeMutablePointer<UInt32>?,
                               _ reserved: UInt32, _ modeOk: UnsafeMutablePointer<QDStoredBoolean>?) -> Int16 {
    guard Displays.isScreen(theDevice) else { return QuickDrawError.displayNotFound }
    let hasDepth = depthMode == Displays.depthMode
    switchFlags?.pointee = hasDepth ? 0 : depthNotAvailable
    return give(QDStoredBoolean(mode == Displays.mode && hasDepth), modeOk)
}

/// The records a mode list's one entry points at.
private final class ModeRecords {
    let info = UnsafeMutablePointer<VDSwitchInfoRec>.allocate(capacity: 1)
    let resolution = UnsafeMutablePointer<VDResolutionInfoRec>.allocate(capacity: 1)
    let timing = UnsafeMutablePointer<VDTimingInfoRec>.allocate(capacity: 1)
    let pixels = UnsafeMutablePointer<VPBlock>.allocate(capacity: 1)
    let depth = UnsafeMutablePointer<DMDepthInfoRec>.allocate(capacity: 1)
    let depths = UnsafeMutablePointer<DMDepthInfoBlockRec>.allocate(capacity: 1)
    let name = UnsafeMutablePointer<UInt8>.allocate(capacity: 256)
    let entry = UnsafeMutablePointer<DMDisplayModeListEntryRec>.allocate(capacity: 1)

    init() {
        let width = Screen.bounds.right - Screen.bounds.left, height = Screen.bounds.bottom - Screen.bounds.top
        info.initialize(to: switchInfo())
        resolution.initialize(to: VDResolutionInfoRec(csPreviousDisplayModeID: 0, csDisplayModeID: Displays.mode,
                                                      csHorizontalPixels: UInt32(width), csVerticalLines: UInt32(height),
                                                      csRefreshRate: 60 << 16, csMaxDepthMode: UInt16(Displays.depthMode),
                                                      csResolutionFlags: 0, csReserved: 0))
        timing.initialize(to: VDTimingInfoRec(csTimingMode: Displays.mode, csTimingReserved: 0, csTimingFormat: 0, csTimingData: 0,
                                              csTimingFlags: 0))
        let map = Devices.main.pointee?.pointee.gdPMap?.pointee?.pointee ?? CPixMap()
        pixels.initialize(to: VPBlock(vpBaseOffset: 0, vpRowBytes: Screen.rowBytes, vpBounds: Screen.bounds, vpVersion: 0, vpPackType: 0,
                                      vpPackSize: 0, vpHRes: 72 << 16, vpVRes: 72 << 16, vpPixelType: map.pixelType,
                                      vpPixelSize: map.pixelSize, vpCmpCount: map.cmpCount, vpCmpSize: map.cmpSize, vpPlaneBytes: 0))
        depth.initialize(to: DMDepthInfoRec(depthSwitchInfo: info, depthVPBlock: pixels, depthFlags: 0, depthReserved1: 0, depthReserved2: 0))
        depths.initialize(to: DMDepthInfoBlockRec(depthBlockCount: 1, depthVPBlock: depth, depthBlockFlags: 0, depthBlockReserved1: 0,
                                                  depthBlockReserved2: 0))
        store("\(width) x \(height)", in: name)
        entry.initialize(to: DMDisplayModeListEntryRec(displayModeFlags: 0, displayModeSwitchInfo: info, displayModeResolutionInfo: resolution,
                                                       displayModeTimingInfo: timing, displayModeDepthBlockInfo: depths,
                                                       displayModeVersion: UInt32(kDisplayModeEntryVersionZero), displayModeName: name,
                                                       displayModeDisplayInfo: nil))
    }

    deinit {
        info.deallocate()
        resolution.deallocate()
        timing.deallocate()
        pixels.deallocate()
        depth.deallocate()
        depths.deallocate()
        name.deallocate()
        entry.deallocate()
    }
}

/// Writes ASCII text as a Pascal string.
private func store(_ text: String, in name: UnsafeMutablePointer<UInt8>) {
    name.pointee = UInt8(text.utf8.count)
    for (index, byte) in text.utf8.enumerated() { name[index + 1] = byte }
}

/// The lists a program holds, each a block whose address stands for it.
private enum Lists {
    enum Kind {
        case modes(ModeRecords)
        case components
    }

    nonisolated(unsafe) static var open: [UnsafeMutableRawPointer: Kind] = [:]

    static func make(_ kind: Kind, count: UInt32, _ result: UnsafeMutablePointer<DMListIndexType>?,
                     _ list: UnsafeMutablePointer<DMListType?>?) -> Int16 {
        guard let list else { return QuickDrawError.parameter }
        let block = UnsafeMutableRawPointer.allocate(byteCount: 4, alignment: 4)
        open[block] = kind
        result?.pointee = count
        list.pointee = block
        return QuickDrawError.none
    }
}

@c @implementation
public func DMNewDisplayModeList(_ displayID: DisplayIDType, _ modeListFlags: UInt32, _ reserved: UInt32,
                                 _ thePanelCount: UnsafeMutablePointer<DMListIndexType>?, _ thePanelList: UnsafeMutablePointer<DMListType?>?) -> Int16 {
    guard displayID == Displays.screen else { return QuickDrawError.displayNotFound }
    return Lists.make(.modes(ModeRecords()), count: 1, thePanelCount, thePanelList)
}

@c @implementation
public func DMGetIndexedDisplayModeFromList(_ panelList: DMListType?, _ itemIndex: DMListIndexType, _ reserved: UInt32,
                                            _ listIterator: DMDisplayModeListIteratorUPP?, _ userData: UnsafeMutableRawPointer?) -> Int16 {
    guard let panelList, let listIterator, case .modes(let records)? = Lists.open[panelList] else { return QuickDrawError.parameter }
    guard itemIndex == 0 else { return QuickDrawError.displayNotFound }
    listIterator(userData, itemIndex, records.entry)
    return QuickDrawError.none
}

@c @implementation
public func DMDisposeList(_ panelList: DMListType?) -> Int16 {
    guard let panelList, Lists.open.removeValue(forKey: panelList) != nil else { return QuickDrawError.parameter }
    panelList.deallocate()
    return QuickDrawError.none
}

// MARK: Mirroring

@c @implementation
public func DMQDIsMirroringCapable(_ qdIsMirroringCapable: UnsafeMutablePointer<QDStoredBoolean>?) -> Int16 { give(QDStoredBoolean(false), qdIsMirroringCapable) }

@c @implementation
public func DMCanMirrorNow(_ canMirrorNow: UnsafeMutablePointer<QDStoredBoolean>?) -> Int16 { give(QDStoredBoolean(false), canMirrorNow) }

@c @implementation
public func DMIsMirroringOn(_ isMirroringOn: UnsafeMutablePointer<QDStoredBoolean>?) -> Int16 { give(QDStoredBoolean(false), isMirroringOn) }

@c @implementation
public func DMMirrorDevices(_ gD1: GDHandle?, _ gD2: GDHandle?, _ displayState: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?) -> Int16 {
    QuickDrawError.unimplemented
}

@c @implementation
public func DMUnmirrorDevice(_ gDevice: GDHandle?, _ displayState: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?) -> Int16 {
    Displays.check(gDevice)
}

@c @implementation
public func DMGetNextMirroredDevice(_ gDevice: GDHandle?, _ mirroredDevice: UnsafeMutablePointer<GDHandle?>?) -> Int16 {
    give(nil, mirroredDevice)
}

@c @implementation
public func DMBlockMirroring() -> Int16 { QuickDrawError.none }

@c @implementation
public func DMUnblockMirroring() -> Int16 { QuickDrawError.none }

// MARK: Notification

private func address(_ routine: (some Any)?) -> UInt { routine.map { UInt(bitPattern: unsafeBitCast($0, to: UnsafeRawPointer.self)) } ?? 0 }

private func notify(_ listener: DisplayNotifications.Listener, _ message: DisplayNotifications.Message, _ data: UnsafeMutableRawPointer? = nil) {
    guard let procedure = UnsafeRawPointer(bitPattern: listener.procedure) else { return }
    unsafeBitCast(procedure, to: DMExtendedNotificationUPP.self)(UnsafeMutableRawPointer(bitPattern: listener.userData), message.rawValue, data)
}

/// The procedure is kept; the displays never change, so it is never called.
@c @implementation
public func DMRegisterNotifyProc(_ notificationProc: DMNotificationUPP?, _ whichPSN: DMProcessInfoPtr?) -> Int16 {
    Displays.plainNotifications.register(procedure: address(notificationProc), userData: 0, flags: 0) == nil
        ? QuickDrawError.parameter : QuickDrawError.none
}

@c @implementation
public func DMRemoveNotifyProc(_ notificationProc: DMNotificationUPP?, _ whichPSN: DMProcessInfoPtr?) -> Int16 {
    Displays.plainNotifications.remove(procedure: address(notificationProc), userData: 0) == nil
        ? QuickDrawError.parameter : QuickDrawError.none
}

/// The procedure is told it was installed, and later that it was removed.
@c @implementation
public func DMRegisterExtendedNotifyProc(_ notifyProc: DMExtendedNotificationUPP?, _ notifyUserData: UnsafeMutableRawPointer?,
                                         _ nofifyOnFlags: UInt16, _ whichPSN: DMProcessInfoPtr?) -> Int16 {
    guard let listener = Displays.notifications.register(procedure: address(notifyProc), userData: UInt(bitPattern: notifyUserData),
                                                         flags: nofifyOnFlags) else { return QuickDrawError.parameter }
    notify(listener, .installed)
    return QuickDrawError.none
}

@c @implementation
public func DMRemoveExtendedNotifyProc(_ notifyProc: DMExtendedNotificationUPP?, _ notifyUserData: UnsafeMutableRawPointer?,
                                       _ whichPSN: DMProcessInfoPtr?, _ removeFlags: UInt16) -> Int16 {
    guard let listener = Displays.notifications.remove(procedure: address(notifyProc), userData: UInt(bitPattern: notifyUserData)) else {
        return QuickDrawError.parameter
    }
    notify(listener, .removed)
    return QuickDrawError.none
}

/// Tells the extended procedures of a change that one program made.
@c @implementation
public func DMSendDependentNotification(_ notifyType: UInt32, _ notifyClass: UInt32, _ displayID: AVIDType,
                                        _ notifyComponent: ComponentInstance?) -> Int16 {
    var record = DependentNotifyRec(notifyType: notifyType, notifyClass: notifyClass, notifyPortID: displayID,
                                    notifyComponent: notifyComponent, notifyVersion: 0, notifyFlags: 0, notifyReserved: 0, notifyFuture: 0)
    for listener in Displays.notifications.listeners {
        withUnsafeMutablePointer(to: &record) { notify(listener, .dependents, UnsafeMutableRawPointer($0)) }
    }
    return QuickDrawError.none
}

// MARK: A display by its number

@c @implementation
public func DMGetNameByAVID(_ theID: AVIDType, _ nameFlags: UInt32, _ name: UnsafeMutablePointer<UInt8>?) -> Int16 {
    guard theID == Displays.screen else { return QuickDrawError.displayNotFound }
    guard let name else { return QuickDrawError.parameter }
    store("Display", in: name)
    return QuickDrawError.none
}

/// The display has no picture and no icons.
@c @implementation
public func DMGetGraphicInfoByAVID(_ theID: AVIDType, _ theAVPcit: UnsafeMutablePointer<PicHandle?>?,
                                   _ theAVIconSuite: UnsafeMutablePointer<UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?>?,
                                   _ theAVLocation: UnsafeMutablePointer<AVLocationRec>?) -> Int16 {
    guard theID == Displays.screen else { return QuickDrawError.displayNotFound }
    theAVPcit?.pointee = nil
    theAVIconSuite?.pointee = nil
    theAVLocation?.pointee = AVLocationRec(locationConstant: 0)
    return QuickDrawError.none
}

@c @implementation
public func DMGetAVPowerState(_ theID: AVIDType, _ getPowerState: AVPowerStatePtr?, _ reserved1: UInt32) -> Int16 {
    guard theID == Displays.screen else { return QuickDrawError.displayNotFound }
    return give(AVPowerStateRec(powerState: UInt32(kAVPowerOn), powerFlags: 0, powerReserved1: 0, powerReserved2: 0), getPowerState)
}

@c @implementation
public func DMSetAVPowerState(_ theID: AVIDType, _ setPowerState: AVPowerStatePtr?, _ powerFlags: UInt32,
                              _ displayState: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?) -> Int16 {
    guard theID == Displays.screen else { return QuickDrawError.displayNotFound }
    guard let setPowerState else { return QuickDrawError.parameter }
    return setPowerState.pointee.powerState == UInt32(kAVPowerOn) ? QuickDrawError.none : QuickDrawError.unimplemented
}

@c @implementation
public func DMGetDeviceAVIDByPortAVID(_ portAVID: AVIDType, _ deviceAVID: UnsafeMutablePointer<AVIDType>?) -> Int16 {
    portAVID == Displays.screen ? give(portAVID, deviceAVID) : QuickDrawError.displayNotFound
}

@c @implementation
public func DMGetEnableByAVID(_ theAVID: AVIDType, _ isAVIDEnabledNow: UnsafeMutablePointer<QDStoredBoolean>?,
                              _ canChangeEnableNow: UnsafeMutablePointer<QDStoredBoolean>?) -> Int16 {
    guard theAVID == Displays.screen else { return QuickDrawError.displayNotFound }
    isAVIDEnabledNow?.pointee = QDStoredBoolean(true)
    canChangeEnableNow?.pointee = QDStoredBoolean(false)
    return QuickDrawError.none
}

@c @implementation
public func DMSetEnableByAVID(_ theAVID: AVIDType, _ doEnable: QDBoolean,
                              _ displayState: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?) -> Int16 { Displays.check(theAVID) }

// MARK: Display components

@c @implementation
public func DMSetDisplayComponent(_ theDevice: GDHandle?, _ displayComponent: Component?) -> Int16 { QuickDrawError.unimplemented }

@c @implementation
public func DMGetDisplayComponent(_ theDevice: GDHandle?, _ displayComponent: UnsafeMutablePointer<Component?>?) -> Int16 {
    guard Displays.isScreen(theDevice) else { return QuickDrawError.displayNotFound }
    return give(nil, displayComponent)
}

@c @implementation
public func DMResolveDisplayComponents() -> Int16 { QuickDrawError.none }

@c @implementation
public func DMDisposeAVComponent(_ theAVComponent: Component?) -> Int16 { QuickDrawError.displayNotFound }

@c @implementation
public func DMNewAVPanelList(_ displayID: DisplayIDType, _ panelType: UInt32, _ minimumFidelity: DMFidelityType, _ panelListFlags: UInt32,
                             _ reserved: UInt32, _ thePanelCount: UnsafeMutablePointer<DMListIndexType>?,
                             _ thePanelList: UnsafeMutablePointer<DMListType?>?) -> Int16 {
    Lists.make(.components, count: 0, thePanelCount, thePanelList)
}

@c @implementation
public func DMNewAVEngineList(_ displayID: DisplayIDType, _ engineType: UInt32, _ minimumFidelity: DMFidelityType, _ engineListFlags: UInt32,
                              _ reserved: UInt32, _ engineCount: UnsafeMutablePointer<DMListIndexType>?,
                              _ engineList: UnsafeMutablePointer<DMListType?>?) -> Int16 {
    Lists.make(.components, count: 0, engineCount, engineList)
}

@c @implementation
public func DMNewAVDeviceList(_ deviceType: UInt32, _ deviceListFlags: UInt32, _ reserved: UInt32,
                              _ deviceCount: UnsafeMutablePointer<DMListIndexType>?, _ deviceList: UnsafeMutablePointer<DMListType?>?) -> Int16 {
    Lists.make(.components, count: 0, deviceCount, deviceList)
}

@c @implementation
public func DMNewAVPortListByPortType(_ subType: UInt32, _ portListFlags: UInt32, _ reserved: UInt32,
                                      _ devicePortCount: UnsafeMutablePointer<DMListIndexType>?,
                                      _ theDevicePortList: UnsafeMutablePointer<DMListType?>?) -> Int16 {
    Lists.make(.components, count: 0, devicePortCount, theDevicePortList)
}

@c @implementation
public func DMNewAVPortListByDeviceAVID(_ theID: AVIDType, _ minimumFidelity: DMFidelityType, _ portListFlags: UInt32, _ reserved: UInt32,
                                        _ devicePortCount: UnsafeMutablePointer<DMListIndexType>?,
                                        _ theDevicePortList: UnsafeMutablePointer<DMListType?>?) -> Int16 {
    Lists.make(.components, count: 0, devicePortCount, theDevicePortList)
}

@c @implementation
public func DMGetIndexedComponentFromList(_ panelList: DMListType?, _ itemIndex: DMListIndexType, _ reserved: UInt32,
                                          _ listIterator: DMComponentListIteratorUPP?, _ userData: UnsafeMutableRawPointer?) -> Int16 {
    guard let panelList, case .components? = Lists.open[panelList] else { return QuickDrawError.parameter }
    return QuickDrawError.displayNotFound
}

@c @implementation
public func DMNewAVIDByPortComponent(_ thePortComponent: Component?, _ portKind: UInt32, _ reserved: UInt32,
                                     _ newID: UnsafeMutablePointer<AVIDType>?) -> Int16 {
    newID?.pointee = AVIDType(kInvalidDisplayID)
    return QuickDrawError.unimplemented
}

@c @implementation
public func DMNewAVIDByDeviceComponent(_ theDeviceComponent: Component?, _ portKind: UInt32, _ reserved: UInt32,
                                       _ newID: UnsafeMutablePointer<DisplayIDType>?) -> Int16 {
    newID?.pointee = DisplayIDType(kInvalidDisplayID)
    return QuickDrawError.unimplemented
}

@c @implementation
public func DMGetPortComponentByAVID(_ thePortID: DisplayIDType, _ thePortComponent: UnsafeMutablePointer<Component?>?,
                                     _ theDesciption: UnsafeMutablePointer<ComponentDescription>?,
                                     _ thePortKind: UnsafeMutablePointer<UInt32>?) -> Int16 {
    thePortComponent?.pointee = nil
    return QuickDrawError.displayNotFound
}

@c @implementation
public func DMGetDeviceComponentByAVID(_ theDeviceID: AVIDType, _ theDeviceComponent: UnsafeMutablePointer<Component?>?,
                                       _ theDesciption: UnsafeMutablePointer<ComponentDescription>?,
                                       _ theDeviceKind: UnsafeMutablePointer<UInt32>?) -> Int16 {
    theDeviceComponent?.pointee = nil
    return QuickDrawError.displayNotFound
}
