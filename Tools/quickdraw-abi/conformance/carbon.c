/*
 * The part of the API Carbon added, from C, against the installed library:
 *
 *   cc -I<prefix>/include/QuickDraw carbon.c -L<prefix>/lib -lQuickDraw
 *
 * It prints nothing but a count when every check holds.
 */
#include <stdio.h>
#include <stdlib.h>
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

static int isRect(const Rect *r, int top, int left, int bottom, int right)
{
    return r->top == top && r->left == left && r->bottom == bottom && r->right == right;
}

static CGrafPtr world(int depth, int top, int left, int bottom, int right)
{
    GWorldPtr port = NULL;
    Rect r;
    SetRect(&r, left, top, right, bottom);
    CHECK(NewGWorld(&port, depth, &r, NULL, NULL, 0) == noErr);
    return port;
}

static int isBlack(int h, int v)
{
    RGBColor c;
    GetCPixel(h, v, &c);
    return c.red == 0 && c.green == 0 && c.blue == 0;
}

static void globals(void)
{
    Pattern p;
    Cursor arrow;
    BitMap screen;

    CHECK(GetQDGlobalsBlack(&p) == &p && p.pat[0] == 0xFF);
    CHECK(GetQDGlobalsWhite(&p) == &p && p.pat[0] == 0);
    CHECK(GetQDGlobalsGray(&p) == &p && p.pat[0] == 0xAA && p.pat[1] == 0x55);
    CHECK(GetQDGlobalsLightGray(&p) == &p && p.pat[0] == 0x88);
    CHECK(GetQDGlobalsDarkGray(&p) == &p && p.pat[0] == 0x77);
    CHECK(GetQDGlobalsArrow(&arrow) == &arrow && memcmp(&arrow, &qd.arrow, sizeof arrow) == 0);
    arrow.hotSpot.v = 5;
    SetQDGlobalsArrow(&arrow);
    CHECK(qd.arrow.hotSpot.v == 5);
    SetQDGlobalsRandomSeed(1);
    CHECK(Random() == 16807 && GetQDGlobalsRandomSeed() == 16807);
    CHECK(GetQDGlobalsScreenBits(&screen) == &screen && screen.rowBytes == qd.screenBits.rowBytes);
    SetQDError(-108);
    CHECK(QDError() == -108);
    SetQDError(noErr);
}

