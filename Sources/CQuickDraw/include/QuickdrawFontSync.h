/*
 * FontSync, written by hand from Apple's documentation: references to fonts
 * that say whether a font on another machine is the same, and profiles of
 * them. QuickdrawCarbon.h includes it. The four calls that make or open a
 * profile's file are for a library that has a File Manager, which writes them
 * over GraphiteFNSProfileMake.
 */
#ifndef QUICKDRAWFONTSYNC_H
#define QUICKDRAWFONTSYNC_H

#include "Quickdraw.h"
#include "QuickdrawFonts.h"
#include "QuickdrawATSUI.h"

#ifdef __cplusplus
extern "C" {
#endif

typedef UInt32 FNSMatchOptions;
enum {
    kFNSMatchNames = 0x00000001,
    kFNSMatchTechnology = 0x00000002,
    kFNSMatchGlyphs = 0x00000004,
    kFNSMatchEncodings = 0x00000008,
    kFNSMatchQDMetrics = 0x00000010,
    kFNSMatchATSUMetrics = 0x00000020,
    kFNSMatchKerning = 0x00000040,
    kFNSMatchWSLayout = 0x00000080,
    kFNSMatchAATLayout = 0x00000100,
    kFNSMatchPrintEncoding = 0x00000200,
    kFNSMatchDefaults = 0
};
#define kFNSMissingDataNoMatch 0x80000000U
#define kFNSMatchAll 0xFFFFFFFFU

typedef UInt32 FNSObjectVersion;
typedef UInt32 FNSFeatureFlags;
enum { kFNSVersionDontCare = 0, kFNSCurSysInfoVersion = 1 };
enum { kFNSCreatorDefault = 0, kFNSProfileFileType = 0x666E7370 };

typedef struct FNSSysInfo {
    FNSObjectVersion iSysInfoVersion;
    FNSFeatureFlags oFeatures;
    FNSObjectVersion oCurRefVersion;
    FNSObjectVersion oMinRefVersion;
    FNSObjectVersion oCurProfileVersion;
    FNSObjectVersion oMinProfileVersion;
    UInt16 oFontSyncVersion;
} FNSSysInfo;

typedef struct OpaqueFNSFontReference *FNSFontReference;
typedef struct OpaqueFNSFontProfile *FNSFontProfile;

/* MARK: References */

extern Boolean FNSEnabled(void);
extern FNSMatchOptions FNSMatchDefaultsGet(void);
extern void FNSSysInfoGet(FNSSysInfo *ioInfo);
extern OSStatus FNSReferenceCreate(FMFont iFont, FNSObjectVersion iDesiredVersion, FNSFontReference *oReference);
extern OSStatus FNSReferenceCreateFromFamily(FMFontFamily iFamily, FMFontStyle iStyle, FNSObjectVersion iDesiredVersion, FNSFontReference *oReference, FMFontStyle *oActualStyle);
extern OSStatus FNSReferenceDispose(FNSFontReference iReference);
extern OSStatus FNSReferenceGetVersion(FNSFontReference iReference, FNSObjectVersion *oVersion);
extern OSStatus FNSReferenceMatch(FNSFontReference iReference1, FNSFontReference iReference2, FNSMatchOptions iOptions, FNSMatchOptions *oFailedMatchOptions);
extern OSStatus FNSReferenceMatchFonts(FNSFontReference iReference, FNSMatchOptions iMatchOptions, unsigned long iOutputSize, FMFont oFonts[], unsigned long *oNumMatches);
extern OSStatus FNSReferenceMatchFamilies(FNSFontReference iReference, FNSMatchOptions iMatchOptions, unsigned long iOutputSize, FMFontFamilyInstance oFonts[], unsigned long *oNumMatches);
extern OSStatus FNSReferenceFlattenedSize(FNSFontReference iReference, unsigned long *oFlattenedSize);
extern OSStatus FNSReferenceFlatten(FNSFontReference iReference, void *oFlatReference, unsigned long *oFlattenedSize);
extern OSStatus FNSReferenceUnflatten(const void *iFlatReference, unsigned long iFlattenedSize, FNSFontReference *oReference);
extern OSStatus FNSReferenceGetFamilyInfo(FNSFontReference iReference, Str255 oFamilyName, SInt16 *oFamilyNameScript, FMFontStyle *oActualStyle);
extern OSStatus FNSReferenceCountNames(FNSFontReference iReference, unsigned long *oNameCount);
extern OSStatus FNSReferenceGetIndName(FNSFontReference iReference, unsigned long iFontNameIndex, unsigned long iMaximumNameLength, char *oName, unsigned long *oActualNameLength, FontNameCode *oFontNameCode, FontPlatformCode *oFontNamePlatform, FontScriptCode *oFontNameScript, FontLanguageCode *oFontNameLanguage);
extern OSStatus FNSReferenceFindName(FNSFontReference iReference, FontNameCode iFontNameCode, FontPlatformCode iFontNamePlatform, FontScriptCode iFontNameScript, FontLanguageCode iFontNameLanguage, unsigned long iMaximumNameLength, char *oName, unsigned long *oActualNameLength, unsigned long *oFontNameIndex);

/* MARK: Profiles */

extern OSStatus FNSProfileGetVersion(FNSFontProfile iProfile, FNSObjectVersion *oVersion);
extern OSStatus FNSProfileCompact(FNSFontProfile iProfile);
extern OSStatus FNSProfileClose(FNSFontProfile iProfile);
extern OSStatus FNSProfileAddReference(FNSFontProfile iProfile, FNSFontReference iReference);
extern OSStatus FNSProfileRemoveReference(FNSFontProfile iProfile, FNSFontReference iReference);
extern OSStatus FNSProfileRemoveIndReference(FNSFontProfile iProfile, UInt32 iIndex);
extern OSStatus FNSProfileClear(FNSFontProfile iProfile);
extern OSStatus FNSProfileCountReferences(FNSFontProfile iProfile, unsigned long *oCount);
extern OSStatus FNSProfileGetIndReference(FNSFontProfile iProfile, UInt32 iWhichReference, FNSFontReference *oReference);
extern OSStatus FNSProfileMatchReference(FNSFontProfile iProfile, FNSFontReference iReference, FNSMatchOptions iMatchOptions, unsigned long iOutputSize, UInt32 oIndices[], unsigned long *oNumMatches);

/*
 * Graphite's own: a profile of what a file holds, or an empty one for no
 * bytes. `write` is given the file's new contents each time the profile
 * changes, and its error undoes the change; with none the profile can only be
 * read. `close` is called when the profile is closed.
 */
typedef OSStatus (*GraphiteFNSWriteProc)(void *refCon, const void *bytes, unsigned long size);
typedef OSStatus (*GraphiteFNSCloseProc)(void *refCon);
extern OSStatus GraphiteFNSProfileMake(const void *bytes, unsigned long size, FNSObjectVersion version, GraphiteFNSWriteProc write, GraphiteFNSCloseProc close, void *refCon, FNSFontProfile *profile);

#ifdef __cplusplus
}
#endif

#endif
