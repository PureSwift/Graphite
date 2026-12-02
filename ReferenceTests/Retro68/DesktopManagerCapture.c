/*
 * Captures what the Desktop Manager says of a volume's desktop database:
 * PBDTGetPath for the volumes mounted and for bad volumes, and, through the
 * reference number it gives, PBDTGetAPPL, PBDTGetIcon, PBDTGetIconInfo and
 * PBDTGetComment for the Finder's creator and for one nobody has.
 *
 * It only reads. It writes its results as text lines to "DesktopManager.txt"
 * in its own folder, and refuses to run if that is already there. Values that
 * differ from machine to machine are recorded as set or nil.
 */
#include <Files.h>
#include <stdio.h>
#include <string.h>

static short out;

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

static void code(char *to, unsigned long value)
{
    int i;
    for (i = 0; i < 4; ++i) {
        unsigned char c = (unsigned char)(value >> (24 - 8 * i));
        to[i] = (c >= 32 && c < 127) ? (char)c : '?';
    }
    to[4] = 0;
}

static void clear(DTPBRec *pb)
{
    memset(pb, 0, sizeof *pb);
}

/* One PBDTGetPath: the result and what it says. Returns the reference number. */
static short getPath(const char *label, short vRef, ConstStr255Param name)
{
    DTPBRec pb;
    OSErr error;
    char text[200];
    clear(&pb);
    pb.ioNamePtr = (StringPtr)name;
    pb.ioVRefNum = vRef;
    pb.ioDTRefNum = -7777;
    error = PBDTGetPath(&pb);
    sprintf(text, "%s -> %d refnum %s", label, error,
            pb.ioDTRefNum == -7777 ? "untouched" : (pb.ioDTRefNum > 0 ? "positive" : (pb.ioDTRefNum == 0 ? "zero" : "negative")));
    line(text);
    return error == noErr ? pb.ioDTRefNum : 0;
}