static void accessors(void)
{
    CGrafPtr port = world(32, 10, 20, 90, 120), other = world(8, 0, 0, 20, 20), old = NULL;
    Rect r;
    Point p;
    RGBColor c, kept;
    RgnHandle rgn = NewRgn(), read = NewRgn();
    PixPatHandle pattern = NewPixPat(), given = NewPixPat();
    CQDProcs procs;

    SetGWorld(port, NULL);
    CHECK(GetPortBounds(port, &r) == &r && isRect(&r, 10, 20, 90, 120));
    CHECK(IsValidPort(port) && !IsValidPort(NULL) && IsPortColor(port) && IsPortOffscreen(port));
    CHECK(GetPortPixMap(port) == GetGWorldPixMap(port));

    SetPortTextFont(port, 4);
    SetPortTextSize(port, 9);
    SetPortTextFace(port, bold + italic);
    SetPortTextMode(port, srcXor);
    CHECK(GetPortTextFont(port) == 4 && GetPortTextSize(port) == 9 && GetPortTextFace(port) == 3 && GetPortTextMode(port) == srcXor);
    SetPt(&p, 5, 7);
    SetPortPenSize(port, p);
    SetPortPenMode(port, patXor);
    SetPt(&p, 0, 0);
    CHECK(GetPortPenSize(port, &p) == &p && p.h == 5 && p.v == 7 && GetPortPenMode(port) == patXor);
    MoveTo(33, 44);
    CHECK(GetPortPenLocation(port, &p) == &p && p.h == 33 && p.v == 44);
    HidePen();
    CHECK(GetPortPenVisibility(port) == -1);
    ShowPen();
    SpaceExtra(0x18000);
    CHECK(GetPortSpExtra(port) == 0x18000);
    SetPortFracHPenLocation(port, 0x1234);
    CHECK(GetPortFracHPenLocation(port) == 0x1234);

    c.red = 0x1111; c.green = 0x2222; c.blue = 0x3333;
    SetPortOpColor(port, &c);
    CHECK(GetPortOpColor(port, &kept) == &kept && kept.green == 0x2222);
    HiliteColor(&c);
    CHECK(GetPortHiliteColor(port, &kept) == &kept && kept.blue == 0x3333);
    RGBForeColor(&c);
    CHECK(GetPortForeColor(port, &kept) == &kept && kept.red == 0x1111);
    RGBBackColor(&c);
    CHECK(GetPortBackColor(port, &kept) == &kept && kept.red == 0x1111);

    SetRectRgn(rgn, 30, 20, 60, 50);
    SetPortClipRegion(port, rgn);
    CHECK(GetPortClipRegion(port, read) == read && EqualRgn(read, rgn));
    SetRectRgn(rgn, 40, 30, 100, 80);
    SetPortVisibleRegion(port, rgn);
    CHECK(GetPortVisibleRegion(port, read) == read && EqualRgn(read, rgn));
    SetRectRgn(rgn, 0, 0, 200, 200);
    SectRegionWithPortClipRegion(port, rgn);
    SectRegionWithPortVisibleRegion(port, rgn);
    CHECK(GetRegionBounds(rgn, &r) == &r && isRect(&r, 30, 40, 50, 60));
    CHECK(!IsPortClipRegionEmpty(port) && !IsPortVisibleRegionEmpty(port));
    SetEmptyRgn(rgn);
    SetPortClipRegion(port, rgn);
    CHECK(IsPortClipRegionEmpty(port));

    SetRect(&r, 0, 0, 50, 40);
    SetPortBounds(port, &r);
    CHECK(isRect(GetPortBounds(port, &r), 0, 0, 40, 50) && isRect(GetPixBounds(GetPortPixMap(port), &r), 10, 20, 90, 120));

    MakeRGBPat(pattern, &c);
    SetPortPenPixPat(port, pattern);
    CHECK(GetPortPenPixPat(port, given) == given && (**given).patType == 2);
    SetPortBackPixPat(port, pattern);
    CHECK(GetPortBackPixPat(port, given) == given && (**given).patType == 2);
    CHECK(GetPortFillPixPat(port, given) == given && (**given).patType == 0);
    PenNormal();
    BackPat(&qd.white);

    SetStdCProcs(&procs);
    SetPortGrafProcs(port, &procs);
    CHECK(GetPortGrafProcs(port) == &procs);
    SetPortGrafProcs(port, NULL);
    CHECK(GetPortGrafProcs(port) == NULL);

    CHECK(QDSwapPort(other, &old) && old == port && GetQDGlobalsThePort() == other);
    CHECK(!QDSwapPort(other, NULL));

    DisposePixPat(pattern);
    DisposePixPat(given);
    DisposeRgn(rgn);
    DisposeRgn(read);
    DisposeGWorld(port);
    DisposeGWorld(other);

    port = CreateNewPort();
    CHECK(IsValidPort(port) && IsPortColor(port) && !IsPortOffscreen(port));
    DisposePort(port);
    CHECK(QDError() == noErr);
    GetPortTextFont(NULL);
    CHECK(QDError() == paramErr);
}

