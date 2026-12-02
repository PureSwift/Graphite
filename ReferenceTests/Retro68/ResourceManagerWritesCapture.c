/*
 * Captures how the Resource Manager changes resource files: FSpCreateResFile,
 * FSpOpenResFile, AddResource, ChangedResource, WriteResource, RemoveResource,
 * SetResInfo, SetResAttrs, DetachResource, UpdateResFile and CloseResFile, and
 * what ResError says after each, with the file reopened to see what was kept.
 *
 * It works in a folder "GRWProbe" it makes in its own folder, removes it
 * afterwards, and writes its results as text lines to "ResourceManagerWrites.txt".
 * It refuses to run if either is already there.
 */
#include <Files.h>
#include <Memory.h>
#include <Resources.h>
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

static void spec(FSSpec *s, const char *name)
{
    s->vRefNum = volume;
    s->parID = probeDir;
    pstr(s->name, name);
}

/* "label -> ResError" */
static void res(const char *label)
{
    char text[200];
    sprintf(text, "%s -> %d", label, ResError());
    line(text);
}

static void value(const char *label, long v)
{
    char text[200];
    sprintf(text, "%s -> %ld", label, v);
    line(text);
}

static void yesno(const char *label, int yes)
{
    char text[200];
    sprintf(text, "%s -> %s", label, yes ? "yes" : "no");
    line(text);
}

/* The fork lengths of a file in the probe folder. */
static void forks(const char *label, const char *name)
{
    CInfoPBRec pb;
    Str255 n;
    char text[200];
    OSErr error;
    pstr(n, name);
    memset(&pb, 0, sizeof pb);
    pb.hFileInfo.ioNamePtr = n;
    pb.hFileInfo.ioVRefNum = volume;
    pb.hFileInfo.ioDirID = probeDir;
    error = PBGetCatInfoSync(&pb);
    if (error) { sprintf(text, "%s: PBGetCatInfo -> %d", label, error); }
    else sprintf(text, "%s: dataLen %ld rsrcLen %ld", label, pb.hFileInfo.ioFlLgLen, pb.hFileInfo.ioFlRLgLen);
    line(text);
}

/* The resources of a type in the current file, by index: their IDs. */
static void listing(const char *label, ResType type)
{
    char text[300];
    char part[20];
    short count = Count1Resources(type), i;
    sprintf(text, "%s:", label);
    for (i = 1; i <= count; ++i) {
        Handle h = Get1IndResource(type, i);
        short id;
        ResType t;
        Str255 name;
        if (!h) { strcat(text, " nil"); continue; }
        GetResInfo(h, &id, &t, name);
        sprintf(part, " %d", id);
        strcat(text, part);
    }
    line(text);
}

static void types(const char *label)
{
    char text[300];
    short count = Count1Types(), i;
    sprintf(text, "%s: %d types:", label, count);
    for (i = 1; i <= count; ++i) {
        ResType t;
        char part[8];
        Get1IndType(&t, i);
        memcpy(part, &t, 4);
        part[4] = ' ';
        part[5] = 0;
        strcat(text, part);
    }
    line(text);
}

static void infoOf(const char *label, Handle h)
{
    char text[300];
    short id = -999;
    ResType type = 0;
    Str255 name;
    char t[5];
    name[0] = 0;
    GetResInfo(h, &id, &type, name);
    memcpy(t, &type, 4);
    t[4] = 0;
    name[name[0] + 1] = 0;
    sprintf(text, "%s: ResError %d id %d type '%s' name '%s' attrs %02X size %ld", label, ResError(), id, t,
            (char *)name + 1, GetResAttrs(h), GetHandleSize(h));
    line(text);
}

static Handle make(const char *bytes)
{
    long n = strlen(bytes);
    Handle h = NewHandle(n);
    memcpy(*h, bytes, n);
    return h;
}

static void contents(const char *label, Handle h)
{
    char text[200];
    long n = GetHandleSize(h);
    long i;
    char hex[3];
    sprintf(text, "%s: %ld bytes", label, n);
    for (i = 0; i < n && i < 16; ++i) {
        sprintf(hex, "%02X", (unsigned char)(*h)[i]);
        strcat(text, i == 0 ? " " : "");
        strcat(text, hex);
    }
    line(text);
}

