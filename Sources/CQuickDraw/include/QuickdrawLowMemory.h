/*
 * QuickDraw's low-memory globals, the cursors registered by name, and the
 * custom transfer procedure, written by hand from Apple's documentation.
 * QuickdrawCarbon.h includes it.
 */
#ifndef QUICKDRAWLOWMEMORY_H
#define QUICKDRAWLOWMEMORY_H

#include "Quickdraw.h"

#ifdef __cplusplus
extern "C" {
#endif

#pragma pack(push, 2)

/* MARK: Low memory */

extern SInt16 LMGetScrVRes(void);
extern void LMSetScrVRes(SInt16 value);
extern SInt16 LMGetScrHRes(void);
extern void LMSetScrHRes(SInt16 value);
extern GDHandle LMGetMainDevice(void);
extern void LMSetMainDevice(GDHandle value);
extern GDHandle LMGetDeviceList(void);
extern void LMSetDeviceList(GDHandle value);
extern GDHandle LMGetTheGDevice(void);
extern void LMSetTheGDevice(GDHandle value);
extern Handle LMGetQDColors(void);
extern void LMSetQDColors(Handle value);
extern UInt8 LMGetHiliteMode(void);
extern void LMSetHiliteMode(UInt8 value);
extern void LMGetHiliteRGB(RGBColor *hiliteRGBValue);
extern void LMSetHiliteRGB(const RGBColor *hiliteRGBValue);
extern Handle LMGetWidthListHand(void);
extern void LMSetWidthListHand(Handle value);
extern Ptr LMGetWidthPtr(void);
extern void LMSetWidthPtr(Ptr value);
extern Handle LMGetWidthTabHandle(void);
extern void LMSetWidthTabHandle(Handle value);
extern SInt32 LMGetLastSPExtra(void);
extern void LMSetLastSPExtra(SInt32 value);
extern Handle LMGetLastFOND(void);
extern void LMSetLastFOND(Handle value);
extern UInt8 LMGetFractEnable(void);
extern void LMSetFractEnable(UInt8 value);
extern Boolean LMGetCursorNew(void);
extern void LMSetCursorNew(Boolean value);

/* MARK: Custom transfer */

enum {
    customXFer = 54,
    kXFer1PixelAtATime = 0x00000001,
    kXFerConvertPixelToRGB32 = 0x00000002
};

/* A run of pixels a custom transfer procedure is to combine. */
typedef struct CustomXFerRec {
    UInt32 version;
    void *srcPixels;
    void *destPixels;
    void *resultPixels;
    UInt32 refCon;
    UInt32 pixelSize;
    UInt32 pixelCount;
    Point firstPixelHV;
    Rect destBounds;
} CustomXFerRec, *CustomXFerRecPtr;

typedef void (*CustomXFerProcPtr)(CustomXFerRecPtr info);

extern OSErr GetPortCustomXFerProc(CGrafPtr port, CustomXFerProcPtr *proc, UInt32 *flags, UInt32 *refCon);
extern OSErr SetPortCustomXFerProc(CGrafPtr port, CustomXFerProcPtr proc, UInt32 flags, UInt32 refCon);

/* MARK: Displays */

extern CGrafPtr CreateNewPortForCGDisplayID(UInt32 inCGDisplayID);
extern UInt32 QDGetCGDirectDisplayID(GDHandle inGDevice);

/* MARK: Cursors by name */

enum {
    kQDXArrowCursor = 0,
    kQDXIBeamCursor = 1,
    kQDXIBeamXORCursor = 2,
    kQDXAliasCursor = 3,
    kQDXCopyCursor = 4,
    kQDXMoveCursor = 5,
    kQDXNumberOfSystemCursors = 6
};
typedef UInt32 QDXSystemCursorID;

extern Boolean QDIsNamedPixMapCursorRegistered(const char name[128]);
extern OSStatus QDRegisterNamedPixMapCursor(PixMapHandle crsrData, PixMapHandle crsrMask, Point hotSpot, const char name[128]);
extern OSStatus QDUnregisterNamedPixMapCursor(const char name[128]);
extern OSStatus QDUnregisterNamedPixMapCursur(const char name[128]);
extern OSStatus QDSetNamedPixMapCursor(const char name[128]);
extern const char *QDGetCursorNameForSystemCursor(QDXSystemCursorID cursorID);
extern OSStatus QDGetCursorData(Boolean contextCursor, PixMapHandle *crsrData, Point *hotSpot);
extern OSStatus QDSetCursorScale(float scale);
extern OSStatus QDGetCursorScale(float *outScale);
extern void QDDisplayWaitCursor(Boolean forceWaitCursor);

/* Components.h has these where a program includes it first. */
#ifndef __COMPONENTS__
typedef struct ComponentRecord *Component;
typedef struct ComponentInstanceRecord *ComponentInstance;
#endif

extern OSErr OpenCursorComponent(Component c, ComponentInstance *ci);
extern OSErr CloseCursorComponent(ComponentInstance ci);
extern OSErr SetCursorComponent(ComponentInstance ci);
extern OSErr CursorComponentChanged(ComponentInstance ci);
extern OSErr CursorComponentSetData(ComponentInstance ci, long data);

#pragma pack(pop)

#ifdef __cplusplus
}
#endif

#endif