/* A recording taken out of a port and put back goes on where it was. */
static void recordings(void)
{
    CGrafPtr port = world(32, 0, 0, 40, 40);
    RgnHandle rgn = NewRgn();
    PolyHandle poly;
    PicHandle picture;
    Handle saved;
    Rect r;

    SetGWorld(port, NULL);
    OpenRgn();
    SetRect(&r, 0, 0, 10, 10);
    FrameRect(&r);
    CHECK(IsPortRegionBeingDefined(port));
    saved = SwapPortRegionSaveHandle(port, NULL);
    CHECK(saved != NULL && !IsPortRegionBeingDefined(port));
    SetRect(&r, 20, 20, 30, 30);
    FrameRect(&r);
    CHECK(SwapPortRegionSaveHandle(port, saved) == NULL && IsPortRegionBeingDefined(port));
    CloseRgn(rgn);
    CHECK(isRect(GetRegionBounds(rgn, &r), 0, 0, 10, 10));

    poly = OpenPoly();
    MoveTo(0, 0);
    LineTo(5, 5);
    CHECK(IsPortPolyBeingDefined(port));
    saved = SwapPortPolySaveHandle(port, NULL);
    LineTo(30, 30);
    SwapPortPolySaveHandle(port, saved);
    ClosePoly();
    CHECK((**poly).polyBBox.right == 5);
    KillPoly(poly);

    SetRect(&r, 1, 2, 11, 22);
    picture = OpenPicture(&r);
    CHECK(IsPortPictureBeingDefined(port));
    saved = SwapPortPicSaveHandle(port, NULL);
    CHECK(saved != NULL && !IsPortPictureBeingDefined(port));
    SwapPortPicSaveHandle(port, saved);
    ClosePicture();
    memset(&r, 0, sizeof r);
    CHECK(QDGetPictureBounds(picture, &r) == &r && isRect(&r, 2, 1, 22, 11));
    KillPicture(picture);
    DisposeRgn(rgn);
    DisposeGWorld(port);
}

static int calls, rows[8], stop;

static OSStatus eachRect(UInt16 message, RgnHandle rgn, const Rect *rect, void *data)
{
    CHECK(rgn != NULL && data == &calls);
    if (message == kQDRegionToRectsMsgParse) rows[calls] = rect->top * 100 + rect->left;
    calls++;
    return message == kQDRegionToRectsMsgParse && calls == stop ? 1234 : noErr;
}

static void coordinates(void)
{
    CGrafPtr port = world(32, 0, 0, 80, 100);
    RgnHandle rgn = NewRgn(), hole = NewRgn();
    RegionToRectsUPP upp = NewRegionToRectsUPP(eachRect);
    Point p, q;
    Rect r;

    SetGWorld(port, NULL);
    SetOrigin(15, -25);
    SetPt(&p, 3, 4);
    q = p;
    LocalToGlobal(&q);
    CHECK(QDLocalToGlobalPoint(port, &p) == &p && EqualPt(p, q));
    CHECK(QDGlobalToLocalPoint(port, &p) == &p && p.h == 3 && p.v == 4);
    SetRect(&r, 15, -25, 20, 0);
    CHECK(QDLocalToGlobalRect(port, &r) == &r && isRect(&r, 0, 0, 25, 5));
    CHECK(QDGlobalToLocalRect(port, &r) == &r && isRect(&r, -25, 15, 0, 20));
    SetRectRgn(rgn, 15, -25, 20, 0);
    CHECK(QDLocalToGlobalRegion(port, rgn) == rgn && isRect(GetRegionBounds(rgn, &r), 0, 0, 25, 5));
    CHECK(QDGlobalToLocalRegion(port, rgn) == rgn && isRect(GetRegionBounds(rgn, &r), -25, 15, 0, 20));
    SetPt(&p, 10, 20);
    SetPt(&q, 13, 15);
    CHECK(DeltaPoint(p, q) == 0x5FFFD && deltapoint(&p, &q) == 0x5FFFD);
    CHECK(SlopeFromAngle(45) == -0x10000 && AngleFromSlope(-0x10000) == 45);

    /* Two bands of two rectangles. */
    SetRectRgn(rgn, 0, 0, 30, 10);
    SetRectRgn(hole, 10, 0, 20, 10);
    DiffRgn(rgn, hole, rgn);
    SetRectRgn(hole, 1, 10, 2, 20);
    UnionRgn(rgn, hole, rgn);
    CHECK(!IsRegionRectangular(rgn) && IsRegionRectangular(hole) && IsValidRgnHandle(rgn) && !IsValidRgnHandle(NULL));
    CHECK(QDRegionToRects(rgn, kQDParseRegionFromTopLeft, upp, &calls) == noErr);
    CHECK(calls == 5 && rows[1] == 0 && rows[2] == 20 && rows[3] == 1001);
    calls = 0;
    CHECK(QDRegionToRects(rgn, kQDParseRegionFromBottomRight, upp, &calls) == noErr);
    CHECK(calls == 5 && rows[1] == 1001 && rows[2] == 20 && rows[3] == 0);
    calls = 0;
    stop = 2;
    CHECK(QDRegionToRects(rgn, kQDParseRegionFromTopLeft, upp, &calls) == noErr && calls == 3);
    DisposeRegionToRectsUPP(upp);
    DisposeRgn(rgn);
    DisposeRgn(hole);
    DisposeGWorld(port);
}

