/*
 * Captures the order an HFS volume lists a folder's items in: the catalog's
 * key order, which Graphite takes to be RelString's (case-insensitive,
 * diacritic-sensitive). It makes two folders next to itself, lists them with
 * indexed PBGetCatInfo, deletes them, and writes "CatalogOrder.bin". It
 * refuses to run if that file or either folder is already there.
 *
 * Folder "GCOBytes" gets a file for every one-byte name but NUL and the
 * colon; HFS refuses names equal to one already there. Folder "GCONames"
 * gets the names in `names` below.
 *
 * Format GCO1: four ASCII magic bytes, then for each folder a big-endian
 * 16-bit count and that many Pascal strings, in the order PBGetCatInfo
 * listed them.
 */
#include <Files.h>

static const unsigned char header[] = { 'G', 'C', 'O', '1' };
static short out;

static const char *const names[] = {
    "Read Me", "readme", "ReadMe2", "Zeta", "alpha", "Alpha Beta", "\216clair", "eclair",
    "Eclair2", "File10", "File2", "File 1", "a b", "a\312c", "\247 Notes", "~Tilde",
    "100", "20", "Z", "z\201", "\200z", "\330", "\377end",
};

static void pstr(Str255 to, const char *from)
{
    int n = 0;
    while (from[n] && n < 255) { to[n + 1] = (unsigned char)from[n]; ++n; }
    to[0] = (unsigned char)n;
}

static void put(const void *bytes, long count)
{
    FSWrite(out, &count, bytes);
}

/* Lists a folder with indexed PBGetCatInfo, writing its count and names. */
static OSErr list(short volume, long folder)
{
    static Str255 names[300];
    CInfoPBRec pb;
    unsigned short count = 0;
    unsigned char countBytes[2];
    short index;
    OSErr error = noErr;
    for (index = 1; index <= 300; ++index) {
        pb.hFileInfo.ioCompletion = 0;
        pb.hFileInfo.ioNamePtr = names[count];
        pb.hFileInfo.ioVRefNum = volume;
        pb.hFileInfo.ioDirID = folder;
        pb.hFileInfo.ioFDirIndex = index;
        error = PBGetCatInfoSync(&pb);
        if (error == fnfErr) { error = noErr; break; }
        if (error != noErr) return error;
        ++count;
    }
    countBytes[0] = count >> 8;
    countBytes[1] = count & 0xFF;
    put(countBytes, 2);
    for (index = 0; index < count; ++index) put(names[index], names[index][0] + 1);
    return error;
}

/* Deletes a folder's items, then the folder. */
static void removeFolder(short volume, long folder, FSSpec *spec)
{
    Str255 name;
    CInfoPBRec pb;
    FSSpec item;
    for (;;) {
        pb.hFileInfo.ioCompletion = 0;
        pb.hFileInfo.ioNamePtr = name;
        pb.hFileInfo.ioVRefNum = volume;
        pb.hFileInfo.ioDirID = folder;
        pb.hFileInfo.ioFDirIndex = 1;
        if (PBGetCatInfoSync(&pb) != noErr) break;
        if (FSMakeFSSpec(volume, folder, name, &item) != noErr || FSpDelete(&item) != noErr) break;
    }
    FSpDelete(spec);
}

int main(void)
{
    Str255 name;
    FSSpec spec, bytesSpec, namesSpec;
    long bytesFolder, namesFolder;
    short volume;
    int b, i;
    OSErr error;

    pstr(name, "CatalogOrder.bin");
    if (Create(name, 0, 'Grph', 'DATA') != noErr) return 1;
    if (FSOpen(name, 0, &out) != noErr) return 2;
    if (FSMakeFSSpec(0, 0, (ConstStr255Param)"\0", &spec) != noErr) return 3;
    volume = spec.vRefNum;

    pstr(name, "GCOBytes");
    if (FSMakeFSSpec(0, 0, name, &bytesSpec) != fnfErr) return 4;
    if (FSpDirCreate(&bytesSpec, smSystemScript, &bytesFolder) != noErr) return 5;
    pstr(name, "GCONames");
    if (FSMakeFSSpec(0, 0, name, &namesSpec) != fnfErr) return 6;
    if (FSpDirCreate(&namesSpec, smSystemScript, &namesFolder) != noErr) return 7;

    for (b = 1; b < 256; ++b) {
        if (b == ':') continue;
        name[0] = 1;
        name[1] = (unsigned char)b;
        if (FSMakeFSSpec(volume, bytesFolder, name, &spec) == fnfErr)
            FSpCreate(&spec, 'Grph', 'DATA', smSystemScript);
    }
    for (i = 0; i < (int)(sizeof(names) / sizeof(names[0])); ++i) {
        pstr(name, names[i]);
        if (FSMakeFSSpec(volume, namesFolder, name, &spec) == fnfErr)
            FSpCreate(&spec, 'Grph', 'DATA', smSystemScript);
    }

    put(header, sizeof(header));
    error = list(volume, bytesFolder);
    if (error == noErr) error = list(volume, namesFolder);
    removeFolder(volume, bytesFolder, &bytesSpec);
    removeFolder(volume, namesFolder, &namesSpec);
    FSClose(out);
    return error == noErr ? 0 : 8;
}
