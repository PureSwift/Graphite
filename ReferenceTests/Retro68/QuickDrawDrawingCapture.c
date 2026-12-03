/*
 * Captures the pixels QuickDraw's drawing calls leave in a black and white
 * port: where patterns are aligned, what shapes, lines, regions and pen modes
 * cover, and what ScrollRect and BitMapToRegion give. It writes "QDDraw.txt"
 * next to itself and refuses to run if that file is already there. The file is
 * flushed after every line, so a call that crashes leaves the lines before it.
 *
 * Everything is drawn in a port of the probe's own over its own 64 by 32
 * bitmap, never the screen. A picture's line gives the bitmap's 32 rows, each
 * 16 hex digits, the high bit leftmost.
 */
#include <Quickdraw.h>
#include <MacMemory.h>
#include <Files.h>
#include <stdio.h>
#include <string.h>

static short out;
static GrafPort port;
static unsigned char pixels[8 * 32];

static const Pattern dot = { { 0x80, 0, 0, 0, 0, 0, 0, 0 } };
static const Pattern flag = { { 0xF0, 0x80, 0x80, 0x80, 0, 0, 0, 0 } };
static const Pattern half = { { 0xAA, 0x55, 0xAA, 0x55, 0xAA, 0x55, 0xAA, 0x55 } };
static const Pattern solid = { { 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF } };

static void line(const char *text)
{
    long count = strlen(text);
    FSWrite(out, &count, text);
    count = 1;
    FSWrite(out, &count, "\r");
    FlushVol(0, 0);
}

static void picture(const char *label)
{
    static char text[800];
    int used = snprintf(text, sizeof text, "%s ->", label), v, h;
    for (v = 0; v < 32; v++) {
        used += snprintf(text + used, sizeof text - used, " ");
        for (h = 0; h < 8; h++)
            used += snprintf(text + used, sizeof text - used, "%02X", pixels[v * 8 + h]);
    }
    line(text);
}

/* A region's record, as 16-bit words. */
static void record(const char *label, int result, RgnHandle rgn)
{
    static char text[4000];
    int words = (*rgn)->rgnSize / 2, i;
    int used = snprintf(text, sizeof text, "%s -> result %d size %d words", label, result, (int)(*rgn)->rgnSize);
    const short *data = (const short *)*rgn;
    for (i = 0; i < words && used < (int)sizeof text - 8; i++)
        used += snprintf(text + used, sizeof text - used, " %04X", (unsigned short)data[i]);
    line(text);
}

static Rect rect(short top, short left, short bottom, short right)
{
    Rect r;
    r.top = top;
    r.left = left;
    r.bottom = bottom;
    r.right = right;
    return r;
}

/* A new port over the cleared bitmap: its bounds, port rectangle and visible
 * region as given, everything else as InitPort leaves it. */
static void setup(Rect bounds, Rect portRect)
{
    BitMap bits;
    memset(pixels, 0, sizeof pixels);
    InitPort(&port);
    bits.baseAddr = (Ptr)pixels;
    bits.rowBytes = 8;
    bits.bounds = bounds;
    SetPortBits(&bits);
    port.portRect = portRect;
    RectRgn(port.visRgn, &portRect);
}

static void plain(void)
{
    Rect all = rect(0, 0, 32, 64);
    setup(all, all);
}

static void alignment(void)
{
    Rect all = rect(0, 0, 32, 64), inner = rect(3, 5, 29, 61);
    Rect shifted = rect(-3, -5, 29, 59), within = rect(0, 0, 26, 50), onward = rect(3, 5, 35, 69);

    line("# Pattern alignment");
    plain(); FillRect(&all, &dot); picture("fill, bounds and portRect at 0,0");
    setup(all, inner); FillRect(&inner, &dot); picture("fill, portRect inside the bounds");
    setup(shifted, shifted); FillRect(&shifted, &dot); picture("fill, bounds at -3,-5");
    setup(shifted, within); FillRect(&within, &dot); picture("fill, bounds at -3,-5 and portRect at 0,0");
    plain(); SetOrigin(5, 3); FillRect(&port.portRect, &dot); picture("fill after SetOrigin 5,3");
    setup(onward, onward); FillRect(&onward, &dot); picture("fill, bounds at 3,5");
    setup(shifted, within); PenPat(&dot); PaintRect(&within); picture("paint, bounds at -3,-5 and portRect at 0,0");
    setup(shifted, within); BackPat(&dot); EraseRect(&within); picture("erase, bounds at -3,-5 and portRect at 0,0");
}

