/*
 * Captures how the File Manager makes, writes, renames and deletes things on
 * an HFS volume: FSpDirCreate, FSpCreate, FSWrite, SetEOF, FSpSetFLock,
 * FSpRstFLock, FSpRename, FSpCatMove and FSpDelete, and what PBGetCatInfo
 * says of the items afterwards.
 *
 * It works in a folder "GFWProbe" it makes in its own folder, removes it
 * afterwards, and writes its results as text lines to "FileManagerWrites.txt".
 * It refuses to run if either is already there. Values that differ from run
 * to run (folder IDs, dates) are recorded as differences or as tests.
 */
#include <Files.h>
#include <OSUtils.h>
#include <stdio.h>
#include <string.h>

static short out;
static short volume;
static long probeDir;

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

static void spec(FSSpec *s, long dir, const char *name)
{
    s->vRefNum = volume;
    s->parID = dir;
    pstr(s->name, name);
}

static void result(const char *label, OSErr error)
{
    char text[200];
    sprintf(text, "%s -> %d", label, error);
    line(text);
}

/* Folder IDs, as differences from the previous folder made. */
static long lastID;

static void makeFolder(const char *label, long dir, const char *name)
{
    FSSpec s;
    long id = -1;
    OSErr error;
    char text[200];
    spec(&s, dir, name);
    error = FSpDirCreate(&s, smSystemScript, &id);
    if (error == noErr) {
        sprintf(text, "%s -> 0 id +%ld", label, id - lastID);
        lastID = id;
        line(text);
    } else {
        sprintf(text, "%s -> %d id %s", label, error, id == -1 ? "untouched" : "set");
        line(text);
    }
}

/* The item's catalog information, with run-to-run values as tests. */
static void info(const char *label, long dir, const char *name)
{
    FSSpec s;
    CInfoPBRec pb;
    OSErr error;
    unsigned long now;
    char text[300];
    Str255 n;
    spec(&s, dir, name);
    pstr(n, name);
    memset(&pb, 0, sizeof pb);
    pb.hFileInfo.ioNamePtr = n;
    pb.hFileInfo.ioVRefNum = volume;
    pb.hFileInfo.ioDirID = dir;
    error = PBGetCatInfoSync(&pb);
    GetDateTime(&now);
    if (error) {
        sprintf(text, "%s: PBGetCatInfo -> %d", label, error);
        line(text);
        return;
    }
    if (pb.hFileInfo.ioFlAttrib & 0x10) {
        sprintf(text, "%s: folder valence %u created_recent %s modified_ge_created %s", label,
                (unsigned)pb.dirInfo.ioDrNmFls,
                (now - pb.dirInfo.ioDrCrDat < 30) ? "yes" : "no",
                (pb.dirInfo.ioDrMdDat >= pb.dirInfo.ioDrCrDat) ? "yes" : "no");
    } else {
        char type[5], creator[5];
        memcpy(type, &pb.hFileInfo.ioFlFndrInfo.fdType, 4);
        memcpy(creator, &pb.hFileInfo.ioFlFndrInfo.fdCreator, 4);
        type[4] = creator[4] = 0;
        sprintf(text, "%s: file attrib %02X type '%s' creator '%s' dataLen %ld dataPhys %ld rsrcLen %ld rsrcPhys %ld "
                "created_recent %s modified_ge_created %s",
                label, pb.hFileInfo.ioFlAttrib, type, creator, pb.hFileInfo.ioFlLgLen, pb.hFileInfo.ioFlPyLen,
                pb.hFileInfo.ioFlRLgLen, pb.hFileInfo.ioFlRPyLen,
                (now - pb.hFileInfo.ioFlCrDat < 30) ? "yes" : "no",
                (pb.hFileInfo.ioFlMdDat >= pb.hFileInfo.ioFlCrDat) ? "yes" : "no");
    }
    line(text);
}

/* The folder ID of a folder named in a folder. */
static long info_dir(long dir, const char *name)
{
    CInfoPBRec pb;
    Str255 n;
    pstr(n, name);
    memset(&pb, 0, sizeof pb);
    pb.hFileInfo.ioNamePtr = n;
    pb.hFileInfo.ioVRefNum = volume;
    pb.hFileInfo.ioDirID = dir;
    if (PBGetCatInfoSync(&pb) != noErr) return 0;
    return pb.dirInfo.ioDrDirID;
}

