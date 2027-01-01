import Testing
import CQuickDraw
import GraphiteCore
@testable import GraphiteQuickDrawABI

/// What the callbacks below were given.
private struct Heard {
    var messages: [Int16] = []
    var displays: [UInt32] = []
    var width: UInt32 = 0
    var height: UInt32 = 0
    var depth: Int16 = 0
    var mode: UInt32 = 0
    var name = ""
}

private func heard(_ data: UnsafeMutableRawPointer?) -> UnsafeMutablePointer<Heard>? { data?.assumingMemoryBound(to: Heard.self) }

private let listen: DMExtendedNotificationProcPtr = { data, message, notification in
    heard(data)?.pointee.messages.append(message)
    if message == Int16(kDMNotifyDependents), let record = notification?.assumingMemoryBound(to: DependentNotifyRec.self) {
        heard(data)?.pointee.displays.append(record.pointee.notifyPortID)
    }
}

private let readMode: DMDisplayModeListIteratorProcPtr = { data, _, entry in
    guard let heard = heard(data), let entry = entry?.pointee else { return }
    heard.pointee.width = entry.displayModeResolutionInfo.pointee.csHorizontalPixels
    heard.pointee.height = entry.displayModeResolutionInfo.pointee.csVerticalLines
    heard.pointee.depth = entry.displayModeDepthBlockInfo.pointee.depthVPBlock.pointee.depthVPBlock.pointee.vpPixelSize
    heard.pointee.mode = entry.displayModeSwitchInfo.pointee.csData
    if let name = entry.displayModeName {
        heard.pointee.name = String(decoding: UnsafeBufferPointer(start: name + 1, count: Int(name.pointee)), as: UTF8.self)
    }
}

extension QuickDrawTests {

    @Suite struct DisplayManagerAPITests {

        private let missing: Int16 = -6229

        /// Display Manager Reference: DMGetFirstScreenDevice, DMGetNextScreenDevice.
        @Test func theScreenIsTheOnlyDevice() throws {
            let screen = try #require(DMGetFirstScreenDevice(boolean(true)))
            #expect(screen == GetMainDevice())
            #expect(DMGetNextScreenDevice(screen, boolean(false)) == nil)
        }

        /// Display Manager Reference: failToMain.
        @Test func idsFallBackToTheMainScreen() {
            let screen = GetMainDevice()
            var id: DisplayIDType = 0, device: GDHandle?
            #expect(DMGetDisplayIDByGDevice(screen, &id, boolean(false)) == 0)
            #expect(id != DisplayIDType(kInvalidDisplayID))
            #expect(DMGetGDeviceByDisplayID(id, &device, boolean(false)) == 0)
            #expect(device == screen)

            #expect(DMGetDisplayIDByGDevice(nil, &id, boolean(false)) == missing)
            #expect(DMGetDisplayIDByGDevice(nil, &id, boolean(true)) == 0)
            device = nil
            #expect(DMGetGDeviceByDisplayID(id + 1, &device, boolean(false)) == missing)
            #expect(device == nil)
            #expect(DMGetGDeviceByDisplayID(id + 1, &device, boolean(true)) == 0)
            #expect(device == screen)
        }

        @Test func theModeListDescribesTheScreen() throws {
            let screen = try #require(GetMainDevice()?.pointee?.pointee)
            var id: DisplayIDType = 0, count: DMListIndexType = 0, list: DMListType?
            #expect(DMGetDisplayIDByGDevice(GetMainDevice(), &id, boolean(false)) == 0)
            #expect(DMNewDisplayModeList(id + 1, 0, 0, &count, &list) == missing)
            #expect(DMNewDisplayModeList(id, 0, 0, &count, &list) == 0)
            #expect(count == 1)

            var found = Heard()
            #expect(DMGetIndexedDisplayModeFromList(list, 0, 0, readMode, &found) == 0)
            #expect(found.width == UInt32(screen.gdRect.right - screen.gdRect.left))
            #expect(found.height == UInt32(screen.gdRect.bottom - screen.gdRect.top))
            #expect(found.depth == screen.gdPMap.pointee?.pointee.pixelSize)
            #expect(found.name == "\(found.width) x \(found.height)")
            #expect(DMGetIndexedDisplayModeFromList(list, 1, 0, readMode, &found) == missing)

            var now = VDSwitchInfoRec()
            #expect(DMGetDisplayMode(GetMainDevice(), &now) == 0)
            #expect(now.csData == found.mode)
            #expect(DMDisposeList(list) == 0)
            #expect(DMDisposeList(list) == -50)
        }

