/*
 * Captures what the File Manager's parameter-block calls answer on an HFS
 * volume: PBHCreate, PBHOpenDF, PBWrite, PBGetEOF, PBGetFCBInfo, PBAllocate,
 * PBClose, PBHRename, PBDirCreate, PBCatMove, PBHGetFInfo, the file lock,
 * PBGetCatInfo by index, file IDs, PBCatSearch, the desktop database, the
 * file-sharing calls on a volume that isn't shared, FSpExchangeFiles and an
 * asynchronous call.
 *
 * It works in a folder "GFBProbe" it makes in its own folder, removes it
 * afterwards, and writes its results as text lines to "FileManagerBlocks.txt".
 * It refuses to run if either is already there. Values that differ from run
 * to run (IDs, reference numbers) are recorded as tests.
 */
#include <Files.h>
#include <OSUtils.h>
#define smSystemScript (-1)
#define fsSBPartialName 1

/*
 * The blocks Retro68's headers leave out, by the offsets Files.h gives their
 * fields, and the calls it has no prototype for.
 */
#define FIELD(type, offset) (*(type *)((char *)&h + (offset)))
#define fidSrcDirID FIELD(long, 48)
#define fidFileID FIELD(long, 54)
#define csMatchPtr FIELD(FSSpec *, 24)
#define csReqMatchCount FIELD(long, 28)
#define csActMatchCount FIELD(long, 32)
#define csSearchBits FIELD(long, 36)
#define csSearchInfo1 FIELD(CInfoPBRec *, 40)
#define csSearchInfo2 FIELD(CInfoPBRec *, 44)
#define csCatPosition FIELD(long, 52)
#define csOptBuffer FIELD(Ptr, 68)
#define csOptBufSize FIELD(long, 72)
#define objType FIELD(short, 26)
#define objNamePtr FIELD(Ptr, 28)
#define objID FIELD(long, 32)
#define denyModes FIELD(short, 26)
#define privBuffer FIELD(Ptr, 32)
#define privReqCount FIELD(long, 36)

pascal OSErr HGetVol(StringPtr name, short *volume, long *directory);
pascal OSErr DirCreate(short volume, long parent, ConstStr255Param name, long *created);
pascal OSErr PBUnshareSync(void *block);
pascal OSErr PBGetForeignPrivsSync(void *block);
pascal OSErr PBGetXCatInfoSync(void *block);
#include <stdio.h>
#include <string.h>

static short out;
static short volume;

static void line(const char *text)
{
    long count = strlen(text);
    FSWrite(out, &count, text);
    count = 1;
    FSWrite(out, &count, "\r");
    FlushVol(0, 0);
}

static void pstr(Str255 to, const char *from)
{
    int n = 0;
    while (from[n] && n < 255) { to[n + 1] = (unsigned char)from[n]; ++n; }
    to[0] = (unsigned char)n;
}

static void result(const char *label, OSErr error)
{
    char text[200];
    sprintf(text, "%s -> %d", label, error);
    line(text);
}

static void value(const char *label, long number)
{
    char text[200];
    sprintf(text, "%s %ld", label, number);
    line(text);
}

static void named(const char *label, OSErr error, ConstStr255Param name)
{
    char text[400];
    sprintf(text, "%s -> %d %.*s", label, error, error ? 0 : name[0], name + 1);
    line(text);
}