/* Deletes what is left in a folder, one level of folders deep, then the folder. */
static void clear(long dir, int depth)
{
    int guard;
    for (guard = 0; guard < 64; ++guard) {
        CInfoPBRec pb;
        Str255 n;
        FSSpec item;
        memset(&pb, 0, sizeof pb);
        n[0] = 0;
        pb.hFileInfo.ioNamePtr = n;
        pb.hFileInfo.ioVRefNum = volume;
        pb.hFileInfo.ioDirID = dir;
        pb.hFileInfo.ioFDirIndex = 1;
        if (PBGetCatInfoSync(&pb) != noErr) return;
        item.vRefNum = volume;
        item.parID = dir;
        memcpy(item.name, n, n[0] + 1);
        if (pb.hFileInfo.ioFlAttrib & 0x10) {
            if (depth > 0) clear(pb.dirInfo.ioDrDirID, depth - 1);
        } else if (pb.hFileInfo.ioFlAttrib & 0x01) {
            FSpRstFLock(&item);
        }
        if (FSpDelete(&item) != noErr) return;
    }
}

static long valence(long dir)
{
    CInfoPBRec pb;
    Str255 n;
    n[0] = 0;
    memset(&pb, 0, sizeof pb);
    pb.hFileInfo.ioNamePtr = n;
    pb.hFileInfo.ioVRefNum = volume;
    pb.hFileInfo.ioDirID = dir;
    pb.hFileInfo.ioFDirIndex = -1;
    if (PBGetCatInfoSync(&pb) != noErr) return -1;
    return pb.dirInfo.ioDrNmFls;
}

