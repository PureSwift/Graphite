/*
 * Captures what CopyBits and CopyMask draw between black and white bitmaps:
 * the transfer modes, scaling, clipping by bitmaps, port and mask region,
 * the port's colors, a hidden pen and overlapping copies; and whether the
 * port rectangle limits drawing. It writes "CopyBits.txt" next to itself and
 * refuses to run if that file is already there. The file is flushed after
 * every line, so a call that crashes leaves the lines before it.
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
static unsigned char other[8 * 32];

/* An F in the left 16 columns; single pixel columns, pairs and a checker in
 * the right 16. */
static unsigned char sourceBits[4 * 16] = {
    0x00, 0x00, 0x92, 0x33,
    0x3F, 0xF8, 0x92, 0x33,
    0x3F, 0xF8, 0x92, 0x33,
    0x30, 0x00, 0x92, 0x33,
    0x30, 0x00, 0xFF, 0xFF,
    0x30, 0x00, 0x00, 0x00,
    0x3F, 0xC0, 0x00, 0x00,
    0x3F, 0xC0, 0xFF, 0xFF,
    0x30, 0x00, 0x00, 0x00,
    0x30, 0x00, 0xAA, 0xAA,
    0x30, 0x00, 0x55, 0x55,
    0x30, 0x00, 0xAA, 0xAA,
    0x30, 0x00, 0x55, 0x55,
    0x30, 0x00, 0x81, 0x01,
    0x30, 0x01, 0x00, 0x80,
    0x80, 0x01, 0x80, 0x01,
};
/* A diamond, for CopyMask. */
static unsigned char maskBits[2 * 16] = {
    0x01, 0x80, 0x03, 0xC0, 0x07, 0xE0, 0x0F, 0xF0, 0x1F, 0xF8, 0x3F, 0xFC, 0x7F, 0xFE, 0xFF, 0xFF,
    0xFF, 0xFF, 0x7F, 0xFE, 0x3F, 0xFC, 0x1F, 0xF8, 0x0F, 0xF0, 0x07, 0xE0, 0x03, 0xC0, 0x01, 0x80,
};
static BitMap source, maskMap, destination, second;

static const Pattern bars = { { 0xF0, 0xF0, 0xF0, 0xF0, 0x0F, 0x0F, 0x0F, 0x0F } };

static void line(const char *text)
{
    long count = strlen(text);
    FSWrite(out, &count, text);
    count = 1;
    FSWrite(out, &count, "\r");
    FlushVol(0, 0);
}

static Rect rect(short top, short left, short bottom, short right)
{
    Rect r;
    r.top = top; r.left = left; r.bottom = bottom; r.right = right;
    return r;
}

static void bitmap(BitMap *bits, unsigned char *data, short rowBytes, short height, short width)
{
    bits->baseAddr = (Ptr)data;
    bits->rowBytes = rowBytes;
    bits->bounds = rect(0, 0, height, width);
}

static void plain(void)
{
    memset(pixels, 0, sizeof pixels);
    InitPort(&port);
    SetPortBits(&destination);
    port.portRect = destination.bounds;
    RectRgn(port.visRgn, &destination.bounds);
}

/* The destination with bars to combine with. */
static void barred(void)
{
    plain();
    FillRect(&port.portRect, &bars);
}

static void rows(const char *label, const unsigned char *data)
{
    char text[700];
    int used, row, i;
    used = sprintf(text, "%s ->", label);
    for (row = 0; row < 32; row++) {
        used += sprintf(text + used, " ");
        for (i = 0; i < 8; i++)
            used += sprintf(text + used, "%02X", data[row * 8 + i]);
    }
    line(text);
}

static void picture(const char *label)
{
    rows(label, pixels);
}

static void copy(const BitMap *from, Rect s, Rect d, short mode, RgnHandle rgn)
{
    CopyBits((BitMap *)from, &port.portBits, &s, &d, mode, rgn);
}

static void modes(void)
{
    char label[80];
    static const short list[] = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 11, 36, 64 };
    int i;
    for (i = 0; i < 12; i++) {
        barred();
        copy(&source, rect(0, 0, 16, 32), rect(4, 4, 20, 36), list[i], 0);
        sprintf(label, "mode %d", list[i]);
        picture(label);
        {
            short error = QDError();
            sprintf(label, "mode %d, QDError -> %d", list[i], error);
            line(label);
        }
    }
}

