/*
 * Captures File Manager behavior that Graphite's SnapshotCatalog follows:
 * how FSMakeFSSpec resolves names and partial pathnames, and what opening a
 * locked file's fork returns for each permission.
 *
 * It works in a folder "GFMProbe" it makes in its own folder, removes it
 * afterwards, and writes its results as text lines to "FileManager.txt".
 * It refuses to run if either is already there.
 */
#include <Files.h>

static short out;
static short volume;
static long probeDir, subDir;
static Str255 volumeName;

static void pstr(Str255 to, const char *from)
{
    int n = 0;
    while (from[n] && n < 255) { to[n + 1] = (unsigned char)from[n]; ++n; }
    to[0] = (unsigned char)n;
}

static void put(const char *text)
{
    long count = 0;
    while (text[count]) ++count;
    FSWrite(out, &count, text);
}

static void putNumber(long value)
{
    char digits[16];
    int i = 15;
    unsigned long magnitude = value < 0 ? -(unsigned long)value : (unsigned long)value;
    digits[i] = 0;
    do { digits[--i] = '0' + magnitude % 10; magnitude /= 10; } while (magnitude);
    if (value < 0) digits[--i] = '-';
    put(digits + i);
}

static void putPascal(const unsigned char *name)
{
    long count = name[0];
    put("'");
    FSWrite(out, &count, name + 1);
    put("'");
}

/* A folder ID as the probe knows it, so captures compare across machines. */
static void putDir(long id)
{
    if (id == probeDir) put("probe");
    else if (id == subDir) put("sub");
    else if (id == 2) put("root");
    else if (id == 1) put("rootParent");
    else putNumber(id);
}

static void makeSpec(const char *label, long dir, const char *name)
{
    Str255 text;
    FSSpec spec;
    OSErr error;
    pstr(text, name);
    spec.parID = -7;
    spec.name[0] = 0;
    error = FSMakeFSSpec(volume, dir, text, &spec);
    put(label);
    put(" ");
    putNumber(error);
    if (error == noErr || error == fnfErr) {
        put(" parent ");
        putDir(spec.parID);
        put(" name ");
        putPascal(spec.name);
    }
    put("\r");
}

static void openLocked(const char *label, FSSpec *spec, SInt8 permission)
{
    short ref = 0;
    OSErr error = FSpOpenDF(spec, permission, &ref);
    put(label);
    put(" ");
    putNumber(error);
    if (error == noErr) {
        char byte = 'x';
        long count = 1;
        put(" write ");
        putNumber(FSWrite(ref, &count, &byte));
        put(" close ");
        putNumber(FSClose(ref));
    }
    put("\r");
}