static void pixels(void)
{
    unsigned char *memory = calloc(3, 32);
    GWorldPtr port = NULL;
    Rect r, s;
    RGBColor c;
    RgnHandle rgn = NewRgn();
    QDRegionBitsRef bits;
    Pattern lines;
    Point p;

    SetRect(&r, 0, 0, 4, 3);
    memory[1] = 0x77;
    CHECK(NewGWorldFromPtr(&port, 32, &r, NULL, NULL, 0, (Ptr)memory, 32) == noErr);
    CHECK(GetPixBaseAddr(GetGWorldPixMap(port)) == (Ptr)memory && GetPixRowBytes(GetGWorldPixMap(port)) == 32);
    CHECK(GetPixDepth(GetGWorldPixMap(port)) == 32);
    SetGWorld(port, NULL);
    c.red = 0xFFFF; c.green = 0x8080; c.blue = 0x4040;
    RGBForeColor(&c);
    SetRect(&s, 1, 1, 2, 2);
    PaintRect(&s);
    CHECK(memory[37] == 0xFF && memory[38] == 0x80 && memory[39] == 0x40 && memory[1] == 0x77);
    DisposeGWorld(port);
    CHECK(memory[37] == 0xFF);
    CHECK(NewGWorldFromPtr(&port, 32, &r, NULL, NULL, 0, NULL, 32) == paramErr);
    CHECK(NewGWorldFromPtr(&port, 32, &r, NULL, NULL, 0, (Ptr)memory, 8) == paramErr);
    free(memory);

    port = world(32, 0, 0, 20, 20);
    SetGWorld(port, NULL);
    CHECK(LockPortBits((GrafPtr)port) == noErr && UnlockPortBits((GrafPtr)port) == noErr);
    CHECK(!QDIsPortBuffered(port) && !QDIsPortBufferDirty(port));
    SetRectRgn(rgn, 1, 1, 5, 5);
    CHECK(QDSetDirtyRegion(port, rgn) == paramErr && QDAddRegionToDirtyRegion(port, rgn) == noErr);
    CHECK(QDAddRectToDirtyRegion(port, &r) == noErr && QDGetDirtyRegion(port, rgn) == noErr && EmptyRgn(rgn));

    SetRect(&r, 0, 0, 20, 20);
    EraseRect(&r);
    SetRect(&s, 2, 2, 8, 8);
    PaintRect(&s);
    SetRectRgn(rgn, 0, 0, 10, 10);
    bits = QDSaveRegionBits(rgn);
    CHECK(bits != NULL);
    EraseRect(&r);
    SetRectRgn(rgn, 0, 0, 5, 20);
    CHECK(QDRestoreRegionBits(rgn, bits) == noErr);
    CHECK(isBlack(3, 3) && !isBlack(6, 3) && !isBlack(1, 1));
    CHECK(QDRestoreRegionBits(rgn, NULL) == paramErr && QDDisposeRegionBits(QDSaveRegionBits(rgn)) == noErr);

    /* The example the pattern origin is for: a pattern keeps to the pixels
     * when the port's origin moves. */
    memset(&lines, 0x80, sizeof lines);
    FillRect(&r, &lines);
    CHECK(isBlack(0, 0) && isBlack(8, 0) && !isBlack(5, 0));
    SetOrigin(3, 0);
    SetPt(&p, -3, 0);
    QDSetPatternOrigin(p);
    SetPt(&p, 0, 0);
    QDGetPatternOrigin(&p);
    CHECK(p.h == -3 && p.v == 0);
    FillRect(GetPortBounds(port, &r), &lines);
    CHECK(isBlack(3, 0) && isBlack(11, 0) && !isBlack(8, 0));
    DisposeRgn(rgn);
    DisposeGWorld(port);
}