int main(void)
{
    Str255 name;
    FSSpec s, t;
    short ref, other;
    long count, id, sub, mark;
    OSErr error;
    char text[200], longName[40];
    int i;

    pstr(name, "FileManagerWrites.txt");
    if (FSOpen(name, 0, &volume) == noErr) { FSClose(volume); return 1; }
    if (Create(name, 0, 'Grph', 'TEXT') != noErr) return 2;
    if (FSOpen(name, 0, &out) != noErr) return 3;

    if (FSMakeFSSpec(0, 0, (ConstStr255Param)"\0", &s) != noErr) return 4;
    volume = s.vRefNum;
    pstr(name, "GFWProbe");
    if (FSMakeFSSpec(0, 0, name, &s) != fnfErr) return 5;
    if (FSpDirCreate(&s, smSystemScript, &probeDir) != noErr) return 6;
    lastID = probeDir;

    /* Folders: the first made after the probe's folder, names, duplicates. */
    makeFolder("DirCreate Alpha", probeDir, "Alpha");
    makeFolder("DirCreate Beta", probeDir, "Beta");
    makeFolder("DirCreate Alpha again", probeDir, "Alpha");
    makeFolder("DirCreate alpha lower case", probeDir, "alpha");
    makeFolder("DirCreate empty name", probeDir, "");
    makeFolder("DirCreate colon in name", probeDir, "a:b");
    for (i = 0; i < 31; ++i) longName[i] = 'x';
    longName[31] = 0;
    makeFolder("DirCreate 31 bytes", probeDir, longName);
    longName[31] = 'x';
    longName[32] = 0;
    makeFolder("DirCreate 32 bytes", probeDir, longName);
    makeFolder("DirCreate in missing folder", 999999, "Nowhere");
    {
        FSSpec bad;
        long made = -1;
        bad.vRefNum = -1234;
        bad.parID = probeDir;
        pstr(bad.name, "BadVolume");
        error = FSpDirCreate(&bad, smSystemScript, &made);
        result("DirCreate on a bad volume", error);
    }
    if (FSMakeFSSpec(volume, probeDir, "\pAlpha", &t) != noErr) return 7;
    sub = lastID;
    info("Alpha", probeDir, "Alpha");
    sprintf(text, "probe valence %ld", valence(probeDir));
    line(text);

    /* Files: created with a type and creator, empty. */
    spec(&s, probeDir, "File1");
    result("Create File1", FSpCreate(&s, 'Grph', 'DATA', smSystemScript));
    info("File1", probeDir, "File1");
    result("Create File1 again", FSpCreate(&s, 'Grph', 'DATA', smSystemScript));
    spec(&s, probeDir, "file1");
    result("Create file1 lower case", FSpCreate(&s, 'Grph', 'DATA', smSystemScript));
    spec(&s, probeDir, "Alpha");
    result("Create over a folder", FSpCreate(&s, 'Grph', 'DATA', smSystemScript));
    spec(&s, probeDir, "");
    result("Create empty name", FSpCreate(&s, 'Grph', 'DATA', smSystemScript));
    spec(&s, probeDir, "a:b");
    result("Create colon in name", FSpCreate(&s, 'Grph', 'DATA', smSystemScript));
    spec(&s, 999999, "Nowhere");
    result("Create in missing folder", FSpCreate(&s, 'Grph', 'DATA', smSystemScript));
    {
        FSSpec through;
        spec(&through, probeDir, "File1");
        /* A file's ID is not a folder: parID names the file's own ID. */
        through.parID = 0;
        spec(&through, 0, "x");
        through.vRefNum = volume;
        result("Create with folder 0 and no path", FSpCreate(&through, 'Grph', 'DATA', smSystemScript));
        FSpDelete(&through);
    }
    sprintf(text, "probe valence after files %ld", valence(probeDir));
    line(text);

    /* Writing: the data fork's length, allocation and dates. */
    spec(&s, probeDir, "File1");
    if (FSpOpenDF(&s, fsRdWrPerm, &ref) != noErr) return 8;
    count = 10;
    error = FSWrite(ref, &count, "0123456789");
    sprintf(text, "FSWrite 10 -> %d count %ld", error, count);
    line(text);
    error = GetEOF(ref, &mark);
    sprintf(text, "GetEOF -> %d %ld", error, mark);
    line(text);
    result("SetEOF 5000", SetEOF(ref, 5000));
    GetEOF(ref, &mark);
    sprintf(text, "GetEOF after SetEOF 5000 -> %ld", mark);
    line(text);
    SetFPos(ref, fsFromStart, 100);
    {
        char buffer[4] = { 1, 1, 1, 1 };
        count = 4;
        FSRead(ref, &count, buffer);
        sprintf(text, "FSRead in the extension -> %d %d %d %d", buffer[0], buffer[1], buffer[2], buffer[3]);
        line(text);
    }
    result("SetEOF 3", SetEOF(ref, 3));
    GetFPos(ref, &mark);
    sprintf(text, "mark after SetEOF 3 -> %ld", mark);
    line(text);
    FSClose(ref);
    info("File1 after writes", probeDir, "File1");

    /* The resource fork is its own fork. */
    spec(&s, probeDir, "File1");
    if (FSpOpenRF(&s, fsRdWrPerm, &ref) != noErr) return 9;
    count = 4;
    error = FSWrite(ref, &count, "rsrc");
    sprintf(text, "FSWrite to the resource fork -> %d count %ld", error, count);
    line(text);
    FSClose(ref);
    info("File1 with a resource fork", probeDir, "File1");

    /* Open forks, locks. */
    spec(&s, probeDir, "File3");
    FSpCreate(&s, 'Grph', 'DATA', smSystemScript);
    FSpOpenDF(&s, fsRdPerm, &ref);
    result("Delete File3 while open", FSpDelete(&s));
    result("Rename File3 while open", FSpRename(&s, "\pFile3b"));
    FSClose(ref);
    spec(&s, probeDir, "File3b");
    result("Delete File3b after closing", FSpDelete(&s));
    spec(&s, probeDir, "File2");
    FSpCreate(&s, 'Grph', 'DATA', smSystemScript);
    result("SetFLock File2", FSpSetFLock(&s));
    info("File2 locked", probeDir, "File2");
    result("Delete File2 locked", FSpDelete(&s));
    result("Rename File2 locked", FSpRename(&s, "\pFile2b"));
    error = FSpOpenDF(&s, fsRdWrPerm, &ref);
    result("Open File2 locked for writing", error);
    result("RstFLock File2", FSpRstFLock(&s));
    result("RstFLock File2 again", FSpRstFLock(&s));
    result("Rename File2 to File2b", FSpRename(&s, "\pFile2b"));
    spec(&t, probeDir, "File2b");
    result("Rename File2 again (gone)", FSpRename(&s, "\pFile2c"));
    result("Rename File2b onto File1", FSpRename(&t, "\pFile1"));
    result("Rename File2b onto file1", FSpRename(&t, "\pfile1"));
    result("Rename File2b to the same name", FSpRename(&t, "\pFile2b"));
    result("Rename File2b to FILE2B (case only)", FSpRename(&t, "\pFILE2B"));
    spec(&t, probeDir, "FILE2B");
    info("FILE2B", probeDir, "FILE2B");
    result("Rename to an empty name", FSpRename(&t, "\p"));
    result("Rename to a colon name", FSpRename(&t, "\pa:b"));
    result("Rename to a 32 byte name", FSpRename(&t, (ConstStr255Param)"\040xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx"));
    result("Rename to a 31 byte name", FSpRename(&t, (ConstStr255Param)"\037yyyyyyyyyyyyyyyyyyyyyyyyyyyyyyy"));

    /* Moving between folders. */
    spec(&s, probeDir, "File1");
    spec(&t, sub, "File1");
    t.parID = sub;
    /* Beta's folder ID: look it up, since Alpha is sub. */
    {
        CInfoPBRec pb;
        Str255 n;
        long betaID;
        pstr(n, "Beta");
        memset(&pb, 0, sizeof pb);
        pb.hFileInfo.ioNamePtr = n;
        pb.hFileInfo.ioVRefNum = volume;
        pb.hFileInfo.ioDirID = probeDir;
        PBGetCatInfoSync(&pb);
        betaID = pb.dirInfo.ioDrDirID;
        spec(&t, probeDir, "Beta");
        result("CatMove File1 into Beta", FSpCatMove(&s, &t));
        sprintf(text, "Beta valence %ld, probe valence %ld", valence(betaID), valence(probeDir));
        line(text);
        info("File1 in Beta", betaID, "File1");
        spec(&s, betaID, "File1");
        spec(&t, probeDir, "Beta");
        result("CatMove File1 into the folder it is in", FSpCatMove(&s, &t));
        spec(&s, probeDir, "Dup");
        FSpCreate(&s, 'Grph', 'DATA', smSystemScript);
        spec(&s, betaID, "Dup");
        FSpCreate(&s, 'Grph', 'DATA', smSystemScript);
        spec(&s, probeDir, "Dup");
        spec(&t, probeDir, "Beta");
        result("CatMove Dup into Beta, which has a Dup", FSpCatMove(&s, &t));
        spec(&s, betaID, "File1");
        spec(&t, probeDir, "File1b");
        FSpCreate(&t, 'Grph', 'DATA', smSystemScript);
        result("CatMove File1 into a file", FSpCatMove(&s, &t));
        spec(&s, probeDir, "Beta");
        result("CatMove Beta into itself", FSpCatMove(&s, &s));
        spec(&t, probeDir, "Alpha");
        result("CatMove Beta into Alpha", FSpCatMove(&s, &t));
        sprintf(text, "Alpha valence %ld, probe valence %ld", valence(info_dir(probeDir, "Alpha")), valence(probeDir));
        line(text);
        spec(&s, probeDir, "Alpha");
        spec(&t, info_dir(probeDir, "Alpha"), "Beta");
        result("CatMove Alpha into its own Beta", FSpCatMove(&s, &t));
        spec(&s, probeDir, "Alpha");
        spec(&t, probeDir, "No Such Folder");
        result("CatMove Alpha into a missing folder", FSpCatMove(&s, &t));
    }

    /* Deleting folders. */
    spec(&s, probeDir, "Alpha");
    result("Delete Alpha with Beta in it", FSpDelete(&s));
    spec(&s, info_dir(probeDir, "Alpha"), "Beta");
    result("Delete Beta with Dup in it", FSpDelete(&s));
    spec(&s, info_dir(probeDir, "Alpha"), "Beta");
    spec(&t, info_dir(probeDir, "Alpha"), "Beta");
    spec(&s, probeDir, "Alpha");
    result("Delete Alpha with Beta still in it", FSpDelete(&s));
    result("Delete Alpha again", FSpDelete(&s));
    spec(&s, probeDir, "No Such Item");
    result("Delete a missing item", FSpDelete(&s));
    sprintf(text, "probe valence at the end %ld", valence(probeDir));
    line(text);

    clear(probeDir, 2);
    spec(&s, 0, "");
    {
        FSSpec probe;
        probe.vRefNum = volume;
        FSMakeFSSpec(volume, 2, "\pGFWProbe", &probe);
        FSpDelete(&probe);
    }
    line("done");
    FSClose(out);
    FlushVol(0, 0);
    (void)other; (void)id;
    return 0;
}
