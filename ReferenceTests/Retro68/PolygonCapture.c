/*
 * Captures what OpenPoly records, what the polygon calls draw, what OpenPoly
 * and OpenRgn do to the pen, and what the mapping calls give. It writes
 * "Polygon.txt" next to itself and refuses to run if that file is already
 * there. The file is flushed after every line, so a call that crashes leaves
 * the lines before it.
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

static const Pattern half = { { 0xAA, 0x55, 0xAA, 0x55, 0xAA, 0x55, 0xAA, 0x55 } };

static void line(const char *text)
{
    long count = strlen(text);
    FSWrite(out, &count, text);
    count = 1;
    FSWrite(out, &count, "\r");
    FlushVol(0, 0);
}

static void plain(void)
{
    Rect box = { 0, 0, 32, 64 };
    BitMap bits;
    memset(pixels, 0, sizeof pixels);
    InitPort(&port);
    bits.baseAddr = (Ptr)pixels;
    bits.rowBytes = 8;
    bits.bounds = box;
    SetPortBits(&bits);
    port.portRect = box;
    RectRgn(port.visRgn, &box);
}

static void picture(const char *label)
{
    char text[700];
    int used, row, i;
    used = sprintf(text, "%s ->", label);
    for (row = 0; row < 32; row++) {
        used += sprintf(text + used, " ");
        for (i = 0; i < 8; i++)
            used += sprintf(text + used, "%02X", pixels[row * 8 + i]);
    }
    line(text);
}

static long inked(void)
{
    long count = 0;
    int i, bit;
    for (i = 0; i < (int)sizeof pixels; i++)
        for (bit = 0; bit < 8; bit++)
            if ((pixels[i] >> bit) & 1) count++;
    return count;
}

static void state(const char *label)
{
    char text[200];
    sprintf(text, "%s -> pnVis %d, pen (%d,%d), polySave %d, rgnSave %d, inked %ld, QDError %d",
            label, port.pnVis, port.pnLoc.v, port.pnLoc.h,
            port.polySave != 0, port.rgnSave != 0, inked(), QDError());
    line(text);
}

/* A handle's size and its words. */
static void words(const char *label, Handle handle)
{
    char text[700];
    const unsigned short *data;
    long size, i;
    int used;
    if (!handle) {
        snprintf(text, sizeof text, "%s -> nil", label);
        line(text);
        return;
    }
    size = GetHandleSize(handle);
    data = (const unsigned short *)*handle;
    used = snprintf(text, sizeof text, "%s -> size %ld words", label, size);
    for (i = 0; i < size / 2 && used < (int)sizeof text - 8; i++)
        used += snprintf(text + used, sizeof text - used, " %04X", data[i]);
    line(text);
}

static void path(const short *points, int count)
{
    int i;
    MoveTo(points[0], points[1]);
    for (i = 1; i < count; i++) LineTo(points[i * 2], points[i * 2 + 1]);
}

static PolyHandle polygon(const short *points, int count)
{
    PolyHandle poly = OpenPoly();
    path(points, count);
    ClosePoly();
    return poly;
}

/* Points as h, v pairs. */
static const short triangle[] = { 2, 2, 30, 8, 10, 28, 2, 2 };
static const short arrow[] = { 34, 2, 62, 16, 34, 30, 44, 16, 34, 2 };
static const short star[] = { 16, 1, 25, 30, 2, 12, 30, 12, 7, 30, 16, 1 };
static const short bowtie[] = { 34, 4, 60, 27, 60, 4, 34, 27, 34, 4 };
static const short open[] = { 3, 3, 28, 5, 20, 27 };
static const short sliver[] = { 36, 3, 61, 6, 36, 5, 36, 3 };
static const short slope[] = { 36, 10, 59, 13, 50, 31, 41, 22, 36, 10 };
static const short box[] = { 2, 2, 12, 2, 12, 10, 2, 10, 2, 2 };

