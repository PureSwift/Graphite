/*
 * Ports and drawing from C, against the installed library:
 *
 *   cc -I<prefix>/include/QuickDraw drawing.c -L<prefix>/lib -lQuickDraw
 *
 * It prints nothing but a count when every check holds.
 */
#include <stdio.h>
#include <string.h>

#include <Quickdraw.h>

static int failures, checks;

#define CHECK(condition)                                            \
    do {                                                            \
        checks++;                                                   \
        if (!(condition)) {                                         \
            failures++;                                             \
            printf("%s:%d: %s\n", __FILE__, __LINE__, #condition);  \
        }                                                           \
    } while (0)

static QDGlobals qd;
static GrafPort port;
static unsigned char pixels[4 * 16];

/* The black pixels of the 32 by 16 bitmap. */
static int black(void)
{
    int count = 0, h, v;
    for (v = 0; v < 16; v++)
        for (h = 0; h < 32; h++)
            count += (pixels[v * 4 + h / 8] >> (7 - h % 8)) & 1;
    return count;
}

static int rects;

static void countRect(GrafVerb verb, const Rect *r)
{
    rects++;
    StdRect(verb, r);
}

static void clear(void)
{
    memset(pixels, 0, sizeof pixels);
}

int main(void)
{
    BitMap bits;
    Rect box, r;
    RgnHandle rgn;
    GrafPtr current;

    InitGraf(&qd.thePort);
    CHECK(qd.thePort == NULL);
    CHECK(qd.screenBits.rowBytes == 80);
    CHECK(qd.screenBits.bounds.right == 640 && qd.screenBits.bounds.bottom == 480);
    CHECK(qd.gray.pat[0] == 0xAA && qd.gray.pat[1] == 0x55);
    CHECK(qd.black.pat[7] == 0xFF && qd.white.pat[7] == 0);
    CHECK(qd.arrow.hotSpot.h == 1 && qd.arrow.hotSpot.v == 1);

    OpenPort(&port);
    GetPort(&current);
    CHECK(current == &port && qd.thePort == &port);

    SetRect(&box, 0, 0, 32, 16);
    bits.baseAddr = (Ptr)pixels;
    bits.rowBytes = 4;
    bits.bounds = box;
    SetPortBits(&bits);
    port.portRect = box;
    RectRgn(port.visRgn, &box);

    SetRect(&r, 2, 2, 10, 6);
    PaintRect(&r);
    CHECK(black() == 32);
    CHECK(GetPixel(2, 2) && GetPixel(9, 5));
    CHECK(!GetPixel(10, 2) && !GetPixel(2, 6));
    InvertRect(&r);
    CHECK(black() == 0);

    FrameRect(&r);
    CHECK(black() == 8 * 4 - 6 * 2);
    EraseRect(&box);
    CHECK(black() == 0);

    FillRect(&box, &qd.gray);
    CHECK(black() == 32 * 16 / 2);
    CHECK(port.fillPat.pat[0] == 0xAA);

    clear();
    ClipRect(&r);
    PaintRect(&box);
    CHECK(black() == 32);
    ClipRect(&box);

    clear();
    MoveTo(0, 0);
    LineTo(31, 0);
    CHECK(black() == 32 && port.pnLoc.h == 31 && port.pnLoc.v == 0);
    Line(0, 15);
    CHECK(black() == 32 + 15 && port.pnLoc.v == 15);

    clear();
    HidePen();
    PaintRect(&box);
    LineTo(0, 0);
    CHECK(black() == 0 && port.pnLoc.h == 0);
    ShowPen();

    SetOrigin(100, 200);
    SetRect(&r, 100, 200, 101, 201);
    RectRgn(port.clipRgn, &port.portRect);
    PaintRect(&r);
    CHECK(black() == 1 && pixels[0] == 0x80);
    SetOrigin(0, 0);
    ClipRect(&box);

    clear();
    rgn = NewRgn();
    SetRectRgn(rgn, 1, 1, 5, 5);
    PaintRgn(rgn);
    CHECK(black() == 16);
    DisposeRgn(rgn);

    clear();
    SetRect(&r, 0, 0, 16, 16);
    PaintOval(&r);
    CHECK(black() > 16 * 16 / 2 && black() < 16 * 16);
    CHECK(GetPixel(8, 8) && !GetPixel(0, 0));

    clear();
    PaintArc(&r, 0, 90);
    CHECK(GetPixel(10, 4) && !GetPixel(4, 4) && !GetPixel(10, 12));

    clear();
    PaintRoundRect(&r, 8, 8);
    CHECK(GetPixel(8, 8) && !GetPixel(0, 0));

    clear();
    SetRect(&r, 0, 0, 1, 1);
    PaintRect(&r);
    rgn = NewRgn();
    ScrollRect(&box, 4, 2, rgn);
    CHECK(black() == 1 && GetPixel(4, 2));
    CHECK((**rgn).rgnBBox.right == 32 && (**rgn).rgnBBox.bottom == 16);
    CHECK(BitMapToRegion(rgn, &port.portBits) == noErr);
    CHECK((**rgn).rgnSize == 10 && (**rgn).rgnBBox.left == 4 && (**rgn).rgnBBox.top == 2);
    DisposeRgn(rgn);

    {
        PolyHandle poly;
        Point point;
        Rect from, to;

        clear();
        poly = OpenPoly();
        CHECK(poly != NULL && port.pnVis == -1 && port.polySave != NULL);
        MoveTo(2, 2);
        LineTo(10, 2);
        LineTo(10, 8);
        LineTo(2, 8);
        LineTo(2, 2);
        ClosePoly();
        CHECK(black() == 0 && port.pnVis == 0 && port.polySave == NULL);
        CHECK((**poly).polySize == 30 && (**poly).polyBBox.right == 10 && (**poly).polyPoints[1].h == 10);
        PaintPoly(poly);
        CHECK(black() == 8 * 6);

        clear();
        rgn = NewRgn();
        OpenRgn();
        CHECK(port.pnVis == -1 && port.rgnSave != NULL);
        FramePoly(poly);
        CloseRgn(rgn);
        CHECK(black() == 0 && port.pnVis == 0 && port.rgnSave == NULL);
        CHECK((**rgn).rgnSize == 10 && (**rgn).rgnBBox.left == 2 && (**rgn).rgnBBox.bottom == 8);
        DisposeRgn(rgn);
        KillPoly(poly);

        SetRect(&from, 0, 0, 10, 10);
        SetRect(&to, 0, 0, 25, 25);
        SetPt(&point, 1, 3);
        MapPt(&point, &from, &to);
        CHECK(point.h == 3 && point.v == 8);
    }

    {
        static unsigned char dots[2 * 4] = { 0xC0, 0x00, 0xC0, 0x00, 0, 0, 0, 0 };
        BitMap source;
        Rect from, to;

        source.baseAddr = (Ptr)dots;
        source.rowBytes = 2;
        SetRect(&source.bounds, 0, 0, 16, 4);
        clear();
        SetRect(&from, 0, 0, 2, 2);
        SetRect(&to, 4, 4, 8, 8);
        CopyBits(&source, &port.portBits, &from, &to, srcCopy, NULL);
        CHECK(black() == 16 && GetPixel(4, 4) && GetPixel(7, 7));
        CopyMask(&source, &source, &port.portBits, &from, &from, &to);
        CHECK(black() == 16);
        CopyBits(&source, &port.portBits, &from, &to, srcXor, NULL);
        CHECK(black() == 0 && QDError() == noErr);
    }

    {
        /* The built-in font: no other can be added from C. */
        static unsigned char hi[] = { 2, 'H', 'i' };
        FontInfo info;
        short places[3];

        clear();
        TextSize(12);
        GetFontInfo(&info);
        CHECK(info.ascent > 0 && info.widMax > 0);
        MoveTo(1, 12);
        DrawString(hi);
        CHECK(black() > 0 && port.pnLoc.h == 1 + StringWidth(hi));
        CHECK(StringWidth(hi) == CharWidth('H') + CharWidth('i'));
        CHECK(TextWidth((Ptr)hi, 1, 2) == StringWidth(hi));
        MeasureText(2, (Ptr)(hi + 1), (Ptr)places);
        CHECK(places[0] == 0 && places[1] == CharWidth('H') && places[2] == StringWidth(hi));
        CHECK(QDError() == noErr);
    }

    {
        GWorldPtr world = NULL;
        CGrafPtr old;
        GDHandle device;
        PixMapHandle map;
        RGBColor red = { 0xFFFF, 0, 0 }, color;
        Rect all;

        SetRect(&all, 0, 0, 32, 16);
        CHECK(NewGWorld(&world, 32, &all, NULL, NULL, 0) == noErr && world != NULL);
        map = GetGWorldPixMap(world);
        CHECK(map == world->portPixMap && (**map).pixelSize == 32);
        CHECK(((GrafPtr)world)->portRect.right == 32 && ((GrafPtr)world)->visRgn == world->visRgn);
        GetGWorld(&old, &device);
        CHECK(old == (CGrafPtr)&port && device == GetMainDevice());
        SetGWorld(world, NULL);
        CHECK(GetGDevice() == GetGWorldDevice(world) && (**GetGDevice()).gdRect.bottom == 16);
        CHECK(LockPixels(map) && GetPixBaseAddr(map) == (**map).baseAddr);
        EraseRect(&all);
        RGBForeColor(&red);
        PaintRect(&all);
        GetCPixel(3, 3, &color);
        CHECK(color.red == 0xFFFF && color.green == 0 && color.blue == 0);
        CHECK(world->fgColor == 0xFF0000);
        ForeColor(blackColor);
        SetGWorld(old, device);
        clear();
        CopyBits(&((GrafPtr)world)->portBits, &port.portBits, &all, &all, srcCopy, NULL);
        CHECK(black() == 32 * 16);
        UnlockPixels(map);
        SetRect(&all, 0, 0, 64, 16);
        UpdateGWorld(&world, 8, &all, NULL, NULL, clipPix);
        CHECK(QDError() == noErr && world->portRect.right == 64 && (**world->portPixMap).pixelSize == 8);
        DisposeGWorld(world);
        CHECK(QDError() == noErr);
    }

    {
        unsigned char bytes[2] = { 0, 0 };
        Rect all, bounds;
        BitMap screen;
        RGBColor red = { 0xFFFF, 0, 0 }, back;
        HSVColor hsv;
        Point corner = { 0, 10 };
        short angle = 0;

        StuffHex((Ptr)bytes, (ConstStringPtr)"\4C0DE");
        CHECK(bytes[0] == 0xC0 && bytes[1] == 0xDE);
        SetRect(&all, 0, 0, 10, 10);
        PtToAngle(&all, corner, &angle);
        CHECK(angle == 45);
        qd.randSeed = 1;
        CHECK(Random() == 16807 && qd.randSeed == 16807);
        RGB2HSV(&red, &hsv);
        HSV2RGB(&hsv, &back);
        CHECK(hsv.hue == 0 && hsv.value == 0xFFFF && back.red == 0xFFFF && back.green == 1);
        GetPortBounds((CGrafPtr)&port, &bounds);
        CHECK(bounds.right == port.portRect.right && bounds.bottom == port.portRect.bottom);
        CHECK(GetPortBitMapForCopyBits((CGrafPtr)&port) == &port.portBits);
        GetQDGlobalsScreenBits(&screen);
        CHECK(screen.baseAddr == qd.screenBits.baseAddr);
    }

    /* A picture draws again what was recorded, here and twice the size, through
     * a procedure of the program's if it has one. */
    {
        Rect small, frame, twice;
        PicHandle picture;
        QDProcs procs;
        PictInfo info;

        SetPort(&port);
        SetRect(&small, 1, 1, 3, 3);
        SetRect(&frame, 0, 0, 8, 8);
        SetRect(&twice, 0, 0, 16, 16);
        ForeColor(blackColor);
        PenNormal();
        ClipRect(&port.portRect);
        clear();
        picture = OpenPicture(&frame);
        PaintRect(&small);
        ClosePicture();
        CHECK(picture != NULL && black() == 0);
        CHECK((**picture).picFrame.right == 8 && (**picture).picSize > 10);
        DrawPicture(picture, &frame);
        CHECK(black() == 4);
        clear();
        DrawPicture(picture, &twice);
        CHECK(black() == 16);
        CHECK(GetPictInfo(picture, &info, 0, 0, 0, 0) == noErr && info.rectCount == 1);

        SetStdProcs(&procs);
        procs.rectProc = countRect;
        port.grafProcs = &procs;
        clear();
        DrawPicture(picture, &frame);
        CHECK(rects == 1 && black() == 4);
        port.grafProcs = NULL;
        KillPicture(picture);
    }

    /* A palette keeps what it is given. */
    {
        PaletteHandle palette = NewPalette(2, NULL, pmTolerant, 0);
        RGBColor red = { 0xFFFF, 0, 0 }, kept = { 0, 0, 0 };

        SetEntryColor(palette, 1, &red);
        GetEntryColor(palette, 1, &kept);
        CHECK((**palette).pmEntries == 2 && kept.red == 0xFFFF && kept.green == 0);
        DisposePalette(palette);
    }

    ClosePort(&port);
    clear();
    PaintRect(&box);
    CHECK(black() == 0);

    printf("%d checks, %d failures\n", checks, failures);
    return failures != 0;
}