int main(void)
{
    Str255 name;
    FSSpec spec, file;
    long count;
    short first, second, again;
    OSErr error;
    char longName[33];
    int i;

    pstr(name, "FileManager.txt");
    if (Create(name, 0, 'ttxt', 'TEXT') != noErr) return 1;
    if (FSOpen(name, 0, &out) != noErr) return 2;

    /* The folder this runs in, by real volume and folder ID. */
    if (FSMakeFSSpec(0, 0, (ConstStr255Param)"\0", &spec) != noErr) return 4;
    volume = spec.vRefNum;
    if (FSMakeFSSpec(volume, 2, (ConstStr255Param)"\0", &spec) != noErr) return 5;
    for (i = 0; i <= spec.name[0]; ++i) volumeName[i] = spec.name[i];
    put("volume_spec parent ");
    putDir(spec.parID);
    put("\r");

    pstr(name, "GFMProbe");
    if (FSMakeFSSpec(0, 0, name, &spec) != fnfErr) return 6;
    if (FSpDirCreate(&spec, smSystemScript, &probeDir) != noErr) return 7;
    pstr(name, "Sub");
    if (FSMakeFSSpec(volume, probeDir, name, &spec) != fnfErr) return 8;
    if (FSpDirCreate(&spec, smSystemScript, &subDir) != noErr) return 9;
    pstr(name, "CaseProbe");
    if (FSMakeFSSpec(volume, probeDir, name, &file) != fnfErr) return 10;
    if (FSpCreate(&file, 'Grph', 'DATA', smSystemScript) != noErr) return 11;
    if (FSpOpenDF(&file, fsRdWrPerm, &first) != noErr) return 12;
    count = 3;
    FSWrite(first, &count, "abc");
    FSClose(first);

    /* Names: the catalog's spelling or the caller's, and partial paths. */
    makeSpec("exact", probeDir, "CaseProbe");
    makeSpec("other_case", probeDir, "caseprobe");
    makeSpec("missing", probeDir, "No Such File");
    makeSpec("missing_case_folder", probeDir, "sub");
    makeSpec("empty_name", probeDir, "");
    makeSpec("relative", probeDir, ":Sub");
    makeSpec("relative_trailing", probeDir, ":Sub:");
    makeSpec("no_leading_colon", probeDir, "Sub:");
    makeSpec("up", subDir, "::CaseProbe");
    makeSpec("up_to_folder", subDir, "::");
    makeSpec("through_file", probeDir, ":CaseProbe:x");
    makeSpec("trailing_on_file", probeDir, ":CaseProbe:");
    makeSpec("missing_folder", probeDir, ":Nowhere:x");
    makeSpec("missing_trailing", probeDir, ":Nowhere:");
    makeSpec("above_root", 2, "::x");
    makeSpec("bad_directory", 0x7FFFFF00, "x");
    makeSpec("root_parent_empty", 1, "");
    makeSpec("root_parent_other", 1, "No Such Volume");
    {
        char text[300];
        int n = 0;
        for (i = 1; i <= volumeName[0]; ++i) text[n++] = volumeName[i];
        text[n] = 0;
        makeSpec("root_parent_volume", 1, text);
        text[n++] = ':';
        text[n] = 0;
        makeSpec("full_volume", 0x7FFFFF00, text);
        {
            const char *rest = "GFMProbe:caseprobe";
            int r = 0;
            while (rest[r]) text[n++] = rest[r++];
            text[n] = 0;
        }
        makeSpec("full_path", 0x7FFFFF00, text);
    }
    makeSpec("full_other_volume", probeDir, "No Such Volume:x");
    for (i = 0; i < 32; ++i) longName[i] = 'A';
    longName[32] = 0;
    makeSpec("name_32", probeDir, longName);
    longName[31] = 0;
    makeSpec("name_31", probeDir, longName);

    /* Two read-only opens of one fork, and whether a closed number returns. */
    error = FSpOpenDF(&file, fsRdPerm, &first);
    put("open_read_1 ");
    putNumber(error);
    put("\r");
    error = FSpOpenDF(&file, fsRdPerm, &second);
    put("open_read_2 ");
    putNumber(error);
    put(" distinct ");
    putNumber(first != second);
    put("\r");
    FSClose(first);
    error = FSpOpenDF(&file, fsRdPerm, &again);
    put("reopen ");
    putNumber(error);
    put(" same_reference ");
    putNumber(again == first);
    put("\r");
    FSClose(again);
    FSClose(second);

    /* A locked file, the nearest a writable volume has to a read-only one. */
    put("lock ");
    putNumber(FSpSetFLock(&file));
    put("\r");
    openLocked("locked_cur", &file, fsCurPerm);
    openLocked("locked_read", &file, fsRdPerm);
    openLocked("locked_write", &file, fsWrPerm);
    openLocked("locked_readwrite", &file, fsRdWrPerm);
    openLocked("locked_shared", &file, fsRdWrShPerm);
    {
        short ref = 0;
        put("locked_resource_write ");
        putNumber(FSpOpenRF(&file, fsRdWrPerm, &ref));
        put("\r");
        if (ref) FSClose(ref);
    }

    FSpRstFLock(&file);
    FSpDelete(&file);
    pstr(name, "Sub");
    FSMakeFSSpec(volume, probeDir, name, &spec);
    FSpDelete(&spec);
    pstr(name, "GFMProbe");
    FSMakeFSSpec(0, 0, name, &spec);
    put("cleanup ");
    putNumber(FSpDelete(&spec));
    put("\r");
    FSClose(out);
    return 0;
}
