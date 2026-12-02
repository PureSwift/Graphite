/*
 * Captures what PBHGetVolParms says of a volume: the version and attributes
 * in its GetVolParmsInfoBuffer, how much of the buffer it fills for each
 * ioReqCount, and what it does for a bad volume, a volume by index and a
 * volume by name.
 *
 * Writes its results as text lines to "VolumeParms.txt" in its own folder,
 * and refuses to run if that is already there. Values that differ from
 * machine to machine (the server address, the volume's handle) are recorded
 * as tests.
 */
#include <Files.h>
#include <OSUtils.h>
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

/* One call: the result, how many bytes it says it wrote, and the buffer's fields. */
static void parms(const char *label, short vRefNum, short index, ConstStr255Param name, long request)
{
    HParamBlockRec pb;
    unsigned char buffer[64];
    OSErr error;
    char text[400];
    long i, filled = 0;

    memset(buffer, 0xAA, sizeof buffer);
    memset(&pb, 0, sizeof pb);
    pb.ioParam.ioNamePtr = (StringPtr)name;
    pb.ioParam.ioVRefNum = vRefNum;
    pb.ioParam.ioBuffer = (Ptr)buffer;
    pb.ioParam.ioReqCount = request;
    pb.ioParam.ioActCount = -7;
    (void)index;
    error = PBHGetVolParmsSync(&pb);
    for (i = 0; i < (long)sizeof buffer; ++i) if (buffer[i] != 0xAA) filled = i + 1;
    sprintf(text, "%s -> %d act %ld touched %ld", label, error, pb.ioParam.ioActCount, filled);
    line(text);
    if (error == noErr) {
        GetVolParmsInfoBuffer *g = (GetVolParmsInfoBuffer *)buffer;
        sprintf(text, "%s version %d", label, g->vMVersion);
        line(text);
        sprintf(text, "%s attrib 0x%08lx", label, (unsigned long)g->vMAttrib);
        line(text);
        sprintf(text, "%s local handle %s", label, g->vMLocalHand ? "set" : "nil");
        line(text);
        sprintf(text, "%s server %ld", label, (long)g->vMServerAdr);
        line(text);
        sprintf(text, "%s grade %ld", label, (long)g->vMVolumeGrade);
        line(text);
        sprintf(text, "%s foreign %d", label, g->vMForeignPrivID);
        line(text);
        sprintf(text, "%s raw %02x%02x%02x%02x %02x%02x%02x%02x %02x%02x%02x%02x %02x%02x%02x%02x %02x%02x%02x%02x %02x%02x%02x%02x", label,
                buffer[0], buffer[1], buffer[2], buffer[3], buffer[4], buffer[5], buffer[6], buffer[7],
                buffer[8], buffer[9], buffer[10], buffer[11], buffer[12], buffer[13], buffer[14], buffer[15],
                buffer[16], buffer[17], buffer[18], buffer[19], buffer[20], buffer[21], buffer[22], buffer[23]);
        line(text);
    }
}

int main(void)
{
    Str255 name, volName;
    FSSpec s;
    short vRef;
    long count, request;
    HVolumeParam v;
    OSErr error;
    char text[200];
    static const long requests[] = { 0, 1, 2, 4, 6, 8, 10, 12, 14, 16, 18, 20, 22, 24, 32, 64 };
    int i;

    pstr(name, "VolumeParms.txt");
    if (FSOpen(name, 0, &vRef) == noErr) { FSClose(vRef); return 1; }
    if (Create(name, 0, 'Grph', 'TEXT') != noErr) return 2;
    if (FSOpen(name, 0, &out) != noErr) return 3;

    if (FSMakeFSSpec(0, 0, (ConstStr255Param)"\0", &s) != noErr) return 4;
    vRef = s.vRefNum;

    /* The startup volume, by number, with every size of buffer. */
    for (i = 0; i < (int)(sizeof requests / sizeof requests[0]); ++i) {
        sprintf(text, "VolParms by number, %ld bytes", requests[i]);
        parms(text, vRef, 0, (ConstStr255Param)"\0", requests[i]);
    }
    request = 64;
    parms("VolParms by 0 (default volume)", 0, 0, (ConstStr255Param)"\0", request);

    /* By name. */
    memset(&v, 0, sizeof v);
    volName[0] = 0;
    v.ioNamePtr = volName;
    v.ioVRefNum = vRef;
    v.ioVolIndex = 0;
    PBHGetVInfoSync((HParmBlkPtr)&v);
    {
        Str255 withColon;
        memcpy(withColon, volName, volName[0] + 1);
        withColon[++withColon[0]] = ':';
        parms("VolParms by name with colon", 0, 0, withColon, request);
        parms("VolParms by name without colon", 0, 0, volName, request);
    }
    parms("VolParms by a missing name", 0, 0, (ConstStr255Param)"\x07Missing", request);

    /* By bad volume reference numbers. */
    parms("VolParms by -1234", -1234, 0, (ConstStr255Param)"\0", request);
    parms("VolParms by 99", 99, 0, (ConstStr255Param)"\0", request);

    /* Every volume mounted. */
    for (i = 1; i <= 4; ++i) {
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
        sprintf(text, "mounted volume %d VolParms", i);
        parms(text, ref, 0, (ConstStr255Param)"\0", request);
    }

    count = 0;
    line("done");
    FSClose(out);
    FlushVol(0, 0);
    (void)count;
    return 0;
}