static void scaling(void)
{
    static const short sizes[][2] = {
        { 32, 64 }, { 24, 48 }, { 16, 40 }, { 23, 45 }, { 8, 16 }, { 5, 11 },
        { 15, 31 }, { 11, 23 }, { 3, 5 }, { 1, 1 }, { 16, 16 }, { 32, 32 },
    };
    char label[80];
    int i;
    for (i = 0; i < 12; i++) {
        plain();
        copy(&source, rect(0, 0, 16, 32), rect(0, 0, sizes[i][0], sizes[i][1]), srcCopy, 0);
        sprintf(label, "scaled to %dx%d", sizes[i][0], sizes[i][1]);
        picture(label);
    }
    plain(); copy(&source, rect(0, 16, 16, 32), rect(0, 0, 8, 8), srcCopy, 0);
    copy(&source, rect(0, 16, 16, 32), rect(0, 10, 5, 15), srcCopy, 0);
    copy(&source, rect(0, 16, 16, 32), rect(0, 18, 11, 29), srcCopy, 0);
    copy(&source, rect(0, 16, 16, 32), rect(0, 32, 16, 40), srcCopy, 0);
    copy(&source, rect(0, 16, 16, 32), rect(20, 32, 28, 48), srcCopy, 0);
    picture("stripes shrunk");
    barred(); copy(&source, rect(0, 16, 16, 32), rect(4, 4, 12, 12), srcOr, 0);
    copy(&source, rect(0, 16, 16, 32), rect(4, 20, 12, 28), srcXor, 0);
    copy(&source, rect(0, 16, 16, 32), rect(4, 36, 12, 44), srcBic, 0);
    copy(&source, rect(0, 16, 16, 32), rect(20, 4, 28, 12), notSrcCopy, 0);
    picture("stripes shrunk in other modes");
}

static void clipping(void)
{
    RgnHandle rgn = NewRgn();
    Rect r;

    barred(); copy(&source, rect(-4, -6, 12, 26), rect(4, 4, 20, 36), srcCopy, 0);
    picture("source rectangle above and left of its bitmap");
    barred(); copy(&source, rect(8, 20, 24, 52), rect(4, 4, 20, 36), srcCopy, 0);
    picture("source rectangle below and right of its bitmap");
    barred(); copy(&source, rect(0, 0, 16, 32), rect(-6, -10, 10, 22), srcCopy, 0);
    copy(&source, rect(0, 0, 16, 32), rect(24, 50, 40, 82), srcCopy, 0);
    picture("destination past the bitmap");
    barred(); copy(&source, rect(0, 0, 0, 32), rect(4, 4, 20, 36), srcCopy, 0);
    copy(&source, rect(0, 0, 16, 32), rect(4, 4, 4, 36), srcCopy, 0);
    copy(&source, rect(0, 0, 16, 32), rect(20, 36, 4, 4), srcCopy, 0);
    picture("empty and inverted rectangles");

    r = rect(6, 10, 26, 44);
    OpenRgn(); FrameOval(&r); CloseRgn(rgn);
    barred(); copy(&source, rect(0, 0, 16, 32), rect(0, 0, 32, 64), srcCopy, rgn);
    picture("mask region");

    barred(); r = rect(8, 8, 24, 40); ClipRect(&r);
    copy(&source, rect(0, 0, 16, 32), rect(0, 0, 32, 64), srcCopy, 0);
    picture("port's clip region");
    barred(); r = rect(8, 8, 24, 40); RectRgn(port.visRgn, &r);
    copy(&source, rect(0, 0, 16, 32), rect(0, 0, 32, 64), srcCopy, 0);
    picture("port's visible region");
    barred(); port.portRect = rect(8, 8, 24, 40);
    copy(&source, rect(0, 0, 16, 32), rect(0, 0, 32, 64), srcCopy, 0);
    picture("port rectangle shrunk");
    plain(); port.portRect = rect(8, 8, 24, 40); r = rect(0, 0, 32, 64); PaintRect(&r);
    picture("PaintRect past the port rectangle");

    /* The same pixels through a BitMap of the program's own. */
    barred(); r = rect(8, 8, 24, 40); ClipRect(&r);
    {
        Rect s = rect(0, 0, 16, 32), d = rect(0, 0, 32, 64);
        BitMap mine = destination;
        CopyBits(&source, &mine, &s, &d, srcCopy, 0);
        picture("clip region, destination a copy of the port's BitMap");
        memset(other, 0, sizeof other);
        CopyBits(&source, &second, &s, &d, srcCopy, 0);
        rows("clip region, destination another bitmap", other);
    }

    barred(); HidePen();
    copy(&source, rect(0, 0, 16, 32), rect(4, 4, 20, 36), srcCopy, 0);
    picture("pen hidden");
    barred(); HidePen();
    {
        Rect s = rect(0, 0, 16, 32), d = rect(0, 0, 16, 32);
        memset(other, 0, sizeof other);
        CopyBits(&source, &second, &s, &d, srcCopy, 0);
        rows("pen hidden, destination another bitmap", other);
    }
    DisposeRgn(rgn);
}