int main(void)
{
    Str255 name, volName;
    FSSpec s;
    short vRef, dt, dtAgain, i, index;
    HVolumeParam v;
    DTPBRec pb;
    OSErr error;
    char text[300], a[5], b[5];
    Str255 noName;
    static const unsigned long creators[] = { 'MACS', 'zzzz' };
    static const char *creatorNames[] = { "MACS", "zzzz" };
    int c;

    pstr(name, "DesktopManager.txt");
    if (FSOpen(name, 0, &vRef) == noErr) { FSClose(vRef); return 1; }
    if (Create(name, 0, 'Grph', 'TEXT') != noErr) return 2;
    if (FSOpen(name, 0, &out) != noErr) return 3;
    noName[0] = 0;

    if (FSMakeFSSpec(0, 0, noName, &s) != noErr) return 4;
    vRef = s.vRefNum;

    /* PBDTGetPath: by number, by the default volume, by a name, and refused. */
    dt = getPath("GetPath startup volume", vRef, noName);
    dtAgain = getPath("GetPath startup volume again", vRef, noName);
    sprintf(text, "GetPath twice gives %s", dt == dtAgain ? "the same reference number" : "two reference numbers");
    line(text);
    getPath("GetPath volume 0", 0, noName);
    memset(&v, 0, sizeof v);
    volName[0] = 0;
    v.ioNamePtr = volName;
    v.ioVRefNum = vRef;
    PBHGetVInfoSync((HParmBlkPtr)&v);
    {
        Str255 withColon;
        memcpy(withColon, volName, volName[0] + 1);
        withColon[++withColon[0]] = ':';
        getPath("GetPath by name with colon", 0, withColon);
        getPath("GetPath by name without colon", 0, volName);
    }
    getPath("GetPath by -1234", -1234, noName);
    getPath("GetPath by 99", 99, noName);
    for (i = 1; i <= 3; ++i) {
        short ref;
        memset(&v, 0, sizeof v);
        volName[0] = 0;
        v.ioNamePtr = volName;
        v.ioVolIndex = i;
        error = PBHGetVInfoSync((HParmBlkPtr)&v);
        sprintf(text, "mounted volume %d -> %d", i, error);
        line(text);
        if (error != noErr) continue;
        ref = v.ioVRefNum;
        sprintf(text, "mounted volume %d GetPath", i);
        dtAgain = getPath(text, ref, noName);
        sprintf(text, "mounted volume %d same reference number as the startup volume's: %s", i, dtAgain == dt ? "yes" : "no");
        line(text);
    }

    /* The startup volume's desktop database, by the reference number. */
    for (c = 0; c < 2; ++c) {
        code(a, creators[c]);
        for (index = 0; index <= 2; ++index) {
            Str255 found;
            clear(&pb);
            found[0] = 0;
            pb.ioDTRefNum = dt;
            pb.ioFileCreator = creators[c];
            pb.ioIndex = index;
            pb.ioNamePtr = found;
            error = PBDTGetAPPLSync(&pb);
            sprintf(text, "GetAPPL %s index %d -> %d name length %d parent %s", creatorNames[c], index, error,
                    found[0], pb.ioAPPLParID ? "set" : "nil");
            line(text);
        }
        for (index = 1; index <= 4; ++index) {
            unsigned char buffer[300];
            memset(buffer, 0xAA, sizeof buffer);
            clear(&pb);
            pb.ioDTRefNum = dt;
            pb.ioFileCreator = creators[c];
            pb.ioFileType = 'APPL';
            pb.ioIconType = (SignedByte)index;
            pb.ioDTBuffer = (Ptr)buffer;
            pb.ioDTReqCount = sizeof buffer;
            error = PBDTGetIconSync(&pb);
            sprintf(text, "GetIcon %s type %d -> %d act %ld", creatorNames[c], index, error, pb.ioDTActCount);
            line(text);
        }
        for (index = 0; index <= 2; ++index) {
            clear(&pb);
            pb.ioDTRefNum = dt;
            pb.ioFileCreator = creators[c];
            pb.ioIndex = index;
            error = PBDTGetIconInfoSync(&pb);
            code(b, pb.ioFileType);
            sprintf(text, "GetIconInfo %s index %d -> %d file type %s icon type %d", creatorNames[c], index, error,
                    error == noErr ? b : "-", error == noErr ? pb.ioIconType : 0);
            line(text);
        }
    }

    /* Comments: of this very file, and of one that isn't there. */
    {
        unsigned char buffer[256];
        Str255 own;
        pstr(own, "DesktopManager.txt");
        memset(buffer, 0xAA, sizeof buffer);
        clear(&pb);
        pb.ioDTRefNum = dt;
        pb.ioNamePtr = own;
        pb.ioDirID = s.parID;
        pb.ioDTBuffer = (Ptr)buffer;
        error = PBDTGetCommentSync(&pb);
        sprintf(text, "GetComment own file -> %d act %ld", error, pb.ioDTActCount);
        line(text);
        pstr(own, "No Such File");
        clear(&pb);
        pb.ioDTRefNum = dt;
        pb.ioNamePtr = own;
        pb.ioDirID = s.parID;
        pb.ioDTBuffer = (Ptr)buffer;
        error = PBDTGetCommentSync(&pb);
        sprintf(text, "GetComment missing file -> %d act %ld", error, pb.ioDTActCount);
        line(text);
    }

    /* A reference number that is no desktop database's. */
    clear(&pb);
    pb.ioDTRefNum = 999;
    pb.ioFileCreator = 'MACS';
    error = PBDTGetAPPLSync(&pb);
    sprintf(text, "GetAPPL by reference number 999 -> %d", error);
    line(text);
    clear(&pb);
    pb.ioDTRefNum = 0;
    pb.ioFileCreator = 'MACS';
    error = PBDTGetAPPLSync(&pb);
    sprintf(text, "GetAPPL by reference number 0 -> %d", error);
    line(text);

    line("done");
    FSClose(out);
    FlushVol(0, 0);
    return 0;
}