        @Test func onlyTheCurrentModeCanBeSet() {
            let screen = GetMainDevice()
            var now = VDSwitchInfoRec(), flags: UInt32 = 9, ok = QDStoredBoolean(false)
            #expect(DMGetDisplayMode(screen, &now) == 0)
            var depth = UInt32(now.csMode)
            #expect(DMCheckDisplayMode(screen, now.csData, depth, &flags, 0, &ok) == 0)
            #expect(boolean(ok) == boolean(true) && flags == 0)
            #expect(DMCheckDisplayMode(screen, now.csData, depth + 1, &flags, 0, &ok) == 0)
            #expect(boolean(ok) == boolean(false) && flags == 2)
            #expect(DMSetDisplayMode(screen, now.csData, &depth, 0, nil) == 0)
            #expect(DMSetDisplayMode(screen, now.csData + 1, &depth, 0, nil) == -50)
        }

        /// Display Manager Reference: DMDisableDisplay (the last display stays
        /// enabled), DMMoveDisplay (the main screen is at (0, 0)).
        @Test func theLastDisplayStaysOnAtTheOrigin() {
            let screen = GetMainDevice()
            var state: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?
            #expect(DMBeginConfigureDisplays(&state) == 0)
            #expect(state != nil)
            #expect(DMDisableDisplay(screen, state) == 0)
            #expect(DMMoveDisplay(screen, 0, 0, state) == 0)
            #expect(DMMoveDisplay(screen, 10, 0, state) == -6231)
            #expect(DMSetMainDisplay(screen, state) == 0)
            #expect(DMSetMainDisplay(nil, state) == missing)
            #expect(DMEndConfigureDisplays(state) == 0)
            #expect(DMEndConfigureDisplays(nil) == -50)
            #expect(DMGetFirstScreenDevice(boolean(true)) == screen)
        }

        @Test func oneDisplayCannotMirror() {
            var capable = QDStoredBoolean(true), now = QDStoredBoolean(true), on = QDStoredBoolean(true)
            #expect(DMQDIsMirroringCapable(&capable) == 0 && DMCanMirrorNow(&now) == 0 && DMIsMirroringOn(&on) == 0)
            #expect(boolean(capable) == boolean(false) && boolean(now) == boolean(false) && boolean(on) == boolean(false))
            #expect(DMMirrorDevices(GetMainDevice(), GetMainDevice(), nil) != 0)
        }

        @Test func anExtendedProcedureHearsOfItself() {
            withUnsafeTemporaryAllocation(of: Heard.self, capacity: 1) { buffer in
                let data = buffer.baseAddress!
                data.initialize(to: Heard())
                defer { data.deinitialize(count: 1) }
                #expect(DMRegisterExtendedNotifyProc(nil, data, 0, nil) == -50)
                #expect(DMRegisterExtendedNotifyProc(listen, data, 0, nil) == 0)
                #expect(DMSendDependentNotification(0, 0, 7, nil) == 0)
                #expect(DMRemoveExtendedNotifyProc(listen, data, nil, 0) == 0)
                #expect(DMRemoveExtendedNotifyProc(listen, data, nil, 0) == -50)
                #expect(DMSendDependentNotification(0, 0, 8, nil) == 0)
                #expect(data.pointee.messages == [Int16(kDMNotifyInstalled), Int16(kDMNotifyDependents), Int16(kDMNotifyRemoved)])
                #expect(data.pointee.displays == [7])
            }
        }

        @Test func thereAreNoComponents() {
            var count: DMListIndexType = 5, list: DMListType?
            #expect(DMNewAVDeviceList(0, 0, 0, &count, &list) == 0)
            #expect(count == 0)
            #expect(DMGetIndexedComponentFromList(list, 0, 0, { _, _, _ in }, nil) == missing)
            #expect(DMDisposeList(list) == 0)
        }

        /// The records are packed as 68K ones: these sizes are the same in a
        /// 32-bit program.
        @Test func recordsArePacked() {
            #expect(MemoryLayout<VPBlock>.size == 42)
            #expect(MemoryLayout<VDResolutionInfoRec>.size == 30)
            #expect(MemoryLayout<VDTimingInfoRec>.size == 20)
            #expect(MemoryLayout<DMDisplayTimingInfoRec>.size == 80)
        }
    }
}