static void records(void)
{
    PolyHandle poly;
    Rect rect = { 2, 2, 8, 8 };

    plain(); MoveTo(5, 7);
    state("before OpenPoly");
    poly = OpenPoly();
    state("after OpenPoly");
    LineTo(20, 9);
    state("after a LineTo in a polygon");
    ClosePoly();
    state("after ClosePoly");
    words("polygon of one LineTo from the pen", (Handle)poly);
    KillPoly(poly);

    plain();
    poly = OpenPoly(); ClosePoly();
    words("polygon of nothing", (Handle)poly);
    KillPoly(poly);

    plain();
    poly = OpenPoly(); MoveTo(9, 9); ClosePoly();
    words("polygon of a MoveTo", (Handle)poly);
    KillPoly(poly);

    plain();
    poly = polygon(triangle, 4);
    words("triangle", (Handle)poly);
    state("after the triangle");
    OffsetPoly(poly, 3, -5);
    words("triangle offset 3,-5", (Handle)poly);
    KillPoly(poly);

    plain();
    poly = OpenPoly(); MoveTo(2, 2); LineTo(10, 2); MoveTo(20, 20); LineTo(30, 22); LineTo(24, 30); ClosePoly();
    words("polygon with a MoveTo in it", (Handle)poly);
    KillPoly(poly);

    plain();
    poly = OpenPoly(); MoveTo(4, 4); Line(6, 0); Line(0, 6); Line(0, 0); ClosePoly();
    words("polygon of Line calls", (Handle)poly);
    KillPoly(poly);

    plain();
    poly = OpenPoly(); FrameRect(&rect); PaintRect(&rect); MoveTo(3, 3); LineTo(9, 4); ClosePoly();
    words("polygon with FrameRect and PaintRect in it", (Handle)poly);
    state("after drawing rectangles in a polygon");
    KillPoly(poly);

    plain();
    poly = OpenPoly(); ShowPen(); path(triangle, 4); state("polygon open, after ShowPen and lines");
    ClosePoly(); state("after ClosePoly of that");
    words("triangle with ShowPen", (Handle)poly);
    KillPoly(poly);

    plain(); MoveTo(5, 7);
    OpenRgn();
    state("after OpenRgn");
    path(triangle, 4);
    state("after lines in a region");
    {
        RgnHandle rgn = NewRgn();
        CloseRgn(rgn);
        state("after CloseRgn");
        words("region of the triangle", (Handle)rgn);
        DisposeRgn(rgn);
    }

    plain();
    OpenRgn(); ShowPen(); path(triangle, 4); state("region open, after ShowPen and lines");
    {
        RgnHandle rgn = NewRgn();
        CloseRgn(rgn);
        state("after CloseRgn of that");
        DisposeRgn(rgn);
    }
}

static void drawing(void)
{
    static const struct { const char *name; const short *points; int count; } shapes[] = {
        { "triangle and arrow", triangle, 4 },
        { "star and bowtie", star, 6 },
        { "open and sliver", open, 3 },
    };
    const short *second[3];
    const int secondCount[3] = { 5, 5, 4 };
    char label[80];
    int i;
    second[0] = arrow;
    second[1] = bowtie;
    second[2] = sliver;

    for (i = 0; i < 3; i++) {
        PolyHandle one = polygon(shapes[i].points, shapes[i].count);
        PolyHandle two = polygon(second[i], secondCount[i]);

        plain(); PaintPoly(one); PaintPoly(two);
        sprintf(label, "PaintPoly %s", shapes[i].name); picture(label);
        plain(); FramePoly(one); FramePoly(two);
        sprintf(label, "FramePoly %s", shapes[i].name); picture(label);
        KillPoly(one);
        KillPoly(two);
    }
    {
        PolyHandle one = polygon(slope, 5), two = polygon(box, 5);
        plain(); PaintPoly(one); PaintPoly(two); picture("PaintPoly slope and box");
        plain(); PenSize(3, 2); FramePoly(one); FramePoly(two); picture("FramePoly slope and box, pen 3x2");
        state("after FramePoly");
        plain(); FillPoly(one, &half); BackPat(&half); ErasePoly(two); picture("FillPoly slope and ErasePoly box");
        plain(); PaintRect(&port.portRect); InvertPoly(one); ErasePoly(two); picture("InvertPoly and ErasePoly on black");
        plain(); PenPat(&half); PenMode(patXor); PaintPoly(one); PaintPoly(one); PaintPoly(two); picture("PaintPoly with a pattern in patXor");
        plain(); HidePen(); PaintPoly(one); FillPoly(two, &half); ShowPen(); picture("PaintPoly and FillPoly with the pen hidden");
        KillPoly(one);
        KillPoly(two);
    }
}