int main(void)
{
    union { HParamBlockRec block; char room[160]; } blocks;
#define h blocks.block
    CInfoPBRec c;
    CMovePBRec m;
    FCBPBRec f;
    DTPBRec dt;
    Str255 name, other, got;
    FSSpec one, two;
    FInfo info;
    long home, probe, sub, fileNumber, fileID;
    short ref, desktop;
    OSErr error;
    int i;
    char text[200];

    HGetVol(name, &volume, &home);
    if (Create("\pFileManagerBlocks.txt", 0, 'ttxt', 'TEXT') != noErr) return 1;
    if (FSOpen("\pFileManagerBlocks.txt", 0, &out) != noErr) return 1;
    if (DirCreate(volume, home, "\pGFBProbe", &probe) != noErr) { line("probe folder exists"); FSClose(out); return 1; }

    /* A file, its fork and its control block. */
    pstr(name, "GFBalpha");
    memset(&blocks, 0, sizeof blocks); h.fileParam.ioNamePtr = name; h.fileParam.ioVRefNum = volume; h.fileParam.ioDirID = probe;
    result("PBHCreateSync", PBHCreateSync(&h));
    h.fileParam.ioDirID = probe;
    result("PBHCreateSync again", PBHCreateSync(&h));
    memset(&blocks, 0, sizeof blocks); h.ioParam.ioNamePtr = name; h.ioParam.ioVRefNum = volume; h.fileParam.ioDirID = probe; h.ioParam.ioPermssn = fsRdWrPerm;
    result("PBHOpenDFSync", PBHOpenDFSync(&h)); ref = h.ioParam.ioRefNum;
    h.ioParam.ioBuffer = (Ptr)"hello world"; h.ioParam.ioReqCount = 11; h.ioParam.ioPosMode = fsFromStart; h.ioParam.ioPosOffset = 0;
    result("PBWriteSync", PBWriteSync((ParmBlkPtr)&h)); value("actCount", h.ioParam.ioActCount); value("posOffset", h.ioParam.ioPosOffset);
    result("PBGetEOFSync", PBGetEOFSync((ParmBlkPtr)&h)); value("eof", (long)h.ioParam.ioMisc);
    memset(&f, 0, sizeof f); f.ioNamePtr = got; f.ioRefNum = ref;
    result("PBGetFCBInfoSync", PBGetFCBInfoSync(&f));
    sprintf(text, "fcb eof %ld parent is probe %d name %.*s", f.ioFCBEOF, f.ioFCBParID == probe, got[0], got + 1); line(text);
    h.ioParam.ioRefNum = ref; h.ioParam.ioReqCount = 100;
    result("PBAllocateSync", PBAllocateSync((ParmBlkPtr)&h)); value("allocated at least 100", h.ioParam.ioActCount >= 100);
    h.ioParam.ioRefNum = ref; h.ioParam.ioReqCount = 0;
    result("PBLockRangeSync", PBLockRangeSync((ParmBlkPtr)&h));
    result("PBUnlockRangeSync", PBUnlockRangeSync((ParmBlkPtr)&h));
    result("PBCloseSync", PBCloseSync((ParmBlkPtr)&h));
    result("PBCloseSync again", PBCloseSync((ParmBlkPtr)&h));

    /* Renamed, and moved into a folder. */
    pstr(other, "GFBbeta");
    memset(&blocks, 0, sizeof blocks); h.ioParam.ioNamePtr = name; h.ioParam.ioVRefNum = volume; h.fileParam.ioDirID = probe; h.ioParam.ioMisc = (Ptr)other;
    result("PBHRenameSync", PBHRenameSync(&h));
    memset(&blocks, 0, sizeof blocks); h.fileParam.ioNamePtr = (StringPtr)"\psub"; h.fileParam.ioVRefNum = volume; h.fileParam.ioDirID = probe;
    result("PBDirCreateSync", PBDirCreateSync(&h)); sub = h.fileParam.ioDirID; value("sub is new", sub != probe && sub > 0);
    memset(&m, 0, sizeof m); m.ioNamePtr = other; m.ioVRefNum = volume; m.ioDirID = probe; m.ioNewDirID = sub;
    result("PBCatMoveSync", PBCatMoveSync(&m));
    memset(&m, 0, sizeof m); m.ioNamePtr = other; m.ioVRefNum = volume; m.ioDirID = probe; m.ioNewDirID = sub;
    result("PBCatMoveSync again", PBCatMoveSync(&m));
    memset(&blocks, 0, sizeof blocks); h.fileParam.ioNamePtr = other; h.fileParam.ioVRefNum = volume; h.fileParam.ioDirID = sub;
    result("PBHGetFInfoSync", PBHGetFInfoSync(&h)); value("length", h.fileParam.ioFlLgLen);
    fileNumber = h.fileParam.ioDirID; value("ioDirID still the folder", fileNumber == sub);

    /* The lock. */
    h.fileParam.ioDirID = sub; result("PBHSetFLockSync", PBHSetFLockSync(&h));
    h.fileParam.ioDirID = sub; h.fileParam.ioFDirIndex = 0; PBHGetFInfoSync(&h); value("attributes", h.fileParam.ioFlAttrib & 0xFF);
    h.fileParam.ioDirID = sub; result("PBHDeleteSync locked", PBHDeleteSync(&h));
    h.fileParam.ioDirID = sub; h.ioParam.ioMisc = (Ptr)name; result("PBHRenameSync locked", PBHRenameSync(&h));
    h.fileParam.ioDirID = sub; h.ioParam.ioPermssn = fsRdWrPerm; h.ioParam.ioMisc = 0;
    error = PBHOpenDFSync(&h); result("PBHOpenDFSync locked for writing", error);
    if (error == noErr) {
        h.ioParam.ioBuffer = (Ptr)"x"; h.ioParam.ioReqCount = 1; h.ioParam.ioPosMode = fsFromStart; h.ioParam.ioPosOffset = 0;
        result("PBWriteSync locked", PBWriteSync((ParmBlkPtr)&h));
        PBCloseSync((ParmBlkPtr)&h);
    }
    memset(&blocks, 0, sizeof blocks); h.fileParam.ioNamePtr = other; h.fileParam.ioVRefNum = volume; h.fileParam.ioDirID = sub;
    result("PBHRstFLockSync", PBHRstFLockSync(&h));

    /* The catalog by index. */
    for (i = 1; i < 4; i++) {
        memset(&c, 0, sizeof c); c.hFileInfo.ioNamePtr = got; c.hFileInfo.ioVRefNum = volume; c.hFileInfo.ioDirID = probe; c.hFileInfo.ioFDirIndex = i;
        error = PBGetCatInfoSync(&c);
        sprintf(text, "PBGetCatInfoSync index %d", i); named(text, error, got);
    }
    memset(&c, 0, sizeof c); c.hFileInfo.ioNamePtr = got; c.hFileInfo.ioVRefNum = volume; c.hFileInfo.ioDirID = sub; c.hFileInfo.ioFDirIndex = -1;
    error = PBGetCatInfoSync(&c); named("PBGetCatInfoSync index -1", error, got);
    value("its parent is probe", c.dirInfo.ioDrParID == probe);

    /* File IDs. */
    memset(&blocks, 0, sizeof blocks); h.fileParam.ioNamePtr = other; h.fileParam.ioVRefNum = volume; fidSrcDirID = sub;
    result("PBCreateFileIDRefSync", PBCreateFileIDRefSync((ParmBlkPtr)&h)); fileID = fidFileID;
    value("file ID is the file number", fileID == fileNumber);
    result("PBCreateFileIDRefSync again", PBCreateFileIDRefSync((ParmBlkPtr)&h)); value("same ID", fidFileID == fileID);
    memset(&blocks, 0, sizeof blocks); h.fileParam.ioNamePtr = (StringPtr)"\psub"; h.fileParam.ioVRefNum = volume; fidSrcDirID = probe;
    result("PBCreateFileIDRefSync folder", PBCreateFileIDRefSync((ParmBlkPtr)&h));
    memset(&blocks, 0, sizeof blocks); h.fileParam.ioNamePtr = got; h.fileParam.ioVRefNum = volume; fidFileID = fileID;
    error = PBResolveFileIDRefSync((ParmBlkPtr)&h); named("PBResolveFileIDRefSync", error, got); value("in sub", fidSrcDirID == sub);
    memset(&blocks, 0, sizeof blocks); h.fileParam.ioNamePtr = got; h.fileParam.ioVRefNum = volume; fidFileID = fileID;
    result("PBDeleteFileIDRefSync", PBDeleteFileIDRefSync((ParmBlkPtr)&h));
    fidFileID = fileID; result("PBDeleteFileIDRefSync again", PBDeleteFileIDRefSync((ParmBlkPtr)&h));
    fidFileID = fileID; h.fileParam.ioNamePtr = got; result("PBResolveFileIDRefSync deleted", PBResolveFileIDRefSync((ParmBlkPtr)&h));
    fidFileID = 0x7FFFFFF0; result("PBResolveFileIDRefSync unknown", PBResolveFileIDRefSync((ParmBlkPtr)&h));

    /* The catalog searched for a name. */
    {
        CInfoPBRec low, high; FSSpec found[4]; static char buffer[16384]; int calls = 0, hit = 0, k; long total = 0;
        memset(&blocks, 0, sizeof blocks); memset(&low, 0, sizeof low); memset(&high, 0, sizeof high);
        pstr(got, "GFBbet"); low.hFileInfo.ioNamePtr = got;
        h.fileParam.ioVRefNum = volume; csMatchPtr = found; csReqMatchCount = 4; csSearchBits = fsSBPartialName;
        csSearchInfo1 = &low; csSearchInfo2 = &high; csOptBuffer = buffer; csOptBufSize = sizeof buffer;
        do {
            error = PBCatSearchSync((ParmBlkPtr)&h); calls++; total += csActMatchCount;
            for (k = 0; k < csActMatchCount; k++) if (found[k].parID == sub) hit = 1;
        } while (error == noErr && calls < 500);
        result("PBCatSearchSync last", error); value("matches", total); value("found in sub", hit);
        csReqMatchCount = 0; csCatPosition = 0;
        result("PBCatSearchSync no room", PBCatSearchSync((ParmBlkPtr)&h));
    }

    /* The desktop database. */
    memset(&dt, 0, sizeof dt); dt.ioVRefNum = volume;
    result("PBDTGetPath", PBDTGetPath(&dt)); desktop = dt.ioDTRefNum;
    memset(&dt, 0, sizeof dt); dt.ioDTRefNum = desktop; dt.ioFileCreator = 'GFp?'; dt.ioIndex = 0; dt.ioNamePtr = got;
    result("PBDTGetAPPLSync none", PBDTGetAPPLSync(&dt));
    memset(&dt, 0, sizeof dt); dt.ioDTRefNum = desktop; dt.ioFileCreator = 'GFp?'; dt.ioFileType = 'TEXT'; dt.ioIconType = 1; dt.ioDTBuffer = (Ptr)text; dt.ioDTReqCount = 200;
    result("PBDTGetIconSync none", PBDTGetIconSync(&dt));
    memset(&dt, 0, sizeof dt); dt.ioDTRefNum = desktop; dt.ioNamePtr = other; dt.ioDirID = sub; dt.ioDTBuffer = (Ptr)text; dt.ioDTReqCount = 200;
    result("PBDTGetCommentSync none", PBDTGetCommentSync(&dt));
    memset(&dt, 0, sizeof dt); dt.ioDTRefNum = desktop; dt.ioNamePtr = other; dt.ioDirID = sub; dt.ioDTBuffer = (Ptr)"a note"; dt.ioDTReqCount = 6;
    result("PBDTSetCommentSync", PBDTSetCommentSync(&dt));
    memset(&dt, 0, sizeof dt); dt.ioDTRefNum = desktop; dt.ioNamePtr = other; dt.ioDirID = sub; dt.ioDTBuffer = (Ptr)text; dt.ioDTReqCount = 200;
    result("PBDTGetCommentSync", PBDTGetCommentSync(&dt)); value("comment length", dt.ioDTActCount);
    memset(&dt, 0, sizeof dt); dt.ioDTRefNum = desktop; dt.ioNamePtr = other; dt.ioDirID = sub;
    result("PBDTRemoveCommentSync", PBDTRemoveCommentSync(&dt));
    result("PBDTRemoveCommentSync again", PBDTRemoveCommentSync(&dt));
    memset(&dt, 0, sizeof dt); dt.ioDTRefNum = 12345; dt.ioNamePtr = got;
    result("PBDTGetAPPLSync bad reference", PBDTGetAPPLSync(&dt));

    /* File sharing's calls, on a volume that isn't shared. */
    memset(&blocks, 0, sizeof blocks); h.fileParam.ioNamePtr = got; h.fileParam.ioVRefNum = volume; objNamePtr = (Ptr)got;
    result("PBHGetLogInInfoSync", PBHGetLogInInfoSync(&h));
    memset(&blocks, 0, sizeof blocks); h.fileParam.ioNamePtr = (StringPtr)"\psub"; h.fileParam.ioVRefNum = volume; h.fileParam.ioDirID = probe;
    result("PBHGetDirAccessSync", PBHGetDirAccessSync(&h));
    h.fileParam.ioDirID = probe; result("PBHSetDirAccessSync", PBHSetDirAccessSync(&h));
    memset(&blocks, 0, sizeof blocks); h.fileParam.ioVRefNum = volume; objNamePtr = (Ptr)got; objType = 1; objID = 1;
    result("PBHMapIDSync", PBHMapIDSync(&h));
    memset(&blocks, 0, sizeof blocks); h.fileParam.ioVRefNum = volume; objNamePtr = (Ptr)"\pnobody"; objType = 3;
    result("PBHMapNameSync", PBHMapNameSync(&h));
    memset(&blocks, 0, sizeof blocks); h.fileParam.ioNamePtr = (StringPtr)"\psub"; h.fileParam.ioVRefNum = volume; h.fileParam.ioDirID = probe;
    result("PBUnshareSync", PBUnshareSync(&h));
    memset(&blocks, 0, sizeof blocks); h.fileParam.ioNamePtr = other; h.fileParam.ioVRefNum = volume; h.fileParam.ioDirID = sub;
    privBuffer = (Ptr)text; privReqCount = 100;
    result("PBGetForeignPrivsSync", PBGetForeignPrivsSync(&h));
    memset(&blocks, 0, sizeof blocks); h.fileParam.ioNamePtr = other; h.fileParam.ioVRefNum = volume; h.fileParam.ioDirID = sub;
    result("PBGetXCatInfoSync", PBGetXCatInfoSync(&h));
    memset(&blocks, 0, sizeof blocks); h.ioParam.ioNamePtr = other; h.ioParam.ioVRefNum = volume; h.fileParam.ioDirID = sub; denyModes = 0x33;
    error = PBHOpenDenySync(&h); result("PBHOpenDenySync", error);
    if (error == noErr) PBCloseSync((ParmBlkPtr)&h);

    /* Two files exchanged: what stays with the name and what goes. */
    {
        long count, numberOne, numberTwo; short r;
        FSMakeFSSpec(volume, probe, "\pgamma", &one); FSMakeFSSpec(volume, probe, "\pdelta", &two);
        result("FSpCreate gamma", FSpCreate(&one, 'GFp1', 'DATA', smSystemScript));
        result("FSpCreate delta", FSpCreate(&two, 'GFp2', 'TEXT', smSystemScript));
        FSpOpenDF(&one, fsRdWrPerm, &r); count = 1; FSWrite(r, &count, "G"); FSClose(r);
        FSpOpenDF(&two, fsRdWrPerm, &r); count = 2; FSWrite(r, &count, "DD"); FSClose(r);
        memset(&blocks, 0, sizeof blocks); h.fileParam.ioNamePtr = one.name; h.fileParam.ioVRefNum = volume; h.fileParam.ioDirID = probe; PBHGetFInfoSync(&h); numberOne = h.fileParam.ioDirID;
        memset(&blocks, 0, sizeof blocks); h.fileParam.ioNamePtr = two.name; h.fileParam.ioVRefNum = volume; h.fileParam.ioDirID = probe; PBHGetFInfoSync(&h); numberTwo = h.fileParam.ioDirID;
        result("FSpExchangeFiles", FSpExchangeFiles(&one, &two));
        memset(&blocks, 0, sizeof blocks); h.fileParam.ioNamePtr = one.name; h.fileParam.ioVRefNum = volume; h.fileParam.ioDirID = probe; PBHGetFInfoSync(&h);
        sprintf(text, "gamma type %.4s creator %.4s length %ld number kept %d", (char *)&h.fileParam.ioFlFndrInfo.fdType, (char *)&h.fileParam.ioFlFndrInfo.fdCreator, h.fileParam.ioFlLgLen, h.fileParam.ioDirID == numberOne); line(text);
        memset(&blocks, 0, sizeof blocks); h.fileParam.ioNamePtr = two.name; h.fileParam.ioVRefNum = volume; h.fileParam.ioDirID = probe; PBHGetFInfoSync(&h);
        sprintf(text, "delta type %.4s creator %.4s length %ld number kept %d", (char *)&h.fileParam.ioFlFndrInfo.fdType, (char *)&h.fileParam.ioFlFndrInfo.fdCreator, h.fileParam.ioFlLgLen, h.fileParam.ioDirID == numberTwo); line(text);
        result("FSpExchangeFiles with itself", FSpExchangeFiles(&one, &one));
        FSMakeFSSpec(volume, probe, "\psub", &two);
        result("FSpExchangeFiles with a folder", FSpExchangeFiles(&one, &two));
        FSMakeFSSpec(volume, probe, "\pmissing", &two);
        result("FSpExchangeFiles with nothing", FSpExchangeFiles(&one, &two));
        FSMakeFSSpec(volume, probe, "\pdelta", &two);
        FSpDelete(&one); FSpDelete(&two);
    }

    /* A folder that isn't empty, then everything away. */
    memset(&blocks, 0, sizeof blocks); h.fileParam.ioNamePtr = (StringPtr)"\psub"; h.fileParam.ioVRefNum = volume; h.fileParam.ioDirID = probe;
    result("PBHDeleteSync full folder", PBHDeleteSync(&h));
    memset(&blocks, 0, sizeof blocks); h.fileParam.ioNamePtr = other; h.fileParam.ioVRefNum = volume; h.fileParam.ioDirID = sub;
    result("PBHDeleteSync", PBHDeleteSync(&h));
    memset(&blocks, 0, sizeof blocks); h.fileParam.ioNamePtr = other; h.fileParam.ioVRefNum = volume; h.fileParam.ioDirID = sub;
    error = PBHGetFInfoAsync(&h);
    sprintf(text, "PBHGetFInfoAsync -> %d ioResult %d", error, h.fileParam.ioResult); line(text);
    memset(&blocks, 0, sizeof blocks); h.fileParam.ioNamePtr = (StringPtr)"\psub"; h.fileParam.ioVRefNum = volume; h.fileParam.ioDirID = probe;
    result("PBHDeleteSync folder", PBHDeleteSync(&h));
    result("HDelete probe", HDelete(volume, home, "\pGFBProbe"));
    line("done");
    FSClose(out);
    FlushVol(0, volume);
    return 0;
}
