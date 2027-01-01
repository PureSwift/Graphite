/*
 * The Display Manager and the records of Video.h it uses, written by hand from
 * Apple's documentation. QuickdrawCarbon.h includes it. What is a long in a
 * 32-bit program is 32 bits here.
 */
#ifndef QUICKDRAWDISPLAYS_H
#define QUICKDRAWDISPLAYS_H

#include "Quickdraw.h"
#include "QuickdrawLowMemory.h"

#ifdef __cplusplus
extern "C" {
#endif

#pragma pack(push, 2)

/* MARK: Video.h's records */

enum { kDepthMode1 = 128 };
enum { kAVPowerOff = 0, kAVPowerStandby = 1, kAVPowerSuspend = 2, kAVPowerOn = 3 };

typedef struct VPBlock {
    UInt32 vpBaseOffset;
    SInt16 vpRowBytes;
    Rect vpBounds;
    SInt16 vpVersion;
    SInt16 vpPackType;
    SInt32 vpPackSize;
    SInt32 vpHRes;
    SInt32 vpVRes;
    SInt16 vpPixelType;
    SInt16 vpPixelSize;
    SInt16 vpCmpCount;
    SInt16 vpCmpSize;
    SInt32 vpPlaneBytes;
} VPBlock, *VPBlockPtr;

typedef struct VDSwitchInfoRec {
    UInt16 csMode;
    UInt32 csData;
    UInt16 csPage;
    Ptr csBaseAddr;
    UInt32 csReserved;
} VDSwitchInfoRec, *VDSwitchInfoPtr;

typedef struct VDResolutionInfoRec {
    UInt32 csPreviousDisplayModeID;
    UInt32 csDisplayModeID;
    UInt32 csHorizontalPixels;
    UInt32 csVerticalLines;
    SInt32 csRefreshRate;
    UInt16 csMaxDepthMode;
    UInt32 csResolutionFlags;
    UInt32 csReserved;
} VDResolutionInfoRec, *VDResolutionInfoPtr;

typedef struct VDTimingInfoRec {
    UInt32 csTimingMode;
    UInt32 csTimingReserved;
    UInt32 csTimingFormat;
    UInt32 csTimingData;
    UInt32 csTimingFlags;
} VDTimingInfoRec, *VDTimingInfoPtr;

typedef struct VDPowerStateRec {
    UInt32 powerState;
    UInt32 powerFlags;
    UInt32 powerReserved1;
    UInt32 powerReserved2;
} VDPowerStateRec, *VDPowerStatePtr;

/* MARK: Types */

typedef UInt32 DisplayIDType;
typedef UInt32 AVIDType;
typedef UInt32 DMFidelityType;
typedef void *DMListType;
typedef UInt32 DMListIndexType;
typedef void *DMProcessInfoPtr;
typedef void *DMModalFilterUPP;
typedef VDPowerStateRec AVPowerStateRec, *AVPowerStatePtr;

enum { dmOnlyActiveDisplays = 1, dmAllDisplays = 0 };
enum { kInvalidDisplayID = 0x0000, kFirstDisplayID = 0x0100 };
enum {
    kDMNotifyInstalled = 1,
    kDMNotifyEvent = 2,
    kDMNotifyRemoved = 3,
    kDMNotifyPrep = 4,
    kDMNotifyDependents = 6
};
enum { kDisplayModeEntryVersionZero = 0, kDisplayModeEntryVersionOne = 1 };

/* Components.h has this where a program includes it first. */
#ifndef __COMPONENTS__
typedef struct ComponentDescription {
    OSType componentType;
    OSType componentSubType;
    OSType componentManufacturer;
    UInt32 componentFlags;
    UInt32 componentFlagsMask;
} ComponentDescription;
#endif

typedef struct DMDisplayTimingInfoRec {
    UInt32 timingInfoVersion;
    UInt32 timingInfoAttributes;
    SInt32 timingInfoRelativeQuality;
    SInt32 timingInfoRelativeDefault;
    UInt32 timingInfoReserved[16];
} DMDisplayTimingInfoRec, *DMDisplayTimingInfoPtr;

typedef struct DMComponentListEntryRec {
    DisplayIDType itemID;
    Component itemComponent;
    ComponentDescription itemDescription;
    ResType itemClass;
    DMFidelityType itemFidelity;
    ResType itemSubClass;
    Point itemSort;
    UInt32 itemFlags;
    ResType itemReserved;
    UInt32 itemFuture1;
    UInt32 itemFuture2;
    UInt32 itemFuture3;
    UInt32 itemFuture4;
} DMComponentListEntryRec, *DMComponentListEntryPtr;

typedef struct AVLocationRec { UInt32 locationConstant; } AVLocationRec, *AVLocationPtr;

typedef struct DMDepthInfoRec {
    VDSwitchInfoPtr depthSwitchInfo;
    VPBlockPtr depthVPBlock;
    UInt32 depthFlags;
    UInt32 depthReserved1;
    UInt32 depthReserved2;
} DMDepthInfoRec, *DMDepthInfoPtr;

typedef struct DMDepthInfoBlockRec {
    UInt32 depthBlockCount;
    DMDepthInfoPtr depthVPBlock;
    UInt32 depthBlockFlags;
    UInt32 depthBlockReserved1;
    UInt32 depthBlockReserved2;
} DMDepthInfoBlockRec, *DMDepthInfoBlockPtr;

typedef struct DMDisplayModeListEntryRec {
    UInt32 displayModeFlags;
    VDSwitchInfoPtr displayModeSwitchInfo;
    VDResolutionInfoPtr displayModeResolutionInfo;
    VDTimingInfoPtr displayModeTimingInfo;
    DMDepthInfoBlockPtr displayModeDepthBlockInfo;
    UInt32 displayModeVersion;
    StringPtr displayModeName;
    DMDisplayTimingInfoPtr displayModeDisplayInfo;
} DMDisplayModeListEntryRec, *DMDisplayModeListEntryPtr;

typedef struct DependentNotifyRec {
    ResType notifyType;
    ResType notifyClass;
    DisplayIDType notifyPortID;
    ComponentInstance notifyComponent;
    UInt32 notifyVersion;
    UInt32 notifyFlags;
    UInt32 notifyReserved;
    UInt32 notifyFuture;
} DependentNotifyRec, *DependentNotifyPtr;

typedef struct DisplayListEntryRec {
    GDHandle displayListEntryGDevice;
    DisplayIDType displayListEntryDisplayID;
    UInt32 displayListEntryIncludeFlags;
    UInt32 displayListEntryReserved1;
    UInt32 displayListEntryReserved2;
    UInt32 displayListEntryReserved3;
    UInt32 displayListEntryReserved4;
    UInt32 displayListEntryReserved5;
} DisplayListEntryRec, *DisplayListEntryPtr;

typedef struct DMProfileListEntryRec {
    void *profileRef;
    Ptr profileReserved1;
    Ptr profileReserved2;
    Ptr profileReserved3;
} DMProfileListEntryRec, *DMProfileListEntryPtr;

/* MARK: Routines a program gives */

typedef void (*DMNotificationProcPtr)(void *theEvent);
typedef DMNotificationProcPtr DMNotificationUPP;
extern DMNotificationUPP NewDMNotificationUPP(DMNotificationProcPtr userRoutine);
extern void DisposeDMNotificationUPP(DMNotificationUPP userUPP);
extern void InvokeDMNotificationUPP(void *theEvent, DMNotificationUPP userUPP);

typedef void (*DMExtendedNotificationProcPtr)(void *userData, short theMessage, void *notifyData);
typedef DMExtendedNotificationProcPtr DMExtendedNotificationUPP;
extern DMExtendedNotificationUPP NewDMExtendedNotificationUPP(DMExtendedNotificationProcPtr userRoutine);
extern void DisposeDMExtendedNotificationUPP(DMExtendedNotificationUPP userUPP);
extern void InvokeDMExtendedNotificationUPP(void *userData, short theMessage, void *notifyData, DMExtendedNotificationUPP userUPP);

typedef void (*DMComponentListIteratorProcPtr)(void *userData, DMListIndexType itemIndex, DMComponentListEntryPtr componentInfo);
typedef DMComponentListIteratorProcPtr DMComponentListIteratorUPP;
extern DMComponentListIteratorUPP NewDMComponentListIteratorUPP(DMComponentListIteratorProcPtr userRoutine);
extern void DisposeDMComponentListIteratorUPP(DMComponentListIteratorUPP userUPP);
extern void InvokeDMComponentListIteratorUPP(void *userData, DMListIndexType itemIndex, DMComponentListEntryPtr componentInfo, DMComponentListIteratorUPP userUPP);

typedef void (*DMDisplayModeListIteratorProcPtr)(void *userData, DMListIndexType itemIndex, DMDisplayModeListEntryPtr displaymodeInfo);
typedef DMDisplayModeListIteratorProcPtr DMDisplayModeListIteratorUPP;
extern DMDisplayModeListIteratorUPP NewDMDisplayModeListIteratorUPP(DMDisplayModeListIteratorProcPtr userRoutine);
extern void DisposeDMDisplayModeListIteratorUPP(DMDisplayModeListIteratorUPP userUPP);
extern void InvokeDMDisplayModeListIteratorUPP(void *userData, DMListIndexType itemIndex, DMDisplayModeListEntryPtr displaymodeInfo, DMDisplayModeListIteratorUPP userUPP);

typedef void (*DMProfileListIteratorProcPtr)(void *userData, DMListIndexType itemIndex, DMProfileListEntryPtr profileInfo);
typedef DMProfileListIteratorProcPtr DMProfileListIteratorUPP;
extern DMProfileListIteratorUPP NewDMProfileListIteratorUPP(DMProfileListIteratorProcPtr userRoutine);
extern void DisposeDMProfileListIteratorUPP(DMProfileListIteratorUPP userUPP);
extern void InvokeDMProfileListIteratorUPP(void *userData, DMListIndexType itemIndex, DMProfileListEntryPtr profileInfo, DMProfileListIteratorUPP userUPP);

typedef void (*DMDisplayListIteratorProcPtr)(void *userData, DMListIndexType itemIndex, DisplayListEntryPtr displaymodeInfo);
typedef DMDisplayListIteratorProcPtr DMDisplayListIteratorUPP;
extern DMDisplayListIteratorUPP NewDMDisplayListIteratorUPP(DMDisplayListIteratorProcPtr userRoutine);
extern void DisposeDMDisplayListIteratorUPP(DMDisplayListIteratorUPP userUPP);
extern void InvokeDMDisplayListIteratorUPP(void *userData, DMListIndexType itemIndex, DisplayListEntryPtr displaymodeInfo, DMDisplayListIteratorUPP userUPP);

/* MARK: The displays */

extern GDHandle DMGetFirstScreenDevice(Boolean activeOnly);
extern GDHandle DMGetNextScreenDevice(GDHandle theDevice, Boolean activeOnly);
extern OSErr DMGetDisplayIDByGDevice(GDHandle displayDevice, DisplayIDType *displayID, Boolean failToMain);
extern OSErr DMGetGDeviceByDisplayID(DisplayIDType displayID, GDHandle *displayDevice, Boolean failToMain);
extern OSErr DMGetDeskRegion(RgnHandle *desktopRegion);
extern void DMDrawDesktopRect(Rect *globalRect);
extern void DMDrawDesktopRegion(RgnHandle globalRgn);

/* MARK: Changing them */

extern OSErr DMBeginConfigureDisplays(Handle *displayState);
extern OSErr DMEndConfigureDisplays(Handle displayState);
extern OSErr DMAddDisplay(GDHandle newDevice, short driver, UInt32 mode, UInt32 reserved, UInt32 displayID, Component displayComponent, Handle displayState);
extern OSErr DMNewDisplay(GDHandle *newDevice, short driverRefNum, UInt32 mode, UInt32 reserved, DisplayIDType displayID, Component displayComponent, Handle displayState);
extern OSErr DMRemoveDisplay(GDHandle removeDevice, Handle displayState);
extern OSErr DMDisposeDisplay(GDHandle disposeDevice, Handle displayState);
extern OSErr DMMoveDisplay(GDHandle moveDevice, short x, short y, Handle displayState);
extern OSErr DMEnableDisplay(GDHandle enableDevice, Handle displayState);
extern OSErr DMDisableDisplay(GDHandle disableDevice, Handle displayState);
extern OSErr DMSetMainDisplay(GDHandle newMainDevice, Handle displayState);
extern OSErr DMConfirmConfiguration(DMModalFilterUPP filterProc, UInt32 confirmFlags, UInt32 reserved, Handle displayState);
extern OSErr DMSaveScreenPrefs(UInt32 reserved1, UInt32 saveFlags, UInt32 reserved2);

/* MARK: Modes */

extern OSErr DMGetDisplayMode(GDHandle theDevice, VDSwitchInfoPtr switchInfo);
extern OSErr DMSetDisplayMode(GDHandle theDevice, UInt32 mode, UInt32 *depthMode, UInt32 reserved, Handle displayState);
extern OSErr DMCheckDisplayMode(GDHandle theDevice, UInt32 mode, UInt32 depthMode, UInt32 *switchFlags, UInt32 reserved, Boolean *modeOk);
extern OSErr DMNewDisplayModeList(DisplayIDType displayID, UInt32 modeListFlags, UInt32 reserved, DMListIndexType *thePanelCount, DMListType *thePanelList);
extern OSErr DMGetIndexedDisplayModeFromList(DMListType panelList, DMListIndexType itemIndex, UInt32 reserved, DMDisplayModeListIteratorUPP listIterator, void *userData);
extern OSErr DMDisposeList(DMListType panelList);

/* MARK: Mirroring */

extern OSErr DMQDIsMirroringCapable(Boolean *qdIsMirroringCapable);
extern OSErr DMCanMirrorNow(Boolean *canMirrorNow);
extern OSErr DMIsMirroringOn(Boolean *isMirroringOn);
extern OSErr DMMirrorDevices(GDHandle gD1, GDHandle gD2, Handle displayState);
extern OSErr DMUnmirrorDevice(GDHandle gDevice, Handle displayState);
extern OSErr DMGetNextMirroredDevice(GDHandle gDevice, GDHandle *mirroredDevice);
extern OSErr DMBlockMirroring(void);
extern OSErr DMUnblockMirroring(void);

/* MARK: Notification */

extern OSErr DMRegisterNotifyProc(DMNotificationUPP notificationProc, DMProcessInfoPtr whichPSN);
extern OSErr DMRemoveNotifyProc(DMNotificationUPP notificationProc, DMProcessInfoPtr whichPSN);
extern OSErr DMRegisterExtendedNotifyProc(DMExtendedNotificationUPP notifyProc, void *notifyUserData, unsigned short nofifyOnFlags, DMProcessInfoPtr whichPSN);
extern OSErr DMRemoveExtendedNotifyProc(DMExtendedNotificationUPP notifyProc, void *notifyUserData, DMProcessInfoPtr whichPSN, unsigned short removeFlags);
extern OSErr DMSendDependentNotification(ResType notifyType, ResType notifyClass, AVIDType displayID, ComponentInstance notifyComponent);

/* MARK: A display by its number */

extern OSErr DMGetNameByAVID(AVIDType theID, UInt32 nameFlags, Str255 name);
extern OSErr DMGetGraphicInfoByAVID(AVIDType theID, PicHandle *theAVPcit, Handle *theAVIconSuite, AVLocationRec *theAVLocation);
extern OSErr DMGetAVPowerState(AVIDType theID, AVPowerStatePtr getPowerState, UInt32 reserved1);
extern OSErr DMSetAVPowerState(AVIDType theID, AVPowerStatePtr setPowerState, UInt32 powerFlags, Handle displayState);
extern OSErr DMGetDeviceAVIDByPortAVID(AVIDType portAVID, AVIDType *deviceAVID);
extern OSErr DMGetEnableByAVID(AVIDType theAVID, Boolean *isAVIDEnabledNow, Boolean *canChangeEnableNow);
extern OSErr DMSetEnableByAVID(AVIDType theAVID, Boolean doEnable, Handle displayState);

/* MARK: Display components */

extern OSErr DMSetDisplayComponent(GDHandle theDevice, Component displayComponent);
extern OSErr DMGetDisplayComponent(GDHandle theDevice, Component *displayComponent);
extern OSErr DMResolveDisplayComponents(void);
extern OSErr DMDisposeAVComponent(Component theAVComponent);
extern OSErr DMNewAVPanelList(DisplayIDType displayID, ResType panelType, DMFidelityType minimumFidelity, UInt32 panelListFlags, UInt32 reserved, DMListIndexType *thePanelCount, DMListType *thePanelList);
extern OSErr DMNewAVEngineList(DisplayIDType displayID, ResType engineType, DMFidelityType minimumFidelity, UInt32 engineListFlags, UInt32 reserved, DMListIndexType *engineCount, DMListType *engineList);
extern OSErr DMNewAVDeviceList(ResType deviceType, UInt32 deviceListFlags, UInt32 reserved, DMListIndexType *deviceCount, DMListType *deviceList);
extern OSErr DMNewAVPortListByPortType(ResType subType, UInt32 portListFlags, UInt32 reserved, DMListIndexType *devicePortCount, DMListType *theDevicePortList);
extern OSErr DMNewAVPortListByDeviceAVID(AVIDType theID, DMFidelityType minimumFidelity, UInt32 portListFlags, UInt32 reserved, DMListIndexType *devicePortCount, DMListType *theDevicePortList);
extern OSErr DMGetIndexedComponentFromList(DMListType panelList, DMListIndexType itemIndex, UInt32 reserved, DMComponentListIteratorUPP listIterator, void *userData);
extern OSErr DMNewAVIDByPortComponent(Component thePortComponent, ResType portKind, UInt32 reserved, AVIDType *newID);
extern OSErr DMNewAVIDByDeviceComponent(Component theDeviceComponent, ResType portKind, UInt32 reserved, DisplayIDType *newID);
extern OSErr DMGetPortComponentByAVID(DisplayIDType thePortID, Component *thePortComponent, ComponentDescription *theDesciption, ResType *thePortKind);
extern OSErr DMGetDeviceComponentByAVID(AVIDType theDeviceID, Component *theDeviceComponent, ComponentDescription *theDesciption, ResType *theDeviceKind);

#pragma pack(pop)

#ifdef __cplusplus
}
#endif

#endif