static void point(const char *label, Point p)
{
    char text[120];
    sprintf(text, "%s -> (%d,%d)", label, p.v, p.h);
    line(text);
}

static void rectangle(const char *label, Rect r)
{
    char text[120];
    sprintf(text, "%s -> (%d,%d,%d,%d)", label, r.top, r.left, r.bottom, r.right);
    line(text);
}

static void mapping(void)
{
    static const short values[] = { -7, -1, 0, 1, 2, 3, 5, 7, 11, 100 };
    static const Rect frames[][2] = {
        { { 0, 0, 10, 10 }, { 0, 0, 25, 25 } },
        { { 0, 0, 10, 10 }, { 0, 0, 3, 3 } },
        { { 2, 4, 12, 24 }, { 100, 200, 107, 233 } },
        { { 0, 0, 10, 10 }, { 10, 10, 0, 0 } },
        { { 0, 0, 0, 0 }, { 0, 0, 5, 5 } },
    };
    char label[80];
    int f, i;
    for (f = 0; f < 5; f++) {
        const Rect *from = &frames[f][0], *to = &frames[f][1];
        for (i = 0; i < 10; i++) {
            Point p;
            p.v = values[i]; p.h = values[i];
            MapPt(&p, from, to);
            sprintf(label, "MapPt %d frames %d", values[i], f); point(label, p);
            p.v = values[i]; p.h = values[i];
            ScalePt(&p, from, to);
            sprintf(label, "ScalePt %d frames %d", values[i], f); point(label, p);
        }
        {
            Rect r = { 1, 3, 7, 9 };
            PolyHandle poly = polygon(triangle, 4);
            RgnHandle rgn = NewRgn(), other = NewRgn();
            MapRect(&r, from, to);
            sprintf(label, "MapRect frames %d", f); rectangle(label, r);
            MapPoly(poly, from, to);
            sprintf(label, "MapPoly frames %d", f); words(label, (Handle)poly);
            SetRectRgn(rgn, 1, 1, 6, 5);
            MapRgn(rgn, from, to);
            sprintf(label, "MapRgn of a rectangle frames %d", f); words(label, (Handle)rgn);
            SetRectRgn(rgn, 1, 1, 6, 5);
            SetRectRgn(other, 4, 3, 9, 9);
            UnionRgn(rgn, other, rgn);
            MapRgn(rgn, from, to);
            sprintf(label, "MapRgn of two rectangles frames %d", f); words(label, (Handle)rgn);
            DisposeRgn(rgn);
            DisposeRgn(other);
            KillPoly(poly);
        }
    }
}

int main(void)
{
    static const unsigned char name[] = { 11, 'P','o','l','y','g','o','n','.','t','x','t' };

    InitGraf(&qd.thePort);
    if (Create(name, 0, 'Grph', 'TEXT') != noErr) return 1;
    if (FSOpen(name, 0, &out) != noErr) return 2;
    OpenPort(&port);

    records();
    drawing();
    mapping();

    line("done");
    FSClose(out);
    FlushVol(0, 0);
    return 0;
}
