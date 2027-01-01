/*
 * ATSUI, written by hand from Apple's documentation: styles, text layouts,
 * their measuring and drawing, and the glyphs and names of fonts.
 * QuickdrawCarbon.h includes it. A count or an offset is an unsigned long, as
 * in Carbon's headers, and the records are packed as 68K ones.
 */
#ifndef QUICKDRAWATSUI_H
#define QUICKDRAWATSUI_H

#include "Quickdraw.h"
#include "QuickdrawFonts.h"

#ifdef __cplusplus
extern "C" {
#endif

#ifndef __APPLE__
typedef UInt16 UniChar;
typedef struct FixedPoint { Fixed x; Fixed y; } FixedPoint;
typedef struct Float32Point { float x; float y; } Float32Point;
#endif

#pragma pack(push, 2)

/* MARK: Types */

typedef struct OpaqueATSUTextLayout *ATSUTextLayout;
typedef struct OpaqueATSUStyle *ATSUStyle;
typedef struct OpaqueATSUFontFallbacks *ATSUFontFallbacks;
typedef Fixed ATSUTextMeasurement;
typedef UInt32 ATSUFontID;
typedef UInt16 ATSUFontFeatureType;
typedef UInt16 ATSUFontFeatureSelector;
typedef UInt32 ATSUFontVariationAxis;
typedef Fixed ATSUFontVariationValue;
typedef UInt32 ATSUAttributeTag;
typedef void *ATSUAttributeValuePtr;
typedef const void *ConstATSUAttributeValuePtr;
typedef UInt16 ATSUCursorMovementType;
typedef UInt16 ATSUVerticalCharacterType;
typedef UInt16 ATSUStyleComparison;
typedef UInt16 ATSUFontFallbackMethod;
typedef UInt16 ATSUTabType;
typedef UInt32 ATSUHighlightMethod;
typedef UInt32 ATSUBackgroundDataType;
typedef UInt32 ATSUFlattenedDataStreamFormat;
typedef UInt32 ATSUFlattenStyleRunOptions;
typedef UInt32 ATSUUnFlattenStyleRunOptions;

/* SFNTTypes.h and ATSTypes.h have these where a program includes them first. */
#ifndef __SFNTTYPES__
typedef UInt32 FontNameCode;
typedef UInt32 FontPlatformCode;
typedef UInt32 FontScriptCode;
typedef UInt32 FontLanguageCode;
#endif
#ifndef __ATSTYPES__
typedef const UniChar *ConstUniCharArrayPtr;
typedef UniChar **UniCharArrayHandle;
typedef unsigned long UniCharArrayOffset;
typedef UInt16 GlyphID;
typedef UInt16 ATSCurveType;
enum { kATSCubicCurveType = 0x0001, kATSQuadCurveType = 0x0002, kATSOtherCurveType = 0x0003 };
typedef struct ATSGlyphIdealMetrics {
    Float32Point advance;
    Float32Point sideBearing;
    Float32Point otherSideBearing;
} ATSGlyphIdealMetrics;
typedef struct ATSGlyphScreenMetrics {
    Float32Point deviceAdvance;
    Float32Point topLeft;
    UInt32 height;
    UInt32 width;
    Float32Point sideBearing;
    Float32Point otherSideBearing;
} ATSGlyphScreenMetrics;
typedef struct ATSUCurvePath { UInt32 vectors; UInt32 controlBits[1]; Float32Point vector[1]; } ATSUCurvePath;
typedef struct ATSUCurvePaths { UInt32 contours; ATSUCurvePath contour[1]; } ATSUCurvePaths;
#endif
#ifndef __ATSLAYOUTTYPES__
typedef struct ATSTrapezoid {
    FixedPoint upperLeft;
    FixedPoint upperRight;
    FixedPoint lowerRight;
    FixedPoint lowerLeft;
} ATSTrapezoid;
typedef UInt32 ATSULayoutOperationSelector;
typedef UInt32 ATSULayoutOperationCallbackStatus;
enum {
    kATSULayoutOperationNone = 0x00000000,
    kATSULayoutOperationJustification = 0x00000001,
    kATSULayoutOperationMorph = 0x00000002,
    kATSULayoutOperationKerningAdjustment = 0x00000004,
    kATSULayoutOperationBaselineAdjustment = 0x00000008,
    kATSULayoutOperationTrackingAdjustment = 0x00000010,
    kATSULayoutOperationPostLayoutAdjustment = 0x00000020
};
enum { kATSULayoutOperationCallbackStatusHandled = 0, kATSULayoutOperationCallbackStatusContinue = 1 };
typedef struct ATSGlyphVector *ATSULineRef;
typedef struct ATSLayoutRecord { UInt16 glyphID; UInt32 flags; unsigned long originalOffset; Fixed realPos; } ATSLayoutRecord;
typedef OSStatus (*ATSUDirectLayoutOperationOverrideProcPtr)(ATSULayoutOperationSelector iCurrentOperation, ATSULineRef iLineRef, UInt32 iRefCon, void *iOperationCallbackParameterPtr, ATSULayoutOperationCallbackStatus *oCallbackStatus);
typedef ATSUDirectLayoutOperationOverrideProcPtr ATSUDirectLayoutOperationOverrideUPP;
typedef struct ATSULayoutOperationOverrideSpecifier { ATSULayoutOperationSelector operationSelector; ATSUDirectLayoutOperationOverrideUPP overrideUPP; } ATSULayoutOperationOverrideSpecifier;
#endif

typedef struct ATSUAttributeInfo { ATSUAttributeTag fTag; unsigned long fValueSize; } ATSUAttributeInfo;
typedef struct ATSUCaret { Fixed fX; Fixed fY; Fixed fDeltaX; Fixed fDeltaY; } ATSUCaret;
typedef struct ATSUTab { ATSUTextMeasurement tabPosition; ATSUTabType tabType; } ATSUTab;
typedef struct ATSURGBAlphaColor { float red; float green; float blue; float alpha; } ATSURGBAlphaColor;
typedef struct ATSUStyleRunInfo { unsigned long runLength; unsigned long styleObjectIndex; } ATSUStyleRunInfo;

typedef struct ATSUGlyphInfo {
    GlyphID glyphID;
    UInt16 reserved;
    UInt32 layoutFlags;
    UniCharArrayOffset charIndex;
    ATSUStyle style;
    float deltaY;
    float idealX;
    SInt16 screenX;
    SInt16 caretX;
} ATSUGlyphInfo;
typedef struct ATSUGlyphInfoArray { ATSUTextLayout layout; unsigned long numGlyphs; ATSUGlyphInfo glyphs[1]; } ATSUGlyphInfoArray;

typedef struct LLCStyleInfo *ATSUStyleSettingRef;
typedef UInt32 ATSUDirectDataSelector;

/* MARK: Constants */

enum { kATSUUseGrafPortPenLoc = -1, kATSUUseLineControlWidth = 0x7FFFFFFF };
enum { kInvertHighlighting = 0, kRedrawHighlighting = 1 };
enum { kATSUBackgroundColor = 0, kATSUBackgroundCallback = 1 };
enum { kATSUseCaretOrigins = 0, kATSUseDeviceOrigins = 1, kATSUseFractionalOrigins = 2 };
enum {
    kATSUFontsMatched = -8793,
    kATSUFontsNotMatched = -8794,
    kATSUInvalidCallInsideCallbackErr = -8904
};
enum {
    kATSUDirectDataAdvanceDeltaFixedArray = 0,
    kATSUDirectDataBaselineDeltaFixedArray = 1,
    kATSUDirectDataDeviceDeltaSInt16Array = 2,
    kATSUDirectDataStyleIndexUInt16Array = 3,
    kATSUDirectDataStyleSettingATSUStyleSettingRefArray = 4,
    kATSUDirectDataLayoutRecordATSLayoutRecordVersion1 = 100,
    kATSUDirectDataLayoutRecordATSLayoutRecordCurrent = kATSUDirectDataLayoutRecordATSLayoutRecordVersion1
};

/* MARK: Routines a program gives */

typedef Boolean (*RedrawBackgroundProcPtr)(ATSUTextLayout iLayout, UniCharArrayOffset iTextOffset, unsigned long iTextLength, ATSTrapezoid iUnhighlightArea[], unsigned long iTrapezoidCount);
typedef RedrawBackgroundProcPtr RedrawBackgroundUPP;
extern RedrawBackgroundUPP NewRedrawBackgroundUPP(RedrawBackgroundProcPtr userRoutine);
extern void DisposeRedrawBackgroundUPP(RedrawBackgroundUPP userUPP);
extern Boolean InvokeRedrawBackgroundUPP(ATSUTextLayout iLayout, UniCharArrayOffset iTextOffset, unsigned long iTextLength, ATSTrapezoid iUnhighlightArea[], unsigned long iTrapezoidCount, RedrawBackgroundUPP userUPP);

typedef union ATSUBackgroundData { ATSURGBAlphaColor backgroundColor; RedrawBackgroundUPP backgroundUPP; } ATSUBackgroundData;
typedef struct ATSUUnhighlightData { ATSUBackgroundDataType dataType; ATSUBackgroundData unhighlightData; } ATSUUnhighlightData;

typedef OSStatus (*ATSQuadraticNewPathProcPtr)(void *callBackDataPtr);
typedef ATSQuadraticNewPathProcPtr ATSQuadraticNewPathUPP;
extern ATSQuadraticNewPathUPP NewATSQuadraticNewPathUPP(ATSQuadraticNewPathProcPtr userRoutine);
extern void DisposeATSQuadraticNewPathUPP(ATSQuadraticNewPathUPP userUPP);
extern OSStatus InvokeATSQuadraticNewPathUPP(void *callBackDataPtr, ATSQuadraticNewPathUPP userUPP);

typedef OSStatus (*ATSQuadraticLineProcPtr)(const Float32Point *pt1, const Float32Point *pt2, void *callBackDataPtr);
typedef ATSQuadraticLineProcPtr ATSQuadraticLineUPP;
extern ATSQuadraticLineUPP NewATSQuadraticLineUPP(ATSQuadraticLineProcPtr userRoutine);
extern void DisposeATSQuadraticLineUPP(ATSQuadraticLineUPP userUPP);
extern OSStatus InvokeATSQuadraticLineUPP(const Float32Point *pt1, const Float32Point *pt2, void *callBackDataPtr, ATSQuadraticLineUPP userUPP);

typedef OSStatus (*ATSQuadraticCurveProcPtr)(const Float32Point *pt1, const Float32Point *controlPt, const Float32Point *pt2, void *callBackDataPtr);
typedef ATSQuadraticCurveProcPtr ATSQuadraticCurveUPP;
extern ATSQuadraticCurveUPP NewATSQuadraticCurveUPP(ATSQuadraticCurveProcPtr userRoutine);
extern void DisposeATSQuadraticCurveUPP(ATSQuadraticCurveUPP userUPP);
extern OSStatus InvokeATSQuadraticCurveUPP(const Float32Point *pt1, const Float32Point *controlPt, const Float32Point *pt2, void *callBackDataPtr, ATSQuadraticCurveUPP userUPP);

typedef OSStatus (*ATSQuadraticClosePathProcPtr)(void *callBackDataPtr);
typedef ATSQuadraticClosePathProcPtr ATSQuadraticClosePathUPP;
extern ATSQuadraticClosePathUPP NewATSQuadraticClosePathUPP(ATSQuadraticClosePathProcPtr userRoutine);
extern void DisposeATSQuadraticClosePathUPP(ATSQuadraticClosePathUPP userUPP);
extern OSStatus InvokeATSQuadraticClosePathUPP(void *callBackDataPtr, ATSQuadraticClosePathUPP userUPP);

typedef OSStatus (*ATSCubicMoveToProcPtr)(const Float32Point *pt, void *callBackDataPtr);
typedef ATSCubicMoveToProcPtr ATSCubicMoveToUPP;
extern ATSCubicMoveToUPP NewATSCubicMoveToUPP(ATSCubicMoveToProcPtr userRoutine);
extern void DisposeATSCubicMoveToUPP(ATSCubicMoveToUPP userUPP);
extern OSStatus InvokeATSCubicMoveToUPP(const Float32Point *pt, void *callBackDataPtr, ATSCubicMoveToUPP userUPP);

typedef OSStatus (*ATSCubicLineToProcPtr)(const Float32Point *pt, void *callBackDataPtr);
typedef ATSCubicLineToProcPtr ATSCubicLineToUPP;
extern ATSCubicLineToUPP NewATSCubicLineToUPP(ATSCubicLineToProcPtr userRoutine);
extern void DisposeATSCubicLineToUPP(ATSCubicLineToUPP userUPP);
extern OSStatus InvokeATSCubicLineToUPP(const Float32Point *pt, void *callBackDataPtr, ATSCubicLineToUPP userUPP);

typedef OSStatus (*ATSCubicCurveToProcPtr)(const Float32Point *pt1, const Float32Point *pt2, const Float32Point *pt3, void *callBackDataPtr);
typedef ATSCubicCurveToProcPtr ATSCubicCurveToUPP;
extern ATSCubicCurveToUPP NewATSCubicCurveToUPP(ATSCubicCurveToProcPtr userRoutine);
extern void DisposeATSCubicCurveToUPP(ATSCubicCurveToUPP userUPP);
extern OSStatus InvokeATSCubicCurveToUPP(const Float32Point *pt1, const Float32Point *pt2, const Float32Point *pt3, void *callBackDataPtr, ATSCubicCurveToUPP userUPP);

typedef OSStatus (*ATSCubicClosePathProcPtr)(void *callBackDataPtr);
typedef ATSCubicClosePathProcPtr ATSCubicClosePathUPP;
extern ATSCubicClosePathUPP NewATSCubicClosePathUPP(ATSCubicClosePathProcPtr userRoutine);
extern void DisposeATSCubicClosePathUPP(ATSCubicClosePathUPP userUPP);
extern OSStatus InvokeATSCubicClosePathUPP(void *callBackDataPtr, ATSCubicClosePathUPP userUPP);

/* MARK: Styles, layouts and font fallbacks */

extern OSStatus ATSUCreateStyle(ATSUStyle *oStyle);
extern OSStatus ATSUCreateAndCopyStyle(ATSUStyle iStyle, ATSUStyle *oStyle);
extern OSStatus ATSUDisposeStyle(ATSUStyle iStyle);
extern OSStatus ATSUSetStyleRefCon(ATSUStyle iStyle, unsigned long iRefCon);
extern OSStatus ATSUGetStyleRefCon(ATSUStyle iStyle, unsigned long *oRefCon);
extern OSStatus ATSUCompareStyles(ATSUStyle iFirstStyle, ATSUStyle iSecondStyle, ATSUStyleComparison *oComparison);
extern OSStatus ATSUCopyAttributes(ATSUStyle iSourceStyle, ATSUStyle iDestinationStyle);
extern OSStatus ATSUOverwriteAttributes(ATSUStyle iSourceStyle, ATSUStyle iDestinationStyle);
extern OSStatus ATSUUnderwriteAttributes(ATSUStyle iSourceStyle, ATSUStyle iDestinationStyle);
extern OSStatus ATSUClearStyle(ATSUStyle iStyle);
extern OSStatus ATSUStyleIsEmpty(ATSUStyle iStyle, Boolean *oIsClear);
extern OSStatus ATSUCalculateBaselineDeltas(ATSUStyle iStyle, UInt32 iBaselineClass, Fixed oBaselineDeltas[32]);
extern OSStatus ATSUSetAttributes(ATSUStyle iStyle, unsigned long iAttributeCount, const ATSUAttributeTag iTag[], const unsigned long iValueSize[], const ConstATSUAttributeValuePtr iValue[]);
extern OSStatus ATSUGetAttribute(ATSUStyle iStyle, ATSUAttributeTag iTag, unsigned long iExpectedValueSize, ATSUAttributeValuePtr oValue, unsigned long *oActualValueSize);
extern OSStatus ATSUGetAllAttributes(ATSUStyle iStyle, ATSUAttributeInfo oAttributeInfoArray[], unsigned long iTagValuePairArraySize, unsigned long *oTagValuePairCount);
extern OSStatus ATSUClearAttributes(ATSUStyle iStyle, unsigned long iTagCount, const ATSUAttributeTag iTag[]);
extern OSStatus ATSUCreateTextLayout(ATSUTextLayout *oTextLayout);
extern OSStatus ATSUCreateAndCopyTextLayout(ATSUTextLayout iTextLayout, ATSUTextLayout *oTextLayout);
extern OSStatus ATSUCreateTextLayoutWithTextPtr(ConstUniCharArrayPtr iText, UniCharArrayOffset iTextOffset, unsigned long iTextLength, unsigned long iTextTotalLength, unsigned long iNumberOfRuns, const unsigned long iRunLengths[], const ATSUStyle iStyles[], ATSUTextLayout *oTextLayout);
extern OSStatus ATSUClearLayoutCache(ATSUTextLayout iTextLayout, UniCharArrayOffset iLineStart);
extern OSStatus ATSUDisposeTextLayout(ATSUTextLayout iTextLayout);
extern OSStatus ATSUSetTextLayoutRefCon(ATSUTextLayout iTextLayout, unsigned long iRefCon);
extern OSStatus ATSUGetTextLayoutRefCon(ATSUTextLayout iTextLayout, unsigned long *oRefCon);
extern OSStatus ATSUSetTextPointerLocation(ATSUTextLayout iTextLayout, ConstUniCharArrayPtr iText, UniCharArrayOffset iTextOffset, unsigned long iTextLength, unsigned long iTextTotalLength);
extern OSStatus ATSUGetTextLocation(ATSUTextLayout iTextLayout, void **oText, Boolean *oTextIsStoredInHandle, UniCharArrayOffset *oOffset, unsigned long *oTextLength, unsigned long *oTextTotalLength);
extern OSStatus ATSUTextDeleted(ATSUTextLayout iTextLayout, UniCharArrayOffset iDeletedRangeStart, unsigned long iDeletedRangeLength);
extern OSStatus ATSUTextInserted(ATSUTextLayout iTextLayout, UniCharArrayOffset iInsertionLocation, unsigned long iInsertionLength);
extern OSStatus ATSUTextMoved(ATSUTextLayout iTextLayout, ConstUniCharArrayPtr iNewLocation);
extern OSStatus ATSUCopyLayoutControls(ATSUTextLayout iSourceTextLayout, ATSUTextLayout iDestTextLayout);
extern OSStatus ATSUSetLayoutControls(ATSUTextLayout iTextLayout, unsigned long iAttributeCount, const ATSUAttributeTag iTag[], const unsigned long iValueSize[], const ConstATSUAttributeValuePtr iValue[]);
extern OSStatus ATSUGetLayoutControl(ATSUTextLayout iTextLayout, ATSUAttributeTag iTag, unsigned long iExpectedValueSize, ATSUAttributeValuePtr oValue, unsigned long *oActualValueSize);
extern OSStatus ATSUGetAllLayoutControls(ATSUTextLayout iTextLayout, ATSUAttributeInfo oAttributeInfoArray[], unsigned long iTagValuePairArraySize, unsigned long *oTagValuePairCount);
extern OSStatus ATSUClearLayoutControls(ATSUTextLayout iTextLayout, unsigned long iTagCount, const ATSUAttributeTag iTag[]);
extern OSStatus ATSUCopyLineControls(ATSUTextLayout iSourceTextLayout, UniCharArrayOffset iSourceLineStart, ATSUTextLayout iDestTextLayout, UniCharArrayOffset iDestLineStart);
extern OSStatus ATSUSetLineControls(ATSUTextLayout iTextLayout, UniCharArrayOffset iLineStart, unsigned long iAttributeCount, const ATSUAttributeTag iTag[], const unsigned long iValueSize[], const ConstATSUAttributeValuePtr iValue[]);
extern OSStatus ATSUGetLineControl(ATSUTextLayout iTextLayout, UniCharArrayOffset iLineStart, ATSUAttributeTag iTag, unsigned long iExpectedValueSize, ATSUAttributeValuePtr oValue, unsigned long *oActualValueSize);
extern OSStatus ATSUGetAllLineControls(ATSUTextLayout iTextLayout, UniCharArrayOffset iLineStart, ATSUAttributeInfo oAttributeInfoArray[], unsigned long iTagValuePairArraySize, unsigned long *oTagValuePairCount);
extern OSStatus ATSUClearLineControls(ATSUTextLayout iTextLayout, UniCharArrayOffset iLineStart, unsigned long iTagCount, const ATSUAttributeTag iTag[]);
extern OSStatus ATSUSetRunStyle(ATSUTextLayout iTextLayout, ATSUStyle iStyle, UniCharArrayOffset iRunStart, unsigned long iRunLength);
extern OSStatus ATSUGetRunStyle(ATSUTextLayout iTextLayout, UniCharArrayOffset iOffset, ATSUStyle *oStyle, UniCharArrayOffset *oRunStart, unsigned long *oRunLength);
extern OSStatus ATSUGetContinuousAttributes(ATSUTextLayout iTextLayout, UniCharArrayOffset iOffset, unsigned long iLength, ATSUStyle oStyle);
extern OSStatus ATSUSetTabArray(ATSUTextLayout iTextLayout, const ATSUTab iTabs[], unsigned long iTabCount);
extern OSStatus ATSUGetTabArray(ATSUTextLayout iTextLayout, unsigned long iMaxTabCount, ATSUTab oTabs[], unsigned long *oTabCount);
extern OSStatus ATSUCreateFontFallbacks(ATSUFontFallbacks *oFontFallback);
extern OSStatus ATSUDisposeFontFallbacks(ATSUFontFallbacks iFontFallbacks);
extern OSStatus ATSUSetObjFontFallbacks(ATSUFontFallbacks iFontFallbacks, unsigned long iFontFallbacksCount, const ATSUFontID iFonts[], ATSUFontFallbackMethod iFontFallbackMethod);
extern OSStatus ATSUGetObjFontFallbacks(ATSUFontFallbacks iFontFallbacks, unsigned long iMaxFontFallbacksCount, ATSUFontID oFonts[], ATSUFontFallbackMethod *oFontFallbackMethod, unsigned long *oActualFallbacksCount);
extern OSStatus ATSUSetFontFallbacks(unsigned long iFontFallbacksCount, const ATSUFontID iFontIDs[], ATSUFontFallbackMethod iFontFallbackMethod);
extern OSStatus ATSUGetFontFallbacks(unsigned long iMaxFontFallbacksCount, ATSUFontID oFontIDs[], ATSUFontFallbackMethod *oFontFallbackMethod, unsigned long *oActualFallbacksCount);
extern OSStatus ATSUMatchFontsToText(ATSUTextLayout iTextLayout, UniCharArrayOffset iTextStart, unsigned long iTextLength, ATSUFontID *oFontID, UniCharArrayOffset *oChangedOffset, unsigned long *oChangedLength);
extern OSStatus ATSUSetTransientFontMatching(ATSUTextLayout iTextLayout, Boolean iTransientFontMatching);
extern OSStatus ATSUGetTransientFontMatching(ATSUTextLayout iTextLayout, Boolean *oTransientFontMatching);
extern OSStatus ATSUCreateTextLayoutWithTextHandle(UniCharArrayHandle iText, UniCharArrayOffset iTextOffset, unsigned long iTextLength, unsigned long iTextTotalLength, unsigned long iNumberOfRuns, const unsigned long iRunLengths[], const ATSUStyle iStyles[], ATSUTextLayout *oTextLayout);
extern OSStatus ATSUSetTextHandleLocation(ATSUTextLayout iTextLayout, UniCharArrayHandle iText, UniCharArrayOffset iTextOffset, unsigned long iTextLength, unsigned long iTextTotalLength);
extern OSStatus ATSUIdle(ATSUTextLayout iTextLayout);

/* MARK: Fonts */

extern OSStatus ATSUSetFontFeatures(ATSUStyle iStyle, unsigned long iFeatureCount, const ATSUFontFeatureType iType[], const ATSUFontFeatureSelector iSelector[]);
extern OSStatus ATSUGetFontFeature(ATSUStyle iStyle, unsigned long iFeatureIndex, ATSUFontFeatureType *oFeatureType, ATSUFontFeatureSelector *oFeatureSelector);
extern OSStatus ATSUGetAllFontFeatures(ATSUStyle iStyle, unsigned long iMaximumFeatureCount, ATSUFontFeatureType oFeatureType[], ATSUFontFeatureSelector oFeatureSelector[], unsigned long *oActualFeatureCount);
extern OSStatus ATSUClearFontFeatures(ATSUStyle iStyle, unsigned long iFeatureCount, const ATSUFontFeatureType iType[], const ATSUFontFeatureSelector iSelector[]);
extern OSStatus ATSUSetVariations(ATSUStyle iStyle, unsigned long iVariationCount, const ATSUFontVariationAxis iAxes[], const ATSUFontVariationValue iValue[]);
extern OSStatus ATSUGetFontVariationValue(ATSUStyle iStyle, ATSUFontVariationAxis iFontVariationAxis, ATSUFontVariationValue *oFontVariationValue);
extern OSStatus ATSUGetAllFontVariations(ATSUStyle iStyle, unsigned long iVariationCount, ATSUFontVariationAxis oVariationAxes[], ATSUFontVariationValue oFontVariationValues[], unsigned long *oActualVariationCount);
extern OSStatus ATSUClearFontVariations(ATSUStyle iStyle, unsigned long iAxisCount, const ATSUFontVariationAxis iAxis[]);
extern OSStatus ATSUFontCount(unsigned long *oFontCount);
extern OSStatus ATSUGetFontIDs(ATSUFontID oFontIDs[], unsigned long iArraySize, unsigned long *oFontCount);
extern OSStatus ATSUFONDtoFontID(short iFONDNumber, Style iFONDStyle, ATSUFontID *oFontID);
extern OSStatus ATSUFontIDtoFOND(ATSUFontID iFontID, short *oFONDNumber, Style *oFONDStyle);
extern OSStatus ATSUCountFontNames(ATSUFontID iFontID, unsigned long *oFontNameCount);
extern OSStatus ATSUGetIndFontName(ATSUFontID iFontID, unsigned long iFontNameIndex, unsigned long iMaximumNameLength, Ptr oName, unsigned long *oActualNameLength, FontNameCode *oFontNameCode, FontPlatformCode *oFontNamePlatform, FontScriptCode *oFontNameScript, FontLanguageCode *oFontNameLanguage);
extern OSStatus ATSUFindFontName(ATSUFontID iFontID, FontNameCode iFontNameCode, FontPlatformCode iFontNamePlatform, FontScriptCode iFontNameScript, FontLanguageCode iFontNameLanguage, unsigned long iMaximumNameLength, Ptr oName, unsigned long *oActualNameLength, unsigned long *oFontNameIndex);
extern OSStatus ATSUFindFontFromName(const void *iName, unsigned long iNameLength, FontNameCode iFontNameCode, FontPlatformCode iFontNamePlatform, FontScriptCode iFontNameScript, FontLanguageCode iFontNameLanguage, ATSUFontID *oFontID);
extern OSStatus ATSUCountFontFeatureTypes(ATSUFontID iFontID, unsigned long *oTypeCount);
extern OSStatus ATSUCountFontFeatureSelectors(ATSUFontID iFontID, ATSUFontFeatureType iType, unsigned long *oSelectorCount);
extern OSStatus ATSUGetFontFeatureTypes(ATSUFontID iFontID, unsigned long iMaximumTypes, ATSUFontFeatureType oTypes[], unsigned long *oActualTypeCount);
extern OSStatus ATSUGetFontFeatureSelectors(ATSUFontID iFontID, ATSUFontFeatureType iType, unsigned long iMaximumSelectors, ATSUFontFeatureSelector oSelectors[], Boolean oSelectorIsOnByDefault[], unsigned long *oActualSelectorCount, Boolean *oIsMutuallyExclusive);
extern OSStatus ATSUGetFontFeatureNameCode(ATSUFontID iFontID, ATSUFontFeatureType iType, ATSUFontFeatureSelector iSelector, FontNameCode *oNameCode);
extern OSStatus ATSUCountFontTracking(ATSUFontID iFontID, ATSUVerticalCharacterType iCharacterOrientation, unsigned long *oTrackingCount);
extern OSStatus ATSUGetIndFontTracking(ATSUFontID iFontID, ATSUVerticalCharacterType iCharacterOrientation, unsigned long iTrackIndex, Fixed *oFontTrackingValue, FontNameCode *oNameCode);
extern OSStatus ATSUCountFontVariations(ATSUFontID iFontID, unsigned long *oVariationCount);
extern OSStatus ATSUGetIndFontVariation(ATSUFontID iFontID, unsigned long iVariationIndex, ATSUFontVariationAxis *oATSUFontVariationAxis, ATSUFontVariationValue *oMinimumValue, ATSUFontVariationValue *oMaximumValue, ATSUFontVariationValue *oDefaultValue);
extern OSStatus ATSUGetFontVariationNameCode(ATSUFontID iFontID, ATSUFontVariationAxis iAxis, FontNameCode *oNameCode);
extern OSStatus ATSUCountFontInstances(ATSUFontID iFontID, unsigned long *oInstances);
extern OSStatus ATSUGetFontInstance(ATSUFontID iFontID, unsigned long iFontInstanceIndex, unsigned long iMaximumVariations, ATSUFontVariationAxis oAxes[], ATSUFontVariationValue oValues[], unsigned long *oActualVariationCount);
extern OSStatus ATSUGetFontInstanceNameCode(ATSUFontID iFontID, unsigned long iInstanceIndex, FontNameCode *oNameCode);

/* MARK: Measuring, line breaks, drawing and highlighting */

extern OSStatus ATSUDrawText(ATSUTextLayout iTextLayout, UniCharArrayOffset iLineOffset, unsigned long iLineLength, ATSUTextMeasurement iLocationX, ATSUTextMeasurement iLocationY);
extern OSStatus ATSUGetUnjustifiedBounds(ATSUTextLayout iTextLayout, UniCharArrayOffset iLineStart, unsigned long iLineLength, ATSUTextMeasurement *oTextBefore, ATSUTextMeasurement *oTextAfter, ATSUTextMeasurement *oAscent, ATSUTextMeasurement *oDescent);
extern OSStatus ATSUMeasureTextImage(ATSUTextLayout iTextLayout, UniCharArrayOffset iLineOffset, unsigned long iLineLength, ATSUTextMeasurement iLocationX, ATSUTextMeasurement iLocationY, Rect *oTextImageRect);
extern OSStatus ATSUGetGlyphBounds(ATSUTextLayout iTextLayout, ATSUTextMeasurement iTextBasePointX, ATSUTextMeasurement iTextBasePointY, UniCharArrayOffset iBoundsCharStart, unsigned long iBoundsCharLength, UInt16 iTypeOfBounds, unsigned long iMaxNumberOfBounds, ATSTrapezoid oGlyphBounds[], unsigned long *oActualNumberOfBounds);
extern OSStatus ATSUBatchBreakLines(ATSUTextLayout iTextLayout, UniCharArrayOffset iRangeStart, unsigned long iRangeLength, ATSUTextMeasurement iLineWidth, unsigned long *oBreakCount);
extern OSStatus ATSUBreakLine(ATSUTextLayout iTextLayout, UniCharArrayOffset iLineStart, ATSUTextMeasurement iLineWidth, Boolean iUseAsSoftLineBreak, UniCharArrayOffset *oLineBreak);
extern OSStatus ATSUSetSoftLineBreak(ATSUTextLayout iTextLayout, UniCharArrayOffset iLineBreak);
extern OSStatus ATSUGetSoftLineBreaks(ATSUTextLayout iTextLayout, UniCharArrayOffset iRangeStart, unsigned long iRangeLength, unsigned long iMaximumBreaks, UniCharArrayOffset oBreaks[], unsigned long *oBreakCount);
extern OSStatus ATSUClearSoftLineBreaks(ATSUTextLayout iTextLayout, UniCharArrayOffset iRangeStart, unsigned long iRangeLength);
extern OSStatus ATSUSetHighlightingMethod(ATSUTextLayout iTextLayout, ATSUHighlightMethod iMethod, const ATSUUnhighlightData *iUnhighlightData);
extern OSStatus ATSUHighlightText(ATSUTextLayout iTextLayout, ATSUTextMeasurement iTextBasePointX, ATSUTextMeasurement iTextBasePointY, UniCharArrayOffset iHighlightStart, unsigned long iHighlightLength);
extern OSStatus ATSUUnhighlightText(ATSUTextLayout iTextLayout, ATSUTextMeasurement iTextBasePointX, ATSUTextMeasurement iTextBasePointY, UniCharArrayOffset iHighlightStart, unsigned long iHighlightLength);
extern OSStatus ATSUGetTextHighlight(ATSUTextLayout iTextLayout, ATSUTextMeasurement iTextBasePointX, ATSUTextMeasurement iTextBasePointY, UniCharArrayOffset iHighlightStart, unsigned long iHighlightLength, RgnHandle oHighlightRegion);
extern OSStatus ATSUHighlightInactiveText(ATSUTextLayout iTextLayout, ATSUTextMeasurement iTextBasePointX, ATSUTextMeasurement iTextBasePointY, UniCharArrayOffset iHighlightStart, unsigned long iHighlightLength);
extern OSStatus ATSUPositionToOffset(ATSUTextLayout iTextLayout, ATSUTextMeasurement iLocationX, ATSUTextMeasurement iLocationY, UniCharArrayOffset *ioPrimaryOffset, Boolean *oIsLeading, UniCharArrayOffset *oSecondaryOffset);
extern OSStatus ATSUOffsetToPosition(ATSUTextLayout iTextLayout, UniCharArrayOffset iOffset, Boolean iIsLeading, ATSUCaret *oMainCaret, ATSUCaret *oSecondCaret, Boolean *oCaretIsSplit);
extern OSStatus ATSUPositionToCursorOffset(ATSUTextLayout iTextLayout, ATSUTextMeasurement iLocationX, ATSUTextMeasurement iLocationY, ATSUCursorMovementType iMovementType, UniCharArrayOffset *ioPrimaryOffset, Boolean *oIsLeading, UniCharArrayOffset *oSecondaryOffset);
extern OSStatus ATSUOffsetToCursorPosition(ATSUTextLayout iTextLayout, UniCharArrayOffset iOffset, Boolean iIsLeading, ATSUCursorMovementType iMovementType, ATSUCaret *oMainCaret, ATSUCaret *oSecondCaret, Boolean *oCaretIsSplit);
extern OSStatus ATSUNextCursorPosition(ATSUTextLayout iTextLayout, UniCharArrayOffset iOldOffset, ATSUCursorMovementType iMovementType, UniCharArrayOffset *oNewOffset);
extern OSStatus ATSUPreviousCursorPosition(ATSUTextLayout iTextLayout, UniCharArrayOffset iOldOffset, ATSUCursorMovementType iMovementType, UniCharArrayOffset *oNewOffset);
extern OSStatus ATSURightwardCursorPosition(ATSUTextLayout iTextLayout, UniCharArrayOffset iOldOffset, ATSUCursorMovementType iMovementType, UniCharArrayOffset *oNewOffset);
extern OSStatus ATSULeftwardCursorPosition(ATSUTextLayout iTextLayout, UniCharArrayOffset iOldOffset, ATSUCursorMovementType iMovementType, UniCharArrayOffset *oNewOffset);
extern OSStatus ATSUMeasureText(ATSUTextLayout iTextLayout, UniCharArrayOffset iLineStart, unsigned long iLineLength, ATSUTextMeasurement *oTextBefore, ATSUTextMeasurement *oTextAfter, ATSUTextMeasurement *oAscent, ATSUTextMeasurement *oDescent);

/* MARK: Glyphs */

extern OSStatus ATSUGlyphGetIdealMetrics(ATSUStyle iATSUStyle, unsigned long iNumOfGlyphs, GlyphID iGlyphIDs[], unsigned long iInputOffset, ATSGlyphIdealMetrics oIdealMetrics[]);
extern OSStatus ATSUGlyphGetScreenMetrics(ATSUStyle iATSUStyle, unsigned long iNumOfGlyphs, GlyphID iGlyphIDs[], unsigned long iInputOffset, Boolean iForcingAntiAlias, Boolean iAntiAliasSwitch, ATSGlyphScreenMetrics oScreenMetrics[]);
extern OSStatus ATSUGetNativeCurveType(ATSUStyle iATSUStyle, ATSCurveType *oCurveType);
extern OSStatus ATSUGlyphGetQuadraticPaths(ATSUStyle iATSUStyle, GlyphID iGlyphID, ATSQuadraticNewPathUPP iNewPathProc, ATSQuadraticLineUPP iLineProc, ATSQuadraticCurveUPP iCurveProc, ATSQuadraticClosePathUPP iClosePathProc, void *iCallbackDataPtr, OSStatus *oCallbackResult);
extern OSStatus ATSUGlyphGetCubicPaths(ATSUStyle iATSUStyle, GlyphID iGlyphID, ATSCubicMoveToUPP iMoveToProc, ATSCubicLineToUPP iLineToProc, ATSCubicCurveToUPP iCurveToProc, ATSCubicClosePathUPP iClosePathProc, void *iCallbackDataPtr, OSStatus *oCallbackResult);
extern OSStatus ATSUGlyphGetCurvePaths(ATSUStyle iATSUStyle, GlyphID iGlyphID, unsigned long *ioBufferSize, ATSUCurvePaths *oPaths);
extern OSStatus ATSUGetGlyphInfo(ATSUTextLayout iTextLayout, UniCharArrayOffset iLineStart, unsigned long iLineLength, unsigned long *ioBufferSize, ATSUGlyphInfoArray *oGlyphInfoPtr);
extern OSStatus ATSUDrawGlyphInfo(ATSUGlyphInfoArray *iGlyphInfoArray, Float32Point iLocation);

/* MARK: A line's glyphs, for a program to read and change */

extern OSStatus ATSUDirectGetLayoutDataArrayPtrFromLineRef(ATSULineRef iLineRef, ATSUDirectDataSelector iDataSelector, Boolean iCreate, void *oLayoutDataArrayPtr[], unsigned long *oLayoutDataCount);
extern OSStatus ATSUDirectGetLayoutDataArrayPtrFromTextLayout(ATSUTextLayout iTextLayout, UniCharArrayOffset iLineOffset, ATSUDirectDataSelector iDataSelector, void *oLayoutDataArrayPtr[], unsigned long *oLayoutDataCount);
extern OSStatus ATSUDirectReleaseLayoutDataArrayPtr(ATSULineRef iLineRef, ATSUDirectDataSelector iDataSelector, void *iLayoutDataArrayPtr[]);
extern OSStatus ATSUDirectAddStyleSettingRef(ATSULineRef iLineRef, ATSUStyleSettingRef iStyleSettingRef, UInt16 *oStyleIndex);

/* MARK: Styles as bytes */

/*
 * Graphite's own, for a library that has a Memory Manager to write
 * ATSUCopyToHandle and ATSUPasteFromHandle over: what the handle holds. With
 * no buffer, its size; a buffer too small is kATSUOutputBufferTooSmallErr.
 */
extern OSStatus GraphiteATSUCopyStyleData(ATSUStyle style, void *buffer, unsigned long capacity, unsigned long *size);
extern OSStatus GraphiteATSUPasteStyleData(ATSUStyle style, const void *data, unsigned long size);

extern OSStatus ATSUFlattenStyleRunsToStream(ATSUFlattenedDataStreamFormat iStreamFormat, ATSUFlattenStyleRunOptions iFlattenOptions, unsigned long iNumberOfRunInfo, const ATSUStyleRunInfo iRunInfoArray[], unsigned long iNumberOfStyleObjects, const ATSUStyle iStyleArray[], unsigned long iStreamBufferSize, void *oStreamBuffer, unsigned long *oActualStreamBufferSize);
extern OSStatus ATSUUnflattenStyleRunsFromStream(ATSUFlattenedDataStreamFormat iStreamFormat, ATSUUnFlattenStyleRunOptions iUnflattenOptions, unsigned long iStreamBufferSize, const void *iStreamBuffer, unsigned long iNumberOfRunInfo, unsigned long iNumberOfStyleObjects, ATSUStyleRunInfo oRunInfoArray[], ATSUStyle oStyleArray[], unsigned long *oActualNumberOfRunInfo, unsigned long *oActualNumberOfStyleObjects);

#pragma pack(pop)

#ifdef __cplusplus
}
#endif

#endif
