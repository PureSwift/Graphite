/*
 * Captures what OpenRgn and CloseRgn record, writing "RegionRecording.txt"
 * next to itself. It refuses to run if that file is already there. The file
 * is flushed after every line, so a call that crashes leaves the lines
 * before it; the calls most likely to crash come last.
 *
 * It draws in a port of its own over a 32 by 16 pixel bitmap in memory, not
 * on the screen. For each case it records the region CloseRgn gives: its
 * handle's size and bytes (rgnSize, rgnBBox, then scanline inversion
 * points), the pen's location afterward, and how many bitmap pixels were
 * set, which says whether anything was drawn while the region was open.
 */
#include <Quickdraw.h>
#include <MacMemory.h>
#include <Files.h>
#include <stdio.h>
#include <string.h>

static short out;
static GrafPort port;
static BitMap bits;
static char pixels[4 * 16];

static void line(const char *text)
{
    long count = strlen(text);
    FSWrite(out, &count, text);
    count = 1;
    FSWrite(out, &count, "\r");
    FlushVol(0, 0);
}

static long inked(void)
{
    long count = 0;
    int i, bit;
    for (i = 0; i < (int)sizeof pixels; i++)
        for (bit = 0; bit < 8; bit++)
            if (((unsigned char)pixels[i] >> bit) & 1) count++;
    return count;
}

static void clear(void)
{
    memset(pixels, 0, sizeof pixels);
    PenNormal();
    MoveTo(0, 0);
}

/* The region CloseRgn gave: size, bytes, pen and ink, then disposed. */
static void report(const char *label, RgnHandle rgn)
{
    char text[400];
    Point pen;
    long size, i;
    int used;
    GetPen(&pen);
    if (!rgn) {
        snprintf(text, sizeof text, "%s -> nil, QDError %d", label, QDError());
        line(text);
        return;
    }
    size = GetHandleSize((Handle)rgn);
    used = snprintf(text, sizeof text, "%s -> size %ld, pen (%d,%d), inked %ld, bytes:",
                    label, size, pen.h, pen.v, inked());
    for (i = 0; i < size && used < (int)sizeof text - 4; i++)
        used += snprintf(text + used, sizeof text - used, "%s%02X", i % 2 ? "" : " ", ((unsigned char *)*rgn)[i]);
    line(text);
    DisposeRgn(rgn);
}

/* CloseRgn into a new region, then report it. */
static void finish(const char *label)
{
    RgnHandle rgn = NewRgn();
    CloseRgn(rgn);
    report(label, rgn);
}

int main(void)
{
    static const unsigned char name[] = { 19, 'R','e','g','i','o','n','R','e','c','o','r','d','i','n','g','.','t','x','t' };
    Rect box = { 0, 0, 16, 32 };
    Rect a = { 2, 2, 6, 6 }, b = { 4, 4, 10, 10 }, flat = { 5, 5, 5, 9 };
    RgnHandle rgn;
    PolyHandle poly;

    if (Create(name, 0, 'Grph', 'TEXT') != noErr) return 1;
    if (FSOpen(name, 0, &out) != noErr) return 2;

    OpenPort(&port);
    bits.baseAddr = pixels;
    bits.rowBytes = 4;
    bits.bounds = box;
    SetPortBits(&bits);
    port.portRect = box;
    RectRgn(port.visRgn, &box);
    RectRgn(port.clipRgn, &box);

    line("# Nothing recorded");
    clear(); OpenRgn(); finish("OpenRgn, CloseRgn");

    line("# Framed shapes");
    clear(); OpenRgn(); FrameRect(&a); finish("FrameRect");
    clear(); OpenRgn(); FrameRect(&a); FrameRect(&b); finish("FrameRect, FrameRect overlapping");
    clear(); OpenRgn(); FrameOval(&b); finish("FrameOval");
    clear(); OpenRgn(); FrameRoundRect(&b, 4, 4); finish("FrameRoundRect 4,4");
    clear(); OpenRgn(); FrameArc(&b, 0, 90); finish("FrameArc 0,90");
    clear(); OpenRgn(); FrameRect(&flat); finish("FrameRect of an empty rectangle");
    clear(); PenSize(2, 2); OpenRgn(); FrameRect(&a); finish("FrameRect, pen 2x2");
    clear(); rgn = NewRgn(); RectRgn(rgn, &a); OpenRgn(); FrameRgn(rgn); finish("FrameRgn");
    DisposeRgn(rgn);
    clear(); poly = OpenPoly(); MoveTo(2, 2); LineTo(8, 2); LineTo(5, 8); LineTo(2, 2); ClosePoly();
    clear(); OpenRgn(); FramePoly(poly); finish("FramePoly of a triangle");
    KillPoly(poly);

    line("# Lines");
    clear(); OpenRgn(); MoveTo(1, 1); LineTo(9, 1); finish("MoveTo, LineTo: one line");
    clear(); OpenRgn(); MoveTo(1, 1); LineTo(9, 1); LineTo(9, 7); finish("open path of two lines");
    clear(); OpenRgn(); MoveTo(2, 2); LineTo(8, 2); LineTo(5, 8); LineTo(2, 2); finish("closed triangle of lines");
    clear(); OpenRgn(); MoveTo(1, 1); Line(4, 4); finish("Line(4,4)");
    clear(); PenSize(2, 2); OpenRgn(); MoveTo(1, 1); LineTo(9, 1); finish("one line, pen 2x2");
    clear(); HidePen(); OpenRgn(); FrameRect(&a); finish("FrameRect with the pen hidden"); ShowPen();

    line("# Other verbs while open");
    clear(); OpenRgn(); PaintRect(&a); finish("PaintRect");
    clear(); OpenRgn(); EraseRect(&a); finish("EraseRect");
    clear(); OpenRgn(); InvertRect(&a); finish("InvertRect");
    clear(); OpenRgn(); FillRect(&a, &qd.black); finish("FillRect black");
    clear(); OpenRgn(); PaintOval(&a); finish("PaintOval");
    clear(); OpenRgn(); FrameRect(&a); PaintRect(&b); finish("FrameRect then PaintRect");

    line("# Open twice");
    clear(); OpenRgn(); FrameRect(&a); OpenRgn(); FrameRect(&b); finish("second OpenRgn after FrameRect, then FrameRect, one CloseRgn");

    line("# Without OpenRgn");
    clear(); FrameRect(&a); report("FrameRect, nothing open", (RgnHandle)0);
    line("  (inked count above is the framed rectangle drawn)");

    /* Last: a CloseRgn with no region open may crash. */
    line("# CloseRgn with none open");
    clear(); rgn = NewRgn(); CloseRgn(rgn); report("CloseRgn without OpenRgn", rgn);

    line("# Done");
    FSClose(out);
    FlushVol(0, 0);
    return 0;
}
