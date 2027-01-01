/* The part of QuickDraw's API that Carbon added, and what Multiversal
 * Interfaces leaves out: a port and QuickDraw's globals read and set through
 * calls, since Carbon's are opaque; a port's coordinates; routine descriptors;
 * and the calls that lay out a line of text. Quickdraw.h includes it.
 *
 * Written by hand for Graphite, with the names and types programs use.
 */

#ifndef GRAPHITE_QUICKDRAWCARBON_H
#define GRAPHITE_QUICKDRAWCARBON_H

#include "Quickdraw.h"

#ifdef __cplusplus
extern "C" {
#endif

#ifndef __APPLE__
typedef SInt32 OSStatus;
/* A Style, as it is passed. */
typedef short StyleParameter;
#endif

/* MARK: QuickDraw's globals */

extern long GetQDGlobalsRandomSeed(void);
extern void SetQDGlobalsRandomSeed(long randomSeed);
extern Cursor *GetQDGlobalsArrow(Cursor *arrow);
extern void SetQDGlobalsArrow(const Cursor *arrow);
extern Pattern *GetQDGlobalsDarkGray(Pattern *dkGray);
extern Pattern *GetQDGlobalsLightGray(Pattern *ltGray);
extern Pattern *GetQDGlobalsGray(Pattern *gray);
extern Pattern *GetQDGlobalsBlack(Pattern *black);
extern Pattern *GetQDGlobalsWhite(Pattern *white);
extern CGrafPtr GetQDGlobalsThePort(void);
extern void SetQDError(OSErr err);

/* MARK: Ports */

extern CGrafPtr CreateNewPort(void);
extern void DisposePort(CGrafPtr port);
extern Boolean IsValidPort(CGrafPtr port);
extern Boolean QDSwapPort(CGrafPtr inNewPort, CGrafPtr *outOldPort);

extern PixMapHandle GetPortPixMap(CGrafPtr port);
extern RgnHandle GetPortClipRegion(CGrafPtr port, RgnHandle clipRgn);
extern RGBColor *GetPortForeColor(CGrafPtr port, RGBColor *foreColor);
extern RGBColor *GetPortBackColor(CGrafPtr port, RGBColor *backColor);
extern RGBColor *GetPortOpColor(CGrafPtr port, RGBColor *opColor);
extern RGBColor *GetPortHiliteColor(CGrafPtr port, RGBColor *hiliteColor);
extern CQDProcsPtr GetPortGrafProcs(CGrafPtr port);
extern short GetPortTextMode(CGrafPtr port);
extern short GetPortChExtra(CGrafPtr port);
extern short GetPortFracHPenLocation(CGrafPtr port);
extern Fixed GetPortSpExtra(CGrafPtr port);
extern short GetPortPenVisibility(CGrafPtr port);
extern Point *GetPortPenSize(CGrafPtr port, Point *penSize);
extern SInt32 GetPortPenMode(CGrafPtr port);
extern Point *GetPortPenLocation(CGrafPtr port, Point *penLocation);
extern PixPatHandle GetPortBackPixPat(CGrafPtr port, PixPatHandle backPattern);
extern PixPatHandle GetPortPenPixPat(CGrafPtr port, PixPatHandle penPattern);
extern PixPatHandle GetPortFillPixPat(CGrafPtr port, PixPatHandle fillPattern);

extern void SetPortBounds(CGrafPtr port, const Rect *rect);
extern void SetPortVisibleRegion(CGrafPtr port, RgnHandle visRgn);
extern void SetPortClipRegion(CGrafPtr port, RgnHandle clipRgn);
extern void SetPortOpColor(CGrafPtr port, const RGBColor *opColor);
extern void SetPortGrafProcs(CGrafPtr port, CQDProcsPtr procs);
extern void SetPortTextFont(CGrafPtr port, short txFont);
extern void SetPortTextSize(CGrafPtr port, short txSize);
extern void SetPortTextFace(CGrafPtr port, StyleParameter face);
extern void SetPortTextMode(CGrafPtr port, short mode);
extern void SetPortPenSize(CGrafPtr port, Point penSize);
extern void SetPortPenMode(CGrafPtr port, SInt32 penMode);
extern void SetPortFracHPenLocation(CGrafPtr port, short pnLocHFrac);
extern void SetPortBackPixPat(CGrafPtr port, PixPatHandle backPattern);
extern void SetPortPenPixPat(CGrafPtr port, PixPatHandle penPattern);
extern void SetPortFillPixPat(CGrafPtr port, PixPatHandle fillPattern);

extern Boolean IsPortColor(CGrafPtr port);
extern Boolean IsPortOffscreen(CGrafPtr port);
extern Boolean IsPortRegionBeingDefined(CGrafPtr port);
extern Boolean IsPortPictureBeingDefined(CGrafPtr port);
extern Boolean IsPortPolyBeingDefined(CGrafPtr port);
extern Boolean IsPortVisibleRegionEmpty(CGrafPtr port);
extern Boolean IsPortClipRegionEmpty(CGrafPtr port);
extern void SectRegionWithPortClipRegion(CGrafPtr port, RgnHandle ioRegion);
extern void SectRegionWithPortVisibleRegion(CGrafPtr port, RgnHandle ioRegion);

/* These take what the port is recording out of it, and put it back. */
extern Handle SwapPortPicSaveHandle(CGrafPtr port, Handle inPicSaveHdl);
extern Handle SwapPortPolySaveHandle(CGrafPtr port, Handle inPolySaveHdl);
extern Handle SwapPortRegionSaveHandle(CGrafPtr port, Handle inRegionSaveHdl);

/* MARK: A port's pixels */

extern OSErr LockPortBits(GrafPtr port);
extern OSErr UnlockPortBits(GrafPtr port);
extern Boolean QDIsPortBuffered(CGrafPtr port);
extern Boolean QDIsPortBufferDirty(CGrafPtr port);
extern OSStatus QDGetDirtyRegion(CGrafPtr port, RgnHandle rgn);
extern OSStatus QDSetDirtyRegion(CGrafPtr port, RgnHandle rgn);
extern OSStatus QDAddRectToDirtyRegion(CGrafPtr inPort, const Rect *inBounds);
extern OSStatus QDAddRegionToDirtyRegion(CGrafPtr inPort, RgnHandle inRegion);

typedef struct OpaqueQDRegionBitsRef *QDRegionBitsRef;
extern QDRegionBitsRef QDSaveRegionBits(RgnHandle region);
extern OSStatus QDRestoreRegionBits(RgnHandle region, QDRegionBitsRef regionBits);
extern OSStatus QDDisposeRegionBits(QDRegionBitsRef regionBits);

extern Rect *GetPixBounds(PixMapHandle pixMap, Rect *bounds);
extern short GetPixDepth(PixMapHandle pixMap);
extern SInt32 GetPixRowBytes(PixMapHandle pm);
extern QDErr NewGWorldFromPtr(GWorldPtr *offscreenGWorld, UInt32 PixelFormat, const Rect *boundsRect, CTabHandle cTable,
                              GDHandle aGDevice, GWorldFlags flags, Ptr newBuffer, SInt32 rowBytes);

/* MARK: Coordinates and angles */

extern Point *QDLocalToGlobalPoint(CGrafPtr port, Point *point);
extern Point *QDGlobalToLocalPoint(CGrafPtr port, Point *point);
extern Rect *QDLocalToGlobalRect(CGrafPtr port, Rect *bounds);
extern Rect *QDGlobalToLocalRect(CGrafPtr port, Rect *bounds);
extern RgnHandle QDLocalToGlobalRegion(CGrafPtr port, RgnHandle region);
extern RgnHandle QDGlobalToLocalRegion(CGrafPtr port, RgnHandle region);
extern long DeltaPoint(Point ptA, Point ptB);
extern long deltapoint(Point *ptA, Point *ptB);
extern Fixed SlopeFromAngle(short angle);
extern short AngleFromSlope(Fixed slope);
extern void QDSetPatternOrigin(Point origin);
extern void QDGetPatternOrigin(Point *origin);

/* MARK: Routines a program gives
 *
 * A UPP is the routine's address. */

typedef void (*QDTextProcPtr)(short byteCount, const void *textBuf, Point numer, Point denom);
typedef void (*QDLineProcPtr)(Point newPt);
typedef void (*QDRectProcPtr)(GrafVerb verb, const Rect *r);
typedef void (*QDRRectProcPtr)(GrafVerb verb, const Rect *r, short ovalWidth, short ovalHeight);
typedef void (*QDOvalProcPtr)(GrafVerb verb, const Rect *r);
typedef void (*QDArcProcPtr)(GrafVerb verb, const Rect *r, short startAngle, short arcAngle);
typedef void (*QDPolyProcPtr)(GrafVerb verb, PolyHandle poly);
typedef void (*QDRgnProcPtr)(GrafVerb verb, RgnHandle rgn);
typedef void (*QDBitsProcPtr)(const BitMap *srcBits, const Rect *srcRect, const Rect *dstRect, short mode, RgnHandle maskRgn);
typedef void (*QDCommentProcPtr)(short kind, short dataSize, Handle dataHandle);
typedef short (*QDTxMeasProcPtr)(short byteCount, const void *textAddr, Point *numer, Point *denom, FontInfo *info);
typedef QDTexMeasUPP QDTxMeasUPP;
typedef void (*QDGetPicProcPtr)(void *dataPtr, short byteCount);
typedef void (*QDPutPicProcPtr)(const void *dataPtr, short byteCount);
typedef void (*QDOpcodeProcPtr)(const Rect *fromRect, const Rect *toRect, UInt16 opcode, SInt16 version);
typedef QDOpcodeProcPtr QDOpcodeUPP;
typedef Boolean (*ColorSearchProcPtr)(RGBColor *rgb, LONGINT *position);
typedef ProcPtr ColorSearchUPP;
typedef Boolean (*ColorComplementProcPtr)(RGBColor *rgb);
typedef ProcPtr ColorComplementUPP;
typedef void (*DeviceLoopDrawingProcPtr)(short depth, short deviceFlags, GDHandle targetDevice, LONGINT userData);
typedef OSStatus (*RegionToRectsProcPtr)(UInt16 message, RgnHandle rgn, const Rect *rect, void *refCon);
typedef RegionToRectsProcPtr RegionToRectsUPP;
typedef Boolean (*StyleRunDirectionProcPtr)(short styleRunIndex, void *dirParam);
typedef StyleRunDirectionProcPtr StyleRunDirectionUPP;
typedef OSErr (*InitPickMethodProcPtr)(SInt16 colorsRequested, UInt32 *dataRef, SInt16 *colorBankType);
typedef InitPickMethodProcPtr InitPickMethodUPP;
typedef OSErr (*RecordColorsProcPtr)(UInt32 dataRef, RGBColor *colorsArray, SInt32 colorCount, SInt32 *uniqueColors);
typedef RecordColorsProcPtr RecordColorsUPP;
typedef OSErr (*CalcColorTableProcPtr)(UInt32 dataRef, SInt16 colorsRequested, void *colorBankPtr, ColorSpec *resultPtr);
typedef CalcColorTableProcPtr CalcColorTableUPP;
typedef OSErr (*DisposeColorPickMethodProcPtr)(UInt32 dataRef);
typedef DisposeColorPickMethodProcPtr DisposeColorPickMethodUPP;

extern QDTextUPP NewQDTextUPP(QDTextProcPtr userRoutine);
extern void DisposeQDTextUPP(QDTextUPP userUPP);
extern void InvokeQDTextUPP(short byteCount, const void *textBuf, Point numer, Point denom, QDTextUPP userUPP);

extern QDLineUPP NewQDLineUPP(QDLineProcPtr userRoutine);
extern void DisposeQDLineUPP(QDLineUPP userUPP);
extern void InvokeQDLineUPP(Point newPt, QDLineUPP userUPP);

extern QDRectUPP NewQDRectUPP(QDRectProcPtr userRoutine);
extern void DisposeQDRectUPP(QDRectUPP userUPP);
extern void InvokeQDRectUPP(GrafVerb verb, const Rect *r, QDRectUPP userUPP);

extern QDRRectUPP NewQDRRectUPP(QDRRectProcPtr userRoutine);
extern void DisposeQDRRectUPP(QDRRectUPP userUPP);
extern void InvokeQDRRectUPP(GrafVerb verb, const Rect *r, short ovalWidth, short ovalHeight, QDRRectUPP userUPP);

extern QDOvalUPP NewQDOvalUPP(QDOvalProcPtr userRoutine);
extern void DisposeQDOvalUPP(QDOvalUPP userUPP);
extern void InvokeQDOvalUPP(GrafVerb verb, const Rect *r, QDOvalUPP userUPP);

extern QDArcUPP NewQDArcUPP(QDArcProcPtr userRoutine);
extern void DisposeQDArcUPP(QDArcUPP userUPP);
extern void InvokeQDArcUPP(GrafVerb verb, const Rect *r, short startAngle, short arcAngle, QDArcUPP userUPP);

extern QDPolyUPP NewQDPolyUPP(QDPolyProcPtr userRoutine);
extern void DisposeQDPolyUPP(QDPolyUPP userUPP);
extern void InvokeQDPolyUPP(GrafVerb verb, PolyHandle poly, QDPolyUPP userUPP);

extern QDRgnUPP NewQDRgnUPP(QDRgnProcPtr userRoutine);
extern void DisposeQDRgnUPP(QDRgnUPP userUPP);
extern void InvokeQDRgnUPP(GrafVerb verb, RgnHandle rgn, QDRgnUPP userUPP);

extern QDBitsUPP NewQDBitsUPP(QDBitsProcPtr userRoutine);
extern void DisposeQDBitsUPP(QDBitsUPP userUPP);
extern void InvokeQDBitsUPP(const BitMap *srcBits, const Rect *srcRect, const Rect *dstRect, short mode, RgnHandle maskRgn, QDBitsUPP userUPP);

extern QDCommentUPP NewQDCommentUPP(QDCommentProcPtr userRoutine);
extern void DisposeQDCommentUPP(QDCommentUPP userUPP);
extern void InvokeQDCommentUPP(short kind, short dataSize, Handle dataHandle, QDCommentUPP userUPP);

extern QDTxMeasUPP NewQDTxMeasUPP(QDTxMeasProcPtr userRoutine);
extern void DisposeQDTxMeasUPP(QDTxMeasUPP userUPP);
extern short InvokeQDTxMeasUPP(short byteCount, const void *textAddr, Point *numer, Point *denom, FontInfo *info, QDTxMeasUPP userUPP);

extern QDGetPicUPP NewQDGetPicUPP(QDGetPicProcPtr userRoutine);
extern void DisposeQDGetPicUPP(QDGetPicUPP userUPP);
extern void InvokeQDGetPicUPP(void *dataPtr, short byteCount, QDGetPicUPP userUPP);

extern QDPutPicUPP NewQDPutPicUPP(QDPutPicProcPtr userRoutine);
extern void DisposeQDPutPicUPP(QDPutPicUPP userUPP);
extern void InvokeQDPutPicUPP(const void *dataPtr, short byteCount, QDPutPicUPP userUPP);

extern QDOpcodeUPP NewQDOpcodeUPP(QDOpcodeProcPtr userRoutine);
extern void DisposeQDOpcodeUPP(QDOpcodeUPP userUPP);
extern void InvokeQDOpcodeUPP(const Rect *fromRect, const Rect *toRect, UInt16 opcode, SInt16 version, QDOpcodeUPP userUPP);

extern ColorSearchUPP NewColorSearchUPP(ColorSearchProcPtr userRoutine);
extern void DisposeColorSearchUPP(ColorSearchUPP userUPP);
extern Boolean InvokeColorSearchUPP(RGBColor *rgb, LONGINT *position, ColorSearchUPP userUPP);

extern ColorComplementUPP NewColorComplementUPP(ColorComplementProcPtr userRoutine);
extern void DisposeColorComplementUPP(ColorComplementUPP userUPP);
extern Boolean InvokeColorComplementUPP(RGBColor *rgb, ColorComplementUPP userUPP);

extern DeviceLoopDrawingUPP NewDeviceLoopDrawingUPP(DeviceLoopDrawingProcPtr userRoutine);
extern void DisposeDeviceLoopDrawingUPP(DeviceLoopDrawingUPP userUPP);
extern void InvokeDeviceLoopDrawingUPP(short depth, short deviceFlags, GDHandle targetDevice, LONGINT userData, DeviceLoopDrawingUPP userUPP);

extern RegionToRectsUPP NewRegionToRectsUPP(RegionToRectsProcPtr userRoutine);
extern void DisposeRegionToRectsUPP(RegionToRectsUPP userUPP);
extern OSStatus InvokeRegionToRectsUPP(UInt16 message, RgnHandle rgn, const Rect *rect, void *refCon, RegionToRectsUPP userUPP);

extern StyleRunDirectionUPP NewStyleRunDirectionUPP(StyleRunDirectionProcPtr userRoutine);
extern void DisposeStyleRunDirectionUPP(StyleRunDirectionUPP userUPP);
extern Boolean InvokeStyleRunDirectionUPP(short styleRunIndex, void *dirParam, StyleRunDirectionUPP userUPP);

extern InitPickMethodUPP NewInitPickMethodUPP(InitPickMethodProcPtr userRoutine);
extern void DisposeInitPickMethodUPP(InitPickMethodUPP userUPP);
extern OSErr InvokeInitPickMethodUPP(SInt16 colorsRequested, UInt32 *dataRef, SInt16 *colorBankType, InitPickMethodUPP userUPP);

extern RecordColorsUPP NewRecordColorsUPP(RecordColorsProcPtr userRoutine);
extern void DisposeRecordColorsUPP(RecordColorsUPP userUPP);
extern OSErr InvokeRecordColorsUPP(UInt32 dataRef, RGBColor *colorsArray, SInt32 colorCount, SInt32 *uniqueColors, RecordColorsUPP userUPP);

extern CalcColorTableUPP NewCalcColorTableUPP(CalcColorTableProcPtr userRoutine);
extern void DisposeCalcColorTableUPP(CalcColorTableUPP userUPP);
extern OSErr InvokeCalcColorTableUPP(UInt32 dataRef, SInt16 colorsRequested, void *colorBankPtr, ColorSpec *resultPtr, CalcColorTableUPP userUPP);

extern DisposeColorPickMethodUPP NewDisposeColorPickMethodUPP(DisposeColorPickMethodProcPtr userRoutine);
extern void DisposeDisposeColorPickMethodUPP(DisposeColorPickMethodUPP userUPP);
extern OSErr InvokeDisposeColorPickMethodUPP(UInt32 dataRef, DisposeColorPickMethodUPP userUPP);

/* MARK: Regions */

enum {
    kQDRegionToRectsMsgInit = 1,
    kQDRegionToRectsMsgParse = 2,
    kQDRegionToRectsMsgTerminate = 3
};

typedef SInt32 QDRegionParseDirection;
enum {
    kQDParseRegionFromTop = 1,
    kQDParseRegionFromBottom = 2,
    kQDParseRegionFromLeft = 4,
    kQDParseRegionFromRight = 8,
    kQDParseRegionFromTopLeft = 5,
    kQDParseRegionFromBottomRight = 10
};

extern Boolean IsValidRgnHandle(RgnHandle rgn);
extern Boolean IsRegionRectangular(RgnHandle region);
extern OSStatus QDRegionToRects(RgnHandle rgn, QDRegionParseDirection dir, RegionToRectsUPP proc, void *userData);

/* MARK: Text */

typedef short JustStyleCode;
enum {
    onlyStyleRun = 0,
    leftStyleRun = 1,
    rightStyleRun = 2,
    middleStyleRun = 3,
    smOnlyStyleRun = 0,
    smLeftStyleRun = 1,
    smRightStyleRun = 2,
    smMiddleStyleRun = 3
};

typedef short TruncCode;
enum {
    truncEnd = 0,
    truncMiddle = 0x4000,
    smTruncEnd = 0,
    smTruncMiddle = 0x4000,
    notTruncated = 0,
    truncated = 1,
    truncErr = -1,
    smNotTruncated = 0,
    smTruncated = 1,
    smTruncErr = -1
};

typedef SInt8 StyledLineBreakCode;
enum {
    smBreakWord = 0,
    smBreakChar = 1,
    smBreakOverflow = 2
};

typedef short FormatOrder[1];
typedef FormatOrder *FormatOrderPtr;
typedef struct OffPair {
    short offFirst;
    short offSecond;
} OffPair;
typedef OffPair OffsetTable[3];

enum {
    kQDUseDefaultTextRendering = 0,
    kQDUseTrueTypeScalerGlyphs = 1,
    kQDUseCGTextRendering = 2,
    kQDUseCGTextMetrics = 4,
    kQDSupportedFlags = 7,
    kQDDontChangeFlags = -1
};

extern short PixelToChar(Ptr textBuf, long textLength, Fixed slop, Fixed pixelWidth, Boolean *leadingEdge, Fixed *widthRemaining,
                         JustStyleCode styleRunPosition, Point numer, Point denom);
extern short CharToPixel(Ptr textBuf, long textLength, Fixed slop, long offset, short direction, JustStyleCode styleRunPosition,
                         Point numer, Point denom);
extern void DrawJustified(Ptr textPtr, long textLength, Fixed slop, JustStyleCode styleRunPosition, Point numer, Point denom);
extern void MeasureJustified(Ptr textPtr, long textLength, Fixed slop, Ptr charLocs, JustStyleCode styleRunPosition, Point numer,
                             Point denom);
extern Fixed PortionLine(Ptr textPtr, long textLen, JustStyleCode styleRunPosition, Point numer, Point denom);
extern void HiliteText(Ptr textPtr, short textLength, short firstOffset, short secondOffset, OffsetTable offsets);
extern long VisibleLength(Ptr textPtr, long textLength);
extern void GetFormatOrder(FormatOrderPtr ordering, short firstFormat, short lastFormat, Boolean lineRight,
                           StyleRunDirectionUPP rlDirProc, Ptr dirParam);
extern StyledLineBreakCode StyledLineBreak(Ptr textPtr, SInt32 textLen, SInt32 textStart, SInt32 textEnd, SInt32 flags,
                                           Fixed *textWidth, SInt32 *textOffset);
extern short TruncString(short width, Str255 theString, TruncCode truncWhere);
extern short TruncText(short width, Ptr textPtr, short *length, TruncCode truncWhere);
extern void stdtext(short count, const void *textAddr, const Point *numer, const Point *denom);
extern void QDTextBounds(short byteCount, const void *textAddr, Rect *bounds);
extern UInt32 SwapQDTextFlags(UInt32 newFlags);
extern UInt32 QDSwapTextFlags(UInt32 newFlags);
extern UInt32 QDSwapPortTextFlags(CGrafPtr port, UInt32 newFlags);
extern OSStatus SetAntiAliasedTextEnabled(Boolean iEnable, SInt16 iMinFontSize);
extern Boolean IsAntiAliasedTextEnabled(SInt16 *oMinFontSize);

/* MARK: Pictures, resources and bytes */

extern Rect *QDGetPictureBounds(PicHandle picH, Rect *outRect);
extern void StdOpcode(const Rect *fromRect, const Rect *toRect, UInt16 opcode, SInt16 version);
extern PicHandle GetPicture(short pictureID);
extern Pattern **GetPattern(short patternID);
extern void GetIndPattern(Pattern *thePat, short patternListID, short index);
extern CursHandle GetCursor(short cursorID);
extern void PackBits(Ptr *srcPtr, Ptr *dstPtr, short srcBytes);
extern void UnpackBits(Ptr *srcPtr, Ptr *dstPtr, short dstBytes);

/* MARK: The names Carbon gave the calls Windows has too */

#define MacSetPort SetPort
#define MacGetCursor GetCursor
#define MacSetCursor SetCursor
#define MacShowCursor ShowCursor
#define MacLineTo LineTo
#define MacSetRect SetRect
#define MacOffsetRect OffsetRect
#define MacInsetRect InsetRect
#define MacUnionRect UnionRect
#define MacEqualRect EqualRect
#define MacFrameRect FrameRect
#define MacInvertRect InvertRect
#define MacFillRect FillRect
#define MacCopyRgn CopyRgn
#define MacSetRectRgn SetRectRgn
#define MacOffsetRgn OffsetRgn
#define MacUnionRgn UnionRgn
#define MacXorRgn XorRgn
#define MacEqualRgn EqualRgn
#define MacFrameRgn FrameRgn
#define MacPaintRgn PaintRgn
#define MacInvertRgn InvertRgn
#define MacFillRgn FillRgn
#define MacGetPixel GetPixel
#define MacPtInRect PtInRect
#define MacDrawText DrawText
#define MacAnimatePalette AnimatePalette
#define MacResizePalette ResizePalette

#ifdef __cplusplus
}
#endif

#include "QuickdrawFonts.h"
#include "QuickdrawLowMemory.h"
#include "QuickdrawDisplays.h"
#include "QuickdrawATSUI.h"
#include "QuickdrawFontSync.h"
#include "QuickdrawColorSync.h"

#endif
