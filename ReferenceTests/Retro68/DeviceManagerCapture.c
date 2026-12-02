/*
 * Captures what GetDCtlEntry says of the unit table: for each driver
 * reference number from -64 to -1, whether there is a device control entry
 * and what is in it (flags, reference number, the driver's name and the
 * entry's size), so which drivers a machine has open can be seen.
 *
 * Writes its results as text lines to "DeviceManager.txt" in its own folder,
 * and refuses to run if that is already there. Pointers are recorded as set
 * or nil, as their values differ from run to run.
 */
#include <Devices.h>
#include <Files.h>
#include <Memory.h>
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

int main(void)
{
    Str255 name;
    short vRef, rn;
    char text[400];

    pstr(name, "DeviceManager.txt");
    if (FSOpen(name, 0, &vRef) == noErr) { FSClose(vRef); return 1; }
    if (Create(name, 0, 'Grph', 'TEXT') != noErr) return 2;
    if (FSOpen(name, 0, &out) != noErr) return 3;

    sprintf(text, "unit table size %ld", (long)((long)LMGetUnitNtryCnt()));
    line(text);

    for (rn = -64; rn <= -1; ++rn) {
        DCtlHandle h = GetDCtlEntry(rn);
        unsigned char e[40];
        unsigned long master;
        if (h == NULL) {
            sprintf(text, "GetDCtlEntry %d -> nil", rn);
            line(text);
            continue;
        }
        if ((unsigned long)h & 1) {
            sprintf(text, "GetDCtlEntry %d -> odd handle", rn);
            line(text);
            continue;
        }
        master = (unsigned long)*h;
        if (master == 0 || (master & 1)) {
            sprintf(text, "GetDCtlEntry %d -> handle, master %s", rn, master ? "odd" : "nil");
            line(text);
            continue;
        }
        {
            int k;
            for (k = 0; k < 40; ++k) e[k] = ((unsigned char *)master)[k];
        }
        sprintf(text, "GetDCtlEntry %d -> handle driver %s flags 0x%02x%02x refnum %d delay %d emask 0x%02x%02x menu %d storage %s window %s",
                rn, (e[0] | e[1] | e[2] | e[3]) ? "set" : "nil",
                e[4], e[5], (short)(e[24] << 8 | e[25]), (short)(e[34] << 8 | e[35]), e[36], e[37],
                (short)(e[38] << 8 | e[39]), (e[20] | e[21] | e[22] | e[23]) ? "set" : "nil",
                (e[30] | e[31] | e[32] | e[33]) ? "set" : "nil");
        line(text);
        sprintf(text, "GetDCtlEntry %d qhdr flags 0x%02x%02x head %s tail %s position %ld", rn, e[6], e[7],
                (e[8] | e[9] | e[10] | e[11]) ? "set" : "nil", (e[12] | e[13] | e[14] | e[15]) ? "set" : "nil",
                (long)((unsigned long)e[16] << 24 | (unsigned long)e[17] << 16 | (unsigned long)e[18] << 8 | e[19]));
        line(text);
    }

    line("done");
    FSClose(out);
    FlushVol(0, 0);
    return 0;
}