static void shapes(void)
{
    Rect r, a, b;
    RgnHandle one, two;
    int i;

    line("# Ovals");
    plain();
    for (i = 1; i <= 8; i++) {
        r = rect(1, (i * (i - 1)) / 2 + i, 1 + i, (i * (i - 1)) / 2 + 2 * i);
        PaintOval(&r);
    }
    picture("PaintOval 1x1 to 8x8");
    plain();
    r = rect(1, 1, 10, 10); PaintOval(&r);
    r = rect(1, 12, 12, 23); PaintOval(&r);
    r = rect(1, 25, 14, 38); PaintOval(&r);
    r = rect(15, 1, 31, 17); PaintOval(&r);
    picture("PaintOval 9, 11, 13 and 16 square");
    plain(); r = rect(1, 1, 31, 63); PaintOval(&r); picture("PaintOval 30x62");
    plain(); r = rect(0, 0, 31, 9); PaintOval(&r); r = rect(3, 12, 12, 63); PaintOval(&r); picture("PaintOval tall and wide");
    plain(); r = rect(1, 1, 21, 31); FrameOval(&r); r = rect(1, 33, 31, 63); PenSize(3, 2); FrameOval(&r); picture("FrameOval, pen 1x1 and 3 wide 2 high");

    line("# Round rectangles");
    plain(); r = rect(1, 1, 31, 31); PaintRoundRect(&r, 8, 8); r = rect(1, 33, 31, 63); PaintRoundRect(&r, 16, 10); picture("PaintRoundRect 8,8 and 16,10");
    plain(); r = rect(1, 1, 31, 31); FrameRoundRect(&r, 8, 8); r = rect(1, 33, 31, 63); PenSize(3, 2); FrameRoundRect(&r, 16, 10); picture("FrameRoundRect 8,8 and 16,10");
    plain(); r = rect(1, 1, 21, 41); PaintRoundRect(&r, 100, 100); r = rect(1, 43, 21, 63); PaintRoundRect(&r, 0, 0); picture("PaintRoundRect corners 100 and 0");

    line("# Arcs");
    plain(); r = rect(0, 0, 31, 31); PaintArc(&r, 0, 90); r = rect(0, 32, 31, 63); PaintArc(&r, 45, 120); picture("PaintArc 0,90 and 45,120");
    plain(); r = rect(0, 0, 31, 31); PaintArc(&r, 0, -90); r = rect(2, 32, 22, 63); PaintArc(&r, 0, 45); picture("PaintArc 0,-90 and 0,45 not square");
    plain(); r = rect(1, 1, 31, 31); FrameArc(&r, 0, 270); r = rect(1, 33, 31, 63); PenSize(3, 3); FrameArc(&r, 90, 135); picture("FrameArc 0,270 and 90,135");

    line("# Lines");
    plain();
    MoveTo(16, 16); LineTo(31, 16); MoveTo(16, 16); LineTo(31, 21); MoveTo(16, 16); LineTo(30, 30);
    MoveTo(16, 16); LineTo(21, 31); MoveTo(16, 16); LineTo(12, 31); MoveTo(16, 16); LineTo(1, 23);
    MoveTo(16, 16); LineTo(1, 13); MoveTo(16, 16); LineTo(9, 1); MoveTo(16, 16); LineTo(23, 1);
    MoveTo(36, 2); LineTo(62, 9); MoveTo(62, 12); LineTo(36, 19); MoveTo(36, 22); LineTo(39, 30);
    MoveTo(45, 30); LineTo(42, 22); MoveTo(50, 25); LineTo(50, 25);
    picture("LineTo, pen 1x1");
    plain(); PenSize(3, 2);
    MoveTo(2, 2); LineTo(20, 9); MoveTo(24, 2); LineTo(31, 24); MoveTo(40, 20); LineTo(60, 3);
    MoveTo(40, 26); LineTo(56, 26); MoveTo(2, 28); LineTo(2, 14);
    picture("LineTo, pen 3 wide 2 high");

    line("# Rectangle frames");
    plain();
    PenSize(3, 2); r = rect(1, 1, 11, 21); FrameRect(&r);
    PenSize(8, 8); r = rect(1, 24, 11, 34); FrameRect(&r);
    PenSize(0, 0); r = rect(1, 37, 11, 47); FrameRect(&r); PaintRect(&r);
    PenSize(1, 1); r = rect(15, 1, 16, 21); FrameRect(&r);
    picture("FrameRect with pens 3x2, 8x8, 0x0 and a 1 high rectangle");

    line("# Regions");
    one = NewRgn();
    two = NewRgn();
    a = rect(2, 2, 20, 30);
    b = rect(10, 16, 28, 44);
    RectRgn(one, &a);
    RectRgn(two, &b);
    UnionRgn(one, two, one);
    plain(); PenSize(2, 2); FrameRgn(one); picture("FrameRgn of two rectangles, pen 2x2");
    plain(); PaintRgn(one); XorRgn(one, two, one); InvertRgn(two); picture("PaintRgn then InvertRgn");
    DisposeRgn(one);
    DisposeRgn(two);

    line("# Modes, over a gray rectangle");
    plain();
    r = rect(0, 0, 32, 64); a = rect(8, 0, 24, 64); FillRect(&a, &half);
    PenPat(&flag);
    PenMode(patCopy); r = rect(2, 1, 30, 9); PaintRect(&r);
    PenMode(patOr); r = rect(2, 9, 30, 17); PaintRect(&r);
    PenMode(patXor); r = rect(2, 17, 30, 25); PaintRect(&r);
    PenMode(patBic); r = rect(2, 25, 30, 33); PaintRect(&r);
    PenMode(notPatCopy); r = rect(2, 33, 30, 41); PaintRect(&r);
    PenMode(notPatOr); r = rect(2, 41, 30, 49); PaintRect(&r);
    PenMode(notPatXor); r = rect(2, 49, 30, 57); PaintRect(&r);
    PenMode(notPatBic); r = rect(2, 57, 30, 64); PaintRect(&r);
    picture("pen modes 8 to 15");
    plain(); r = rect(4, 4, 28, 40); PaintRect(&r); r = rect(8, 24, 31, 60); InvertOval(&r); picture("InvertOval over a rectangle");
}

