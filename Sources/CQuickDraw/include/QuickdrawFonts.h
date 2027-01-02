/* The Font Manager: fonts by name and number, what QuickDraw asks of it, and
 * the calls Carbon added, which list the fonts installed and read them.
 * QuickdrawCarbon.h includes it.
 *
 * Written by hand for Graphite, with the names and types programs use.
 */

#ifndef GRAPHITE_QUICKDRAWFONTS_H
#define GRAPHITE_QUICKDRAWFONTS_H

#include "Quickdraw.h"

#ifdef __cplusplus
extern "C" {
#endif

#if !defined(__APPLE__) && __SIZEOF_POINTER__ == 4
#pragma pack(push, 2)
#endif

/* MARK: What QuickDraw asks */

/* A request for a font, and what it takes to draw it. */
typedef struct FMInput {
    short family;
    short size;
    UInt8 face;
    UInt8 needBits;
    short device;
    Point numer;
    Point denom;
} FMInput;

typedef struct FMOutput {
    short errNum;
    Handle fontHandle;
    UInt8 boldPixels;
    UInt8 italicPixels;
    UInt8 ulOffset;
    UInt8 ulShadow;
    UInt8 ulThick;
    UInt8 shadowPixels;
    SInt8 extra;
    UInt8 ascent;
    UInt8 descent;
    UInt8 widMax;
    SInt8 leading;
    SInt8 curStyle;
    Point numer;
    Point denom;
} FMOutput;
typedef FMOutput *FMOutPtr;

/* A font's measures in Fixed, and its width table. */
typedef struct FMetricRec {
    Fixed ascent;
    Fixed descent;
    Fixed leading;
    Fixed widMax;
    Handle wTabHandle;
} FMetricRec;

/* The width of each of a font's characters, and what was asked for. */
typedef struct WidthTable {
    Fixed tabData[256];
    Handle tabFont;
    long sExtra;
    long style;
    short fID;
    short fSize;
    short face;
    short device;
    Point inNumer;
    Point inDenom;
    short aFID;
    Handle fHand;
    UInt8 usedFam;
    UInt8 aFace;
    short vOutput;
    short hOutput;
    short vFactor;
    short hFactor;
    short aSize;
    short tabSize;
} WidthTable;

extern void GetFontName(short familyID, Str255 name);
extern void GetFNum(ConstStr255Param name, short *familyID);
extern Boolean RealFont(short fontNum, short size);
extern FMOutPtr FMSwapFont(const FMInput *inRec);
extern void FontMetrics(FMetricRec *theMetrics);
extern Boolean IsOutline(Point numer, Point denom);
extern OSErr OutlineMetrics(short byteCount, const void *textPtr, Point numer, Point denom, short *yMax, short *yMin,
                            Fixed *awArray, Fixed *lsbArray, Rect *boundsArray);
extern OSErr FetchFontInfo(SInt16 fontID, SInt16 fontSize, SInt16 fontStyle, FontInfo *info);
extern void SetFScaleDisable(Boolean fscaleDisable);
extern void SetFractEnable(Boolean fractEnable);
extern void SetOutlinePreferred(Boolean outlinePreferred);
extern Boolean GetOutlinePreferred(void);
extern void SetPreserveGlyph(Boolean preserveGlyph);
extern Boolean GetPreserveGlyph(void);
extern short GetDefFontSize(void);
extern short GetSysFont(void);
extern short GetAppFont(void);

/* MARK: The fonts installed */

/* ATSTypes.h has these where a program includes it first. */
#ifndef __ATSTYPES__
/* A QuickDraw font number, and the style and size of a font in a family. */
typedef SInt16 FMFontFamily;
typedef SInt16 FMFontStyle;
typedef SInt16 FMFontSize;
/* One font: a face of a font file. 0 is none. */
typedef UInt32 FMFont;
/* A count that changes when the fonts installed do. */
typedef UInt32 FMGeneration;

typedef struct FMFontFamilyIterator { UInt32 reserved[16]; } FMFontFamilyIterator;
typedef struct FMFontIterator { UInt32 reserved[16]; } FMFontIterator;
typedef struct FMFontFamilyInstance { FMFontFamily fontFamily; FMFontStyle fontStyle; } FMFontFamilyInstance;
typedef struct FMFontFamilyInstanceIterator { UInt32 reserved[16]; } FMFontFamilyInstanceIterator;

enum {
    kInvalidGeneration = 0,
    kInvalidFontFamily = -1,
    kInvalidFont = 0
};

/* What an iteration is limited to. */
enum {
    kFMFontTechnologyFilterSelector = 1,
    kFMFontContainerFilterSelector = 2,
    kFMGenerationFilterSelector = 3,
    kFMFontFamilyCallbackFilterSelector = 4,
    kFMFontCallbackFilterSelector = 5,
    kFMFontDirectoryFilterSelector = 6
};

typedef OSStatus (*FMFontFamilyCallbackFilterUPP)(FMFontFamily iFontFamily, void *iRefCon);
typedef OSStatus (*FMFontCallbackFilterUPP)(FMFont iFont, void *iRefCon);

typedef struct FMFilter {
    UInt32 format;
    UInt32 selector;
    union {
        UInt32 fontTechnologyFilter;
        UInt8 fontContainerFilter[70];
        FMGeneration generationFilter;
        FMFontFamilyCallbackFilterUPP fontFamilyCallbackFilter;
        FMFontCallbackFilterUPP fontCallbackFilter;
    } filter;
} FMFilter;
#endif

#ifndef __APPLE__
typedef UInt32 OptionBits;
#endif

extern OSStatus FMCreateFontFamilyIterator(const FMFilter *iFilter, void *iRefCon, OptionBits iOptions, FMFontFamilyIterator *ioIterator);
extern OSStatus FMDisposeFontFamilyIterator(FMFontFamilyIterator *ioIterator);
extern OSStatus FMResetFontFamilyIterator(const FMFilter *iFilter, void *iRefCon, OptionBits iOptions, FMFontFamilyIterator *ioIterator);
extern OSStatus FMGetNextFontFamily(FMFontFamilyIterator *ioIterator, FMFontFamily *oFontFamily);
extern OSStatus FMCreateFontIterator(const FMFilter *iFilter, void *iRefCon, OptionBits iOptions, FMFontIterator *ioIterator);
extern OSStatus FMDisposeFontIterator(FMFontIterator *ioIterator);
extern OSStatus FMResetFontIterator(const FMFilter *iFilter, void *iRefCon, OptionBits iOptions, FMFontIterator *ioIterator);
extern OSStatus FMGetNextFont(FMFontIterator *ioIterator, FMFont *oFont);
extern OSStatus FMCreateFontFamilyInstanceIterator(FMFontFamily iFontFamily, FMFontFamilyInstanceIterator *ioIterator);
extern OSStatus FMDisposeFontFamilyInstanceIterator(FMFontFamilyInstanceIterator *ioIterator);
extern OSStatus FMResetFontFamilyInstanceIterator(FMFontFamily iFontFamily, FMFontFamilyInstanceIterator *ioIterator);
extern OSStatus FMGetNextFontFamilyInstance(FMFontFamilyInstanceIterator *ioIterator, FMFont *oFont, FMFontStyle *oStyle, FMFontSize *oSize);

extern FMFontFamily FMGetFontFamilyFromName(ConstStr255Param iName);
extern OSStatus FMGetFontFamilyName(FMFontFamily iFontFamily, Str255 oName);
extern OSStatus FMGetFontFamilyTextEncoding(FMFontFamily iFontFamily, UInt32 *oTextEncoding);
extern OSStatus FMGetFontFamilyGeneration(FMFontFamily iFontFamily, FMGeneration *oGeneration);
extern OSStatus FMGetFontFamilyResource(FMFontFamily iFontFamily, FMFontStyle iFontStyle, FMFontSize iFontSize, unsigned long iBufferSize,
                                        void *ioBuffer, unsigned long *oSize);
extern OSStatus FMGetFontFromFontFamilyInstance(FMFontFamily iFontFamily, FMFontStyle iStyle, FMFont *oFont, FMFontStyle *oIntrinsicStyle);
extern OSStatus FMGetFontFamilyInstanceFromFont(FMFont iFont, FMFontFamily *oFontFamily, FMFontStyle *oStyle);
extern FMGeneration FMGetGeneration(void);
extern OSStatus FMGetFontGeneration(FMFont iFont, FMGeneration *oGeneration);
extern OSStatus FMGetFontFormat(FMFont iFont, UInt32 *oFormat);
extern OSStatus FMGetFontTableDirectory(FMFont iFont, unsigned long iLength, void *iBuffer, unsigned long *oActualLength);
extern OSStatus FMGetFontTable(FMFont iFont, UInt32 iTag, unsigned long iOffset, unsigned long iLength, void *iBuffer, unsigned long *oActualLength);

/* ATS's numbers for them. */
extern UInt32 FMGetATSFontRefFromFont(FMFont iFont);
extern FMFont FMGetFontFromATSFontRef(UInt32 iFont);
extern UInt32 FMGetATSFontFamilyRefFromFontFamily(FMFontFamily iFamily);
extern FMFontFamily FMGetFontFamilyFromATSFontFamilyRef(UInt32 iFamily);

/* Font files by path, for a library that has the File Manager's records to
 * build FMGetFontContainer, FMActivateFonts and FMDeactivateFonts on. */
extern OSStatus GraphiteFontFilePath(FMFont font, char *buffer, unsigned long size);
extern OSStatus GraphiteFontsActivate(const char *path);
extern OSStatus GraphiteFontsDeactivate(const char *path);

#if !defined(__APPLE__) && __SIZEOF_POINTER__ == 4
#pragma pack(pop)
#endif

#ifdef __cplusplus
}
#endif

#endif