static void colors(void)
{
    static const long list[][2] = {
        { blackColor, whiteColor }, { whiteColor, blackColor }, { redColor, whiteColor },
        { blackColor, blueColor }, { yellowColor, blackColor }, { whiteColor, whiteColor },
        { blackColor, blackColor },
    };
    char label[80];
    int i;
    for (i = 0; i < 7; i++) {
        barred(); ForeColor(list[i][0]); BackColor(list[i][1]);
        copy(&source, rect(0, 0, 16, 32), rect(4, 4, 20, 36), srcCopy, 0);
        sprintf(label, "colors %ld on %ld", list[i][0], list[i][1]);
        picture(label);
    }
}

static void places(void)
{
    BitMap moved = source;
    Rect s, d;

    moved.bounds = rect(10, 20, 26, 52);
    plain(); copy(&moved, rect(10, 20, 26, 52), rect(4, 4, 20, 36), srcCopy, 0);
    picture("source bounds not at 0,0");

    barred(); s = rect(0, 0, 16, 32); d = rect(4, 4, 20, 36);
    copy(&source, s, d, srcCopy, 0);
    s = d; d = rect(7, 9, 23, 41);
    CopyBits(&port.portBits, &port.portBits, &s, &d, srcCopy, 0);
    picture("overlapping copy down and right");
    barred(); s = rect(0, 0, 16, 32); d = rect(7, 9, 23, 41);
    copy(&source, s, d, srcCopy, 0);
    s = d; d = rect(4, 4, 20, 36);
    CopyBits(&port.portBits, &port.portBits, &s, &d, srcCopy, 0);
    picture("overlapping copy up and left");
}

static void masks(void)
{
    Rect s = rect(0, 0, 16, 16), m = rect(0, 0, 16, 16), d = rect(4, 4, 20, 20);

    barred(); CopyMask(&source, &maskMap, &port.portBits, &s, &m, &d);
    d = rect(4, 24, 20, 40); s = rect(0, 16, 16, 32);
    CopyMask(&source, &maskMap, &port.portBits, &s, &m, &d);
    picture("CopyMask");
    barred(); s = rect(0, 0, 16, 16); d = rect(0, 0, 32, 32);
    CopyMask(&source, &maskMap, &port.portBits, &s, &m, &d);
    d = rect(2, 40, 13, 51);
    CopyMask(&source, &maskMap, &port.portBits, &s, &m, &d);
    picture("CopyMask scaled");
    barred(); ForeColor(whiteColor); BackColor(blackColor);
    s = rect(0, 0, 16, 16); d = rect(4, 4, 20, 20);
    CopyMask(&source, &maskMap, &port.portBits, &s, &m, &d);
    picture("CopyMask with white on black");
    barred(); HidePen(); d = rect(4, 4, 20, 20);
    CopyMask(&source, &maskMap, &port.portBits, &s, &m, &d);
    picture("CopyMask with the pen hidden");
    barred(); { Rect r = rect(8, 8, 14, 14); ClipRect(&r); }
    CopyMask(&source, &maskMap, &port.portBits, &s, &m, &d);
    picture("CopyMask with a clip region");
}

int main(void)
{
    static const unsigned char name[] = { 12, 'C','o','p','y','B','i','t','s','.','t','x','t' };

    InitGraf(&qd.thePort);
    if (Create(name, 0, 'Grph', 'TEXT') != noErr) return 1;
    if (FSOpen(name, 0, &out) != noErr) return 2;
    OpenPort(&port);
    bitmap(&source, sourceBits, 4, 16, 32);
    bitmap(&maskMap, maskBits, 2, 16, 16);
    bitmap(&destination, pixels, 8, 32, 64);
    bitmap(&second, other, 8, 32, 64);

    modes();
    scaling();
    clipping();
    colors();
    places();
    masks();

    line("done");
    FSClose(out);
    FlushVol(0, 0);
    return 0;
}