static void backdrop(void)
{
    Rect r;
    plain();
    r = rect(0, 0, 32, 64);
    FillRect(&r, &flag);
    r = rect(6, 12, 22, 36);
    PaintOval(&r);
    BackPat(&half);
    MoveTo(3, 7);
}

static void scroll(const char *label, Rect r, short dh, short dv)
{
    RgnHandle update = NewRgn();
    char text[100];
    ScrollRect(&r, dh, dv, update);
    picture(label);
    snprintf(text, sizeof text, "%s, update region", label);
    record(text, 0, update);
    snprintf(text, sizeof text, "%s, pen -> (%d,%d)", label, port.pnLoc.v, port.pnLoc.h);
    line(text);
    DisposeRgn(update);
}

static void scrolling(void)
{
    Rect r = rect(4, 8, 28, 56), clip;
    line("# ScrollRect");
    backdrop(); picture("before scrolling");
    backdrop(); scroll("ScrollRect 5,3", r, 5, 3);
    backdrop(); scroll("ScrollRect -5,-3", r, -5, -3);
    backdrop(); scroll("ScrollRect 100,0", r, 100, 0);
    backdrop(); scroll("ScrollRect 0,0", r, 0, 0);
    backdrop(); clip = rect(8, 16, 24, 48); ClipRect(&clip); scroll("ScrollRect 5,3 clipped", r, 5, 3);
    backdrop(); port.portRect = rect(0, 0, 20, 40); scroll("ScrollRect 5,3 past the port rectangle", r, 5, 3);
}

static void bitmaps(void)
{
    Rect r;
    BitMap part;
    RgnHandle rgn = NewRgn();

    line("# BitMapToRegion");
    plain();
    record("an empty bitmap", BitMapToRegion(rgn, &port.portBits), rgn);
    r = rect(3, 5, 9, 30); PaintRect(&r);
    record("one rectangle", BitMapToRegion(rgn, &port.portBits), rgn);
    r = rect(6, 20, 14, 50); PaintRect(&r);
    r = rect(20, 4, 29, 13); PaintOval(&r);
    picture("the bitmap converted");
    record("two rectangles and an oval", BitMapToRegion(rgn, &port.portBits), rgn);
    part = port.portBits;
    part.bounds = rect(10, 20, 18, 52);
    record("bounds not at 0,0", BitMapToRegion(rgn, &part), rgn);
    DisposeRgn(rgn);
}

int main(void)
{
    static const unsigned char name[] = { 10, 'Q','D','D','r','a','w','.','t','x','t' };

    InitGraf(&qd.thePort);
    if (Create(name, 0, 'Grph', 'TEXT') != noErr) return 1;
    if (FSOpen(name, 0, &out) != noErr) return 2;
    OpenPort(&port);
    alignment();
    shapes();
    scrolling();
    bitmaps();
    line("done");
    return 0;
}