int main(void)
{
    FSSpec s, file;
    Str255 name;
    short ref, ref2, ref3, id;
    Handle h, h2, h3, found;
    ResType type;
    char text[300];

    pstr(name, "ResourceManagerWrites.txt");
    if (FSOpen(name, 0, &volume) == noErr) { FSClose(volume); return 1; }
    if (Create(name, 0, 'Grph', 'TEXT') != noErr) return 2;
    if (FSOpen(name, 0, &out) != noErr) return 3;

    if (FSMakeFSSpec(0, 0, (ConstStr255Param)"\0", &s) != noErr) return 4;
    volume = s.vRefNum;
    pstr(name, "GRWProbe");
    if (FSMakeFSSpec(0, 0, name, &s) != fnfErr) return 5;
    if (FSpDirCreate(&s, smSystemScript, &probeDir) != noErr) return 6;

    /* A file of resources made, and made again; a file with no resource fork. */
    spec(&file, "R1");
    FSpCreateResFile(&file, 'Grph', 'rsrc', smSystemScript);
    res("CreateResFile R1");
    forks("R1 made", "R1");
    FSpCreateResFile(&file, 'Grph', 'rsrc', smSystemScript);
    res("CreateResFile R1 again");
    spec(&s, "Plain");
    FSpCreate(&s, 'Grph', 'DATA', smSystemScript);
    ref = FSpOpenResFile(&s, fsRdWrPerm);
    sprintf(text, "OpenResFile on a file with no resource fork -> %s ResError %d", ref == -1 ? "-1" : "refnum", ResError());
    line(text);
    spec(&s, "Missing");
    ref = FSpOpenResFile(&s, fsRdWrPerm);
    sprintf(text, "OpenResFile on a file that is not there -> %s ResError %d", ref == -1 ? "-1" : "refnum", ResError());
    line(text);

    /* Opened, and opened again. */
    ref = FSpOpenResFile(&file, fsRdWrPerm);
    yesno("OpenResFile R1 for writing gives a refnum", ref > 0);
    res("OpenResFile R1 for writing");
    yesno("CurResFile is R1", CurResFile() == ref);
    ref2 = FSpOpenResFile(&file, fsRdWrPerm);
    yesno("OpenResFile R1 again gives the same refnum", ref2 == ref);
    sprintf(text, "Count1Types in a new file -> %d", Count1Types());
    line(text);

    /* Adding. */
    h = make("hello");
    AddResource(h, 'TEXT', 128, "\pfirst");
    res("AddResource TEXT 128");
    infoOf("TEXT 128 added", h);
    yesno("HomeResFile of it is R1", HomeResFile(h) == ref);
    found = Get1Resource('TEXT', 128);
    yesno("Get1Resource TEXT 128 is the handle added", found == h);
    sprintf(text, "Count1Resources TEXT -> %d", Count1Resources('TEXT'));
    line(text);
    h2 = make("again");
    AddResource(h2, 'TEXT', 128, "\pdup");
    res("AddResource TEXT 128 again");
    yesno("The refused handle is no resource", HomeResFile(h2) == -1);
    res("HomeResFile of it");
    AddResource(h, 'TEXT', 129, "\pwhat");
    res("AddResource of a handle that is a resource");
    ChangedResource(h2);
    res("ChangedResource of a handle that is no resource");
    WriteResource(h2);
    res("WriteResource of a handle that is no resource");
    RemoveResource(h2);
    res("RemoveResource of a handle that is no resource");
    AddResource(h2, 'TEXT', 129, "\p");
    res("AddResource TEXT 129 with an empty name");
    AddResource(make("str"), 'STR ', 128, "\p");
    res("AddResource STR 128");
    AddResource(make("third"), 'TEXT', 130, "\pthird");
    res("AddResource TEXT 130");
    types("Types after adding");
    listing("TEXT IDs by index", 'TEXT');
    {
        short unique = Unique1ID('TEXT');
        yesno("Unique1ID TEXT is 128 or more and not taken", unique >= 128 && Get1Resource('TEXT', unique) == 0);
    }
    id = Get1Resource('TEXT', 4444) == 0;
    res("Get1Resource TEXT 4444");

    /* Not on disk until updated. */
    forks("R1 before an update", "R1");
    SetHandleSize(h, 10);
    memcpy(*h, "world!1234", 10);
    ChangedResource(h);
    res("ChangedResource TEXT 128");
    WriteResource(h);
    res("WriteResource TEXT 128");
    sprintf(text, "GetResourceSizeOnDisk TEXT 128 -> %ld", GetResourceSizeOnDisk(h));
    line(text);
    UpdateResFile(ref);
    res("UpdateResFile");
    forks("R1 after an update", "R1");

    /* Closed, and read back read-only. */
    CloseResFile(ref);
    res("CloseResFile");
    ref = FSpOpenResFile(&file, fsRdPerm);
    yesno("OpenResFile R1 read-only gives a refnum", ref > 0);
    types("Types read back");
    listing("TEXT IDs read back", 'TEXT');
    h = Get1Resource('TEXT', 128);
    infoOf("TEXT 128 read back", h);
    contents("TEXT 128 contents", h);
    h = Get1Resource('TEXT', 130);
    infoOf("TEXT 130 read back", h);
    h3 = make("nope");
    AddResource(h3, 'TEXT', 500, "\pro");
    res("AddResource to a read-only file");
    h = Get1Resource('TEXT', 128);
    SetHandleSize(h, 3);
    ChangedResource(h);
    res("ChangedResource in a read-only file");
    WriteResource(h);
    res("WriteResource in a read-only file");
    SetResInfo(h, 128, "\pnew");
    res("SetResInfo in a read-only file");
    RemoveResource(h);
    res("RemoveResource in a read-only file");
    SetResAttrs(h, resPurgeable);
    res("SetResAttrs in a read-only file");
    infoOf("TEXT 128 after those", h);
    CloseResFile(ref);

    /* Attributes, ID and name changes, protection. */
    ref = FSpOpenResFile(&file, fsRdWrPerm);
    h = Get1Resource('TEXT', 128);
    SetResAttrs(h, resPurgeable | resLocked);
    res("SetResAttrs purgeable and locked");
    infoOf("TEXT 128 after SetResAttrs", h);
    ChangedResource(h);
    UpdateResFile(ref);
    CloseResFile(ref);
    ref = FSpOpenResFile(&file, fsRdWrPerm);
    h = Get1Resource('TEXT', 128);
    infoOf("TEXT 128 attrs on disk", h);
    SetResAttrs(h, 0);
    SetResInfo(h, 200, "\prenamed");
    res("SetResInfo TEXT 128 to 200 renamed");
    yesno("TEXT 128 is gone", Get1Resource('TEXT', 128) == 0);
    yesno("TEXT 200 is the handle", Get1Resource('TEXT', 200) == h);
    infoOf("TEXT 200", h);
    SetResInfo(h, 130, "\pclash");
    res("SetResInfo to an ID that is taken");
    SetResInfo(h, 200, "\p");
    res("SetResInfo to an empty name");
    infoOf("TEXT 200 with no name", h);
    SetResAttrs(h, resProtected);
    res("SetResAttrs protected");
    ChangedResource(h);
    res("ChangedResource a protected resource");
    WriteResource(h);
    res("WriteResource a protected resource");
    RemoveResource(h);
    res("RemoveResource a protected resource");
    SetResInfo(h, 201, "\px");
    res("SetResInfo a protected resource");
    SetResAttrs(h, 0);
    res("SetResAttrs clears protection");
    ChangedResource(h);
    res("ChangedResource after that");
    UpdateResFile(ref);
    listing("TEXT IDs after changes", 'TEXT');

    /* Detached and removed. */
    h = Get1Resource('TEXT', 129);
    DetachResource(h);
    res("DetachResource TEXT 129");
    yesno("The detached handle's home is none", HomeResFile(h) == -1);
    res("HomeResFile of it");
    sprintf(text, "Count1Resources TEXT after detach -> %d", Count1Resources('TEXT'));
    line(text);
    sprintf(text, "GetHandleSize of the detached handle -> %ld", GetHandleSize(h));
    line(text);
    ChangedResource(h);
    res("ChangedResource a detached handle");
    h2 = Get1Resource('TEXT', 129);
    yesno("Get1Resource TEXT 129 after a detach is a new handle", h2 != 0 && h2 != h);
    infoOf("TEXT 129 again", h2);
    ReleaseResource(h2);
    res("ReleaseResource TEXT 129");
    h2 = Get1Resource('TEXT', 130);
    RemoveResource(h2);
    res("RemoveResource TEXT 130");
    infoOf("TEXT 130 after RemoveResource", h2);
    yesno("TEXT 130 is gone", Get1Resource('TEXT', 130) == 0);
    sprintf(text, "Count1Resources TEXT after remove -> %d", Count1Resources('TEXT'));
    line(text);
    yesno("The removed handle's home is none", HomeResFile(h2) == -1);
    ReleaseResource(h2);
    res("ReleaseResource a removed handle");
    ReleaseResource(h3);
    res("ReleaseResource a handle that is no resource");
    UpdateResFile(ref);
    forks("R1 after removal", "R1");
    CloseResFile(ref);
    ref = FSpOpenResFile(&file, fsRdPerm);
    listing("TEXT IDs on disk", 'TEXT');
    types("Types on disk");
    CloseResFile(ref);

    /* A detached handle added to a second file: the usual way to copy. */
    spec(&s, "R2");
    FSpCreateResFile(&s, 'Grph', 'rsrc', smSystemScript);
    ref3 = FSpOpenResFile(&s, fsRdWrPerm);
    AddResource(h, 'TEXT', 300, "\pcopy");
    res("AddResource a detached handle to R2");
    infoOf("TEXT 300 in R2", h);
    yesno("HomeResFile is R2", HomeResFile(h) == ref3);
    UseResFile(0x4321);
    res("UseResFile a refnum that is no file");
    UpdateResFile(0x4321);
    res("UpdateResFile a refnum that is no file");
    CloseResFile(0x4321);
    res("CloseResFile a refnum that is no file");
    yesno("CurResFile is still R2", CurResFile() == ref3);
    CloseResFile(ref3);
    res("CloseResFile R2 writes the change");
    forks("R2 after CloseResFile", "R2");

    /* Closing writes without an update, and CreateResFile on a file with a data fork. */
    spec(&s, "R3");
    FSpCreate(&s, 'Grph', 'DATA', smSystemScript);
    FSpCreateResFile(&s, 'Grph', 'rsrc', smSystemScript);
    res("CreateResFile on a file with no resource fork");
    ref3 = FSpOpenResFile(&s, fsRdWrPerm);
    AddResource(make("kept"), 'TEXT', 1, "\p");
    CloseResFile(ref3);
    ref3 = FSpOpenResFile(&s, fsRdPerm);
    listing("R3 after close without update", 'TEXT');
    CloseResFile(ref3);

    /* The order of types and of IDs, in memory and on disk. */
    spec(&s, "R4");
    FSpCreateResFile(&s, 'Grph', 'rsrc', smSystemScript);
    ref3 = FSpOpenResFile(&s, fsRdWrPerm);
    AddResource(make("m"), 'MMMM', 1, "\p");
    AddResource(make("a"), 'AAAA', 1, "\p");
    AddResource(make("z"), 'ZZZZ', 1, "\p");
    AddResource(make("a"), 'MMMM', 300, "\p");
    AddResource(make("b"), 'MMMM', 100, "\p");
    AddResource(make("c"), 'MMMM', 200, "\p");
    types("R4 types in memory");
    listing("R4 MMMM IDs in memory", 'MMMM');
    UpdateResFile(ref3);
    types("R4 types after an update");
    listing("R4 MMMM IDs after an update", 'MMMM');
    CloseResFile(ref3);
    ref3 = FSpOpenResFile(&s, fsRdPerm);
    types("R4 types on disk");
    listing("R4 MMMM IDs on disk", 'MMMM');
    CloseResFile(ref3);

    /* Fork lengths as resources come and go. */
    spec(&s, "R5");
    FSpCreateResFile(&s, 'Grph', 'rsrc', smSystemScript);
    forks("R5 empty", "R5");
    ref3 = FSpOpenResFile(&s, fsRdWrPerm);
    AddResource(make("hello"), 'TEXT', 128, "\p");
    forks("R5 after AddResource, no update", "R5");
    UpdateResFile(ref3);
    forks("R5 one resource of 5 bytes", "R5");
    AddResource(make("abc"), 'STR ', 128, "\pn");
    UpdateResFile(ref3);
    forks("R5 two resources", "R5");
    h = Get1Resource('TEXT', 128);
    SetHandleSize(h, 50);
    ChangedResource(h);
    UpdateResFile(ref3);
    forks("R5 first grown to 50 bytes", "R5");
    SetHandleSize(h, 5);
    ChangedResource(h);
    UpdateResFile(ref3);
    forks("R5 first shrunk to 5 bytes", "R5");
    RemoveResource(h);
    UpdateResFile(ref3);
    forks("R5 first removed", "R5");
    CloseResFile(ref3);

    /* Cleanup: the probe's own folder, one level of files. */
    {
        int k;
        const char *names[] = { "R1", "R2", "R3", "R4", "R5", "Plain" };
        for (k = 0; k < 6; ++k) {
            spec(&s, names[k]);
            FSpDelete(&s);
        }
        spec(&s, "");
        FSMakeFSSpec(volume, 0, "\pGRWProbe", &s);
        FSpDelete(&s);
    }
    line("done");
    FSClose(out);
    return 0;
}