static int drawn;

static void countText(short count, const void *text, Point numer, Point denom)
{
    drawn += count;
    StdText(count, (Ptr)text, numer, denom);
}

static void countRect(GrafVerb verb, const Rect *r)
{
    drawn++;
    StdRect(verb, r);
}

static Boolean secondIsRightToLeft(short format, void *data)
{
    (void)data;
    return format == 2 || format == 3;
}

static void text(void)
{
    CGrafPtr port = world(32, 0, 0, 60, 300);
    char *line = "ab cd e", packed[40], unpacked[40], *from, *to;
    int length = 7, plain, i;
    short locations[8], order[4];
    Point one, pen;
    Boolean leading;
    Fixed left;
    SInt32 offset;
    OffsetTable offsets;
    Str255 string;
    CQDProcs procs;
    QDTextUPP upp = NewQDTextUPP(countText);
    QDRectUPP rectUPP = NewQDRectUPP(countRect);
    Rect r;

    SetPt(&one, 1, 1);
    SetGWorld(port, NULL);
    plain = TextWidth(line, 0, length);

    MeasureJustified(line, length, 0x60000, (Ptr)locations, onlyStyleRun, one, one);
    CHECK(locations[0] == 0 && locations[2] == TextWidth(line, 0, 2) && locations[3] == TextWidth(line, 0, 3) + 3);
    CHECK(locations[7] == plain + 6);
    for (i = 0; i <= length; i++) CHECK(CharToPixel(line, length, 0x60000, i, 1, onlyStyleRun, one, one) == locations[i]);
    CHECK(PixelToChar(line, length, 0x60000, 0, &leading, &left, onlyStyleRun, one, one) == 0 && !leading && left == -0x10000);
    CHECK(PixelToChar(line, length, 0x60000, (Fixed)(locations[4] - 1) << 16, &leading, &left, onlyStyleRun, one, one) == 4 && !leading);
    CHECK(PixelToChar(line, length, 0x60000, (Fixed)(plain + 10) << 16, &leading, &left, onlyStyleRun, one, one) == 7 && left == 0x40000);
    CHECK(PortionLine(line, length, onlyStyleRun, one, one) == 2 * 0x6000 && VisibleLength("ab  ", 4) == 2);

    SetStdCProcs(&procs);
    procs.textProc = upp;
    procs.rectProc = rectUPP;
    SetPortGrafProcs(port, &procs);
    MoveTo(10, 30);
    DrawJustified(line, length, 0x60000, onlyStyleRun, one, one);
    GetPen(&pen);
    CHECK(drawn == 5 && pen.h == 10 + plain + 6 && pen.v == 30);
    SetRect(&r, 0, 0, 5, 5);
    drawn = 0;
    InvokeQDRectUPP(paint, &r, rectUPP);
    InvokeQDTextUPP(2, line, one, one, upp);
    CHECK(drawn == 3);
    SetPortGrafProcs(port, NULL);
    DisposeQDTextUPP(upp);
    DisposeQDRectUPP(rectUPP);

    HiliteText(line, length, 5, 2, offsets);
    CHECK(offsets[0].offFirst == 5 && offsets[0].offSecond == 2 && offsets[1].offFirst == offsets[1].offSecond);
    GetFormatOrder((FormatOrderPtr)order, 1, 4, 0, NewStyleRunDirectionUPP(secondIsRightToLeft), NULL);
    CHECK(order[0] == 1 && order[1] == 3 && order[2] == 2 && order[3] == 4);
    GetFormatOrder((FormatOrderPtr)order, 1, 4, 1, NewStyleRunDirectionUPP(secondIsRightToLeft), NULL);
    CHECK(order[0] == 4 && order[1] == 3 && order[2] == 2 && order[3] == 1);

    left = (Fixed)(plain - 1) << 16;
    offset = 1;
    CHECK(StyledLineBreak(line, length, 0, length, 0, &left, &offset) == smBreakWord && offset == 6);
    left = (Fixed)(plain + 5) << 16;
    CHECK(StyledLineBreak(line, length, 0, length, 0, &left, &offset) == smBreakOverflow && offset == 7 && left == 0x50000);
    left = (Fixed)(TextWidth("wonder", 0, 6)) << 16;
    offset = 1;
    CHECK(StyledLineBreak("wonderful", 9, 0, 9, 0, &left, &offset) == smBreakChar && offset == 5);
    left = (Fixed)(TextWidth("wonder", 0, 6)) << 16;
    offset = 0;
    CHECK(StyledLineBreak("wonderful", 9, 0, 9, 0, &left, &offset) == smBreakWord && offset == 0);

    memcpy(string, "\011Macintosh", 10);
    CHECK(TruncString(StringWidth(string), string, truncEnd) == notTruncated && string[0] == 9);
    CHECK(TruncString(StringWidth(string) - 1, string, truncEnd) == truncated && string[string[0]] == 0xC9);
    CHECK(TruncString(0, string, truncEnd) == truncErr);
    memcpy(string, "\011Macintosh", 10);
    CHECK(TruncString(StringWidth(string) - 1, string, truncMiddle) == truncated && string[1] == 'M' && string[string[0]] == 'h');

    QDTextBounds(2, "ab", &r);
    CHECK(r.top < 0 && r.bottom > 0 && r.right - r.left == TextWidth("ab", 0, 2));

    /* CharExtra widens every character but a space, and more at a larger
     * size. Rounded down, so 2 points on three of them come to 5. */
    plain = TextWidth("ab c", 0, 4);
    CharExtra(0x20000);
    CHECK(TextWidth("ab c", 0, 4) == plain + 5 && GetPortChExtra(port) != 0);
    TextSize(24);
    CharExtra(0);
    plain = TextWidth("ab c", 0, 4);
    TextSize(12);
    CharExtra(0x20000);
    TextSize(24);
    CHECK(TextWidth("ab c", 0, 4) > plain + 6);

    CHECK(QDSwapTextFlags(kQDUseCGTextMetrics) == 0 && SwapQDTextFlags(0) == kQDUseCGTextMetrics);
    CHECK(QDSwapPortTextFlags(port, kQDUseCGTextRendering) == 0);
    CHECK(QDSwapPortTextFlags(port, (UInt32)kQDDontChangeFlags) == kQDUseCGTextRendering);

    memcpy(packed, "aaaaaabcdefffff", 15);
    from = packed;
    to = unpacked;
    PackBits(&from, &to, 15);
    CHECK(from == packed + 15 && to - unpacked < 15);
    length = (int)(to - unpacked);
    from = unpacked;
    to = packed + 20;
    UnpackBits(&from, &to, 15);
    CHECK(from == unpacked + length && memcmp(packed, packed + 20, 15) == 0);
    DisposeGWorld(port);
}

int main(void)
{
    InitGraf(&qd.thePort);
    globals();
    accessors();
    recordings();
    coordinates();
    pixels();
    text();
    CHECK(GetPicture(128) == NULL && QDError() == -192);

    printf("%d checks, %d failures\n", checks, failures);
    return failures != 0;
}
