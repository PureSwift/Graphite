/* Prints what Carbon's QuickDraw accessors answer: a port's fields read and
 * set through calls, QuickDraw's globals, local and global coordinates, the
 * rectangles of a region, pixel maps' fields, worlds over a program's own
 * pixels, and the calls that lay out a line of text.
 *
 * The same source builds against Carbon and against libQuickDraw
 * (-DGRAPHITE), so the two outputs can be compared. Text is printed less what
 * TextWidth measures, so that it doesn't depend on the font. */

#ifdef GRAPHITE
#include <Quickdraw.h>
#else
#include <Carbon/Carbon.h>
#endif
#include <setjmp.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static void section(const char *name) { printf("== %s\n", name); }

static void rect(const Rect *r) { printf(" (%d,%d,%d,%d)", r->top, r->left, r->bottom, r->right); }

static void color(const RGBColor *c) { printf(" %04x/%04x/%04x", c->red, c->green, c->blue); }

static void pattern(const Pattern *p)
{
    int i;
    printf(" ");
    for (i = 0; i < 8; i++) printf("%02x", ((const unsigned char *)p)[i]);
}

static void region(RgnHandle rgn)
{
    Rect r;
    GetRegionBounds(rgn, &r);
    rect(&r);
    printf("%s%s", EmptyRgn(rgn) ? " empty" : "", IsRegionRectangular(rgn) ? " rect" : "");
}

static CGrafPtr world(int depth, int top, int left, int bottom, int right)
{
    GWorldPtr port = NULL;
    Rect r;
    OSErr err;
    SetRect(&r, left, top, right, bottom);
    err = NewGWorld(&port, depth, &r, NULL, NULL, 0);
    if (err) printf("NewGWorld %d err %d\n", depth, err);
    return port;
}

static void fields(const char *label, CGrafPtr port)
{
    Rect r;
    Point p;
    RGBColor c;
    RgnHandle rgn = NewRgn();
    printf("%s bounds", label);
    GetPortBounds(port, &r); rect(&r);
    printf(" clip"); GetPortClipRegion(port, rgn); region(rgn);
    printf(" vis"); GetPortVisibleRegion(port, rgn); region(rgn);
    printf("\n fore"); GetPortForeColor(port, &c); color(&c);
    printf(" back"); GetPortBackColor(port, &c); color(&c);
    printf(" op"); GetPortOpColor(port, &c); color(&c);
    printf("\n font %d size %d face %d mode %d chExtra %d spExtra %ld frac %d", GetPortTextFont(port), GetPortTextSize(port),
           GetPortTextFace(port), GetPortTextMode(port), GetPortChExtra(port), (long)GetPortSpExtra(port),
           (unsigned short)GetPortFracHPenLocation(port));
    GetPortPenSize(port, &p);
    printf("\n pen size %d,%d mode %ld vis %d", p.v, p.h, (long)GetPortPenMode(port), GetPortPenVisibility(port));
    GetPortPenLocation(port, &p);
    printf(" at %d,%d procs %s\n", p.v, p.h, GetPortGrafProcs(port) ? "set" : "nil");
    DisposeRgn(rgn);
}

static void checks(const char *label, CGrafPtr port)
{
    printf("%s valid %d color %d offscreen %d region %d poly %d picture %d clipEmpty %d visEmpty %d\n", label, IsValidPort(port),
           IsPortColor(port), IsPortOffscreen(port), IsPortRegionBeingDefined(port), IsPortPolyBeingDefined(port),
           IsPortPictureBeingDefined(port), IsPortClipRegionEmpty(port), IsPortVisibleRegionEmpty(port));
}

static void ports(void)
{
    CGrafPtr port = world(32, 10, 20, 90, 120), made, old = NULL;
    Rect r, s;
    Point p;
    RGBColor c;
    RgnHandle rgn = NewRgn(), other = NewRgn();
    PenState pen;
    PicHandle picture;
    PolyHandle poly;
    CQDProcs procs;
    static const short extras[] = {0, 9, 12, 24};
    static const Fixed amounts[] = {0x10000, 0x30000, 0x8000, -0x10000, 0x100000};
    int i, j;

    section("Ports");
    SetGWorld(port, NULL);
    fields("world", port);
    checks("world", port);

    GetPortBounds(port, &r);
    printf("returns %d %d %d\n", GetPortBounds(port, &r) == &r, GetPortClipRegion(port, rgn) == rgn,
           GetPortVisibleRegion(port, rgn) == rgn);
    printf("returns %d %d %d\n", GetPortForeColor(port, &c) == &c, GetPortPenSize(port, &p) == &p, GetPortPenLocation(port, &p) == &p);
    printf("returns %d %d\n", GetRegionBounds(rgn, &r) == &r, GetQDGlobalsRandomSeed() == GetQDGlobalsRandomSeed());

    SetPortTextFont(port, 4); SetPortTextSize(port, 9); SetPortTextFace(port, 3); SetPortTextMode(port, 2);
    SetPt(&p, 5, 7); SetPortPenSize(port, p);
    SetPortPenMode(port, 10);
    SetPortFracHPenLocation(port, 0x1234);
    c.red = 0x1111; c.green = 0x2222; c.blue = 0x3333; SetPortOpColor(port, &c);
    SpaceExtra(0x18000);
    MoveTo(33, 44); HidePen();
    c.red = 0xFFFF; c.green = 0; c.blue = 0; RGBForeColor(&c);
    c.red = 0; c.green = 0xFFFF; c.blue = 0x8000; RGBBackColor(&c);
    SetRectRgn(rgn, 30, 20, 60, 50); SetPortClipRegion(port, rgn);
    SetRectRgn(rgn, 40, 30, 100, 80); SetPortVisibleRegion(port, rgn);
    fields("set", port);
    GetPenState(&pen);
    printf("pen state %d,%d %d,%d %d\n", pen.pnLoc.v, pen.pnLoc.h, pen.pnSize.v, pen.pnSize.h, pen.pnMode);

    SetRectRgn(rgn, 0, 0, 200, 200); SectRegionWithPortClipRegion(port, rgn);
    printf("sect clip"); region(rgn);
    SetRectRgn(rgn, 0, 0, 200, 200); SectRegionWithPortVisibleRegion(port, rgn);
    printf(" sect vis"); region(rgn); printf("\n");

    SetEmptyRgn(rgn); SetPortClipRegion(port, rgn);
    checks("empty clip", port);
    SetRectRgn(rgn, -100, -100, 300, 300); SetPortClipRegion(port, rgn); SetPortVisibleRegion(port, rgn);
    ShowPen();

    /* The bounds are the port's rectangle only. */
    SetRect(&s, 0, 0, 50, 40); SetPortBounds(port, &s);
    GetPortBounds(port, &r); printf("set bounds"); rect(&r);
    GetPixBounds(GetPortPixMap(port), &r); rect(&r);
    GetPortVisibleRegion(port, rgn); region(rgn); printf("\n");
    SetRect(&s, 20, 10, 120, 90); SetPortBounds(port, &s);

    for (i = 0; i < 4; i++) {
        TextSize(extras[i]);
        for (j = 0; j < 5; j++) {
            CharExtra(amounts[j]);
            printf("CharExtra %ld size %d gives %d\n", (long)amounts[j], extras[i], GetPortChExtra(port));
        }
    }
    CharExtra(0); TextSize(12); SpaceExtra(0);

    OpenRgn(); checks("open region", port);
    printf("save handles %d %d %d\n", SwapPortRegionSaveHandle(port, NULL) != NULL, SwapPortPolySaveHandle(port, NULL) != NULL,
           SwapPortPicSaveHandle(port, NULL) != NULL);
    section("Recording");
    made = world(32, 0, 0, 20, 20);
    SetGWorld(made, NULL);
    poly = OpenPoly(); checks("open poly", made); ClosePoly(); KillPoly(poly);
    SetRect(&r, 1, 2, 11, 22);
    picture = OpenPicture(&r); checks("open picture", made); ClosePicture();
    memset(&s, 0, sizeof s);
    printf("picture bounds returns %d", QDGetPictureBounds(picture, &s) == &s); rect(&s); printf("\n");
    KillPicture(picture);
    checks("closed", made);

    SetStdCProcs(&procs);
    SetPortGrafProcs(made, &procs);
    printf("procs %d", GetPortGrafProcs(made) == &procs);
    SetPortGrafProcs(made, NULL);
    printf(" %d\n", GetPortGrafProcs(made) == NULL);

    section("Swapping");
    {
        CGrafPtr third = world(32, 0, 0, 20, 20);
        int changed;
        changed = QDSwapPort(third, &old);
        printf("swap %d old %d\n", changed, old == made);
        changed = QDSwapPort(third, &old);
        printf("again %d old %d\n", changed, old == third);
        printf("the port %d\n", GetQDGlobalsThePort() == third);
        SetGWorld(made, NULL);
        DisposeGWorld(third);
    }
    {
        CGrafPtr fresh = CreateNewPort();
        GetPort((void *)&old);
        printf("new port current %d\n", old == fresh);
        checks("new port", fresh);
        GetPortPenSize(fresh, &p);
        printf("pen %d,%d mode %ld font %d size %d face %d text mode %d\n", p.v, p.h, (long)GetPortPenMode(fresh), GetPortTextFont(fresh),
               GetPortTextSize(fresh), GetPortTextFace(fresh), GetPortTextMode(fresh));
        GetPortClipRegion(fresh, rgn); printf("clip"); region(rgn); printf("\n");
        SetPort((void *)made);
        DisposePort(fresh);
    }
    checks("null", NULL);
    DisposeRgn(rgn); DisposeRgn(other);
}

static void patterns(void)
{
    CGrafPtr port = world(32, 0, 0, 20, 20);
    PixPatHandle pat = NewPixPat(), read = NewPixPat();
    Pattern gray;
    RGBColor c = {0xFFFF, 0x8000, 0};
    section("Pixel patterns");
    SetGWorld(port, NULL);
    printf("returns %d\n", GetPortPenPixPat(port, read) == read);
    printf("pen type %d", (**read).patType); pattern(&(**read).pat1Data);
    GetPortBackPixPat(port, read); printf(" back type %d", (**read).patType); pattern(&(**read).pat1Data);
    GetPortFillPixPat(port, read); printf(" fill type %d", (**read).patType); pattern(&(**read).pat1Data);
    GetQDGlobalsGray(&gray); PenPat(&gray);
    GetPortPenPixPat(port, read); printf("\ngray pen type %d", (**read).patType); pattern(&(**read).pat1Data);
    MakeRGBPat(pat, &c);
    SetPortPenPixPat(port, pat); SetPortBackPixPat(port, pat);
    GetPortPenPixPat(port, read); printf("\nrgb pen type %d", (**read).patType);
    GetPortBackPixPat(port, read); printf(" back type %d\n", (**read).patType);
}

static void globals(void)
{
    Pattern p;
    Cursor cursor;
    BitMap screen;
    int i;
    section("Globals");
    printf("black"); pattern(GetQDGlobalsBlack(&p));
    printf(" white"); pattern(GetQDGlobalsWhite(&p));
    printf(" gray"); pattern(GetQDGlobalsGray(&p));
    printf(" light"); pattern(GetQDGlobalsLightGray(&p));
    printf(" dark"); pattern(GetQDGlobalsDarkGray(&p));
    GetQDGlobalsArrow(&cursor);
    printf("\narrow at %d,%d", cursor.hotSpot.v, cursor.hotSpot.h);
    for (i = 0; i < 16; i++) printf(" %04x/%04x", ((unsigned short *)&cursor.data)[i], ((unsigned short *)&cursor.mask)[i]);
    cursor.hotSpot.v = 5; SetQDGlobalsArrow(&cursor); cursor.hotSpot.v = 9;
    GetQDGlobalsArrow(&cursor);
    printf("\nset arrow %d\n", cursor.hotSpot.v);
    cursor.hotSpot.v = 1; SetQDGlobalsArrow(&cursor);
    SetQDGlobalsRandomSeed(1);
    i = Random();
    printf("random %d seed %ld", i, (long)GetQDGlobalsRandomSeed());
    i = Random();
    printf(" random %d seed %ld\n", i, (long)GetQDGlobalsRandomSeed());
    printf("screen bits returns %d\n", GetQDGlobalsScreenBits(&screen) == &screen);
    SetQDError(-108); printf("error %d", QDError());
    SetQDError(0); printf(" %d\n", QDError());
}

static void coordinates(void)
{
    CGrafPtr port = world(32, 0, 0, 80, 100);
    Point p, q;
    Rect r;
    RgnHandle rgn = NewRgn();
    int i;
    static const short origins[][2] = {{0, 0}, {15, -25}, {-300, 200}};
    section("Coordinates");
    SetGWorld(port, NULL);
    for (i = 0; i < 3; i++) {
        SetOrigin(origins[i][0], origins[i][1]);
        SetPt(&p, 3, 4); q = p;
        printf("origin %d returns %d", i, QDLocalToGlobalPoint(port, &p) == &p);
        LocalToGlobal(&q);
        printf(" point %d,%d same %d", p.v, p.h, EqualPt(p, q));
        QDGlobalToLocalPoint(port, &p); printf(" back %d,%d", p.v, p.h);
        SetRect(&r, 1, 2, 30, 40);
        printf(" rect %d", QDLocalToGlobalRect(port, &r) == &r); rect(&r);
        QDGlobalToLocalRect(port, &r); rect(&r);
        SetRectRgn(rgn, 5, 6, 7, 8);
        printf(" region %d", QDLocalToGlobalRegion(port, rgn) == rgn); region(rgn);
        QDGlobalToLocalRegion(port, rgn); region(rgn); printf("\n");
    }
    SetPt(&p, 10, 20); SetPt(&q, 13, 15);
    printf("delta %08lx %08lx\n", (unsigned long)DeltaPoint(p, q) & 0xFFFFFFFFUL, (unsigned long)DeltaPoint(q, p) & 0xFFFFFFFFUL);
    DisposeRgn(rgn);
}

static int stopAt, seen;

static OSStatus eachRect(UInt16 message, RgnHandle rgn, const Rect *r, void *data)
{
    printf(" %d", message);
    if (message == 2) { rect(r); if (++seen == stopAt) return 1234; }
    return 0;
}

static void regionRects(void)
{
    static const struct { const char *name; int direction; } ways[] = {
        {"top-bottom left-right", 5}, {"bottom-top left-right", 6}, {"top-bottom right-left", 9}, {"bottom-top right-left", 10},
        {"any", 0}, {"top only", 1}, {"left only", 4},
    };
    RgnHandle a = NewRgn(), b = NewRgn();
    RegionToRectsUPP upp = NewRegionToRectsUPP(eachRect);
    int i;
    OSStatus err;
    section("Region rectangles");
    SetRectRgn(a, 10, 10, 40, 40); SetRectRgn(b, 20, 20, 50, 60); UnionRgn(a, b, a);
    SetRectRgn(b, 25, 25, 30, 30); DiffRgn(a, b, a);
    printf("rectangular %d valid %d %d\n", IsRegionRectangular(a), IsValidRgnHandle(a), IsValidRgnHandle(NULL));
    for (i = 0; i < 7; i++) {
        seen = 0; stopAt = 0;
        printf("%s:", ways[i].name);
        err = QDRegionToRects(a, ways[i].direction, upp, NULL);
        printf(" -> %d\n", (int)err);
    }
    seen = 0; stopAt = 2;
    printf("stopped:"); err = QDRegionToRects(a, 5, upp, NULL); printf(" -> %d\n", (int)err);
    seen = 0; stopAt = 0;
    SetEmptyRgn(a);
    printf("empty:"); err = QDRegionToRects(a, 5, upp, NULL); printf(" -> %d\n", (int)err);
    SetRectRgn(a, 1, 2, 3, 4);
    printf("one:"); err = QDRegionToRects(a, 5, upp, NULL); printf(" -> %d\n", (int)err);
    DisposeRegionToRectsUPP(upp);
}

static void pixelMaps(void)
{
    static const int depths[] = {1, 2, 4, 8, 16, 32};
    Rect r, s;
    int i;
    char *pixels;
    GWorldPtr port = NULL;
    OSErr err;
    RGBColor c;
    section("Pixel maps");
    for (i = 0; i < 6; i++) {
        CGrafPtr w = world(depths[i], 1, 2, 11, 35);
        PixMapHandle map = GetPortPixMap(w);
        printf("depth %d gives %d same map %d bounds", depths[i], GetPixDepth(map), map == GetGWorldPixMap(w));
        printf(" returns %d", GetPixBounds(map, &r) == &r); rect(&r);
        printf(" row fits %d row %ld\n", GetPixRowBytes(map) * 8 >= 33 * depths[i], GetPixRowBytes(map) & 3L);
        DisposeGWorld(w);
    }
    SetRect(&r, 0, 0, 4, 3);
    pixels = calloc(1, 4 * 32);
    err = NewGWorldFromPtr(&port, 32, &r, NULL, NULL, 0, pixels, 32);
    printf("from pointer err %d", err);
    if (!err) {
        PixMapHandle map = GetGWorldPixMap(port);
        printf(" base %d row %ld depth %d", GetPixBaseAddr(map) == pixels, (long)GetPixRowBytes(map), GetPixDepth(map));
        SetGWorld(port, NULL);
        c.red = 0xFFFF; c.green = 0x8080; c.blue = 0x4040; RGBForeColor(&c);
        SetRect(&s, 1, 1, 2, 2); PaintRect(&s);
        printf(" pixel %02x%02x%02x before %02x%02x%02x\n", (unsigned char)pixels[32 + 5], (unsigned char)pixels[32 + 6],
               (unsigned char)pixels[32 + 7], (unsigned char)pixels[1], (unsigned char)pixels[2], (unsigned char)pixels[3]);
        DisposeGWorld(port);
        printf("kept %02x\n", (unsigned char)pixels[32 + 5]);
    } else printf("\n");
    err = NewGWorldFromPtr(&port, 32, &r, NULL, NULL, 0, NULL, 32); printf("no pixels %d", err);
    err = NewGWorldFromPtr(&port, 32, &r, NULL, NULL, 0, pixels, 8); printf(" short row %d", err);
    err = NewGWorldFromPtr(&port, 7, &r, NULL, NULL, 0, pixels, 32); printf(" depth 7 %d", err);
    /* Without bounds it crashes on Mac OS X. */
    printf("\n");
}

static void buffers(void)
{
    CGrafPtr port = world(32, 0, 0, 20, 20);
    RgnHandle rgn = NewRgn();
    Rect r;
    QDRegionBitsRef bits;
    RGBColor c;
    Point p;
    OSStatus err;
    section("Buffers");
    SetGWorld(port, NULL);
    printf("buffered %d dirty %d", QDIsPortBuffered(port), QDIsPortBufferDirty(port));
    SetRectRgn(rgn, 1, 1, 5, 5);
    err = QDGetDirtyRegion(port, rgn); printf(" get %d", (int)err); region(rgn);
    SetRectRgn(rgn, 1, 1, 5, 5);
    err = QDSetDirtyRegion(port, rgn); printf(" set %d", (int)err);
    err = QDAddRegionToDirtyRegion(port, rgn); printf(" add %d", (int)err);
    SetRect(&r, 0, 0, 3, 3);
    err = QDAddRectToDirtyRegion(port, &r); printf(" add rect %d\n", (int)err);
    err = LockPortBits((void *)port); printf("lock %d", (int)err);
    err = UnlockPortBits((void *)port); printf(" unlock %d\n", (int)err);

    SetRect(&r, 0, 0, 20, 20); EraseRect(&r);
    SetRect(&r, 2, 2, 8, 8); PaintRect(&r);
    SetRectRgn(rgn, 0, 0, 10, 10);
    bits = QDSaveRegionBits(rgn);
    SetRect(&r, 0, 0, 20, 20); EraseRect(&r);
    SetRectRgn(rgn, 0, 0, 5, 20);
    err = QDRestoreRegionBits(rgn, bits);
    printf("bits %d restore %d", bits != NULL, (int)err);
    GetCPixel(3, 3, &c); color(&c); GetCPixel(6, 3, &c); color(&c); GetCPixel(1, 1, &c); color(&c);
    /* Restoring disposes of them, so others are made to dispose of. */
    SetRectRgn(rgn, 0, 0, 10, 10);
    printf(" dispose %d", (int)QDDisposeRegionBits(QDSaveRegionBits(rgn)));
    printf(" none %d %d\n", (int)QDRestoreRegionBits(rgn, NULL), QDSaveRegionBits(NULL) == NULL);

    QDGetPatternOrigin(&p); printf("pattern origin %d,%d", p.v, p.h);
    SetPt(&p, 3, 5); QDSetPatternOrigin(p); SetPt(&p, 0, 0);
    QDGetPatternOrigin(&p); printf(" set %d,%d\n", p.v, p.h);
    {
        Pattern stripes;
        int i, v;
        GetQDGlobalsBlack(&stripes);
        for (i = 0; i < 8; i++) ((unsigned char *)&stripes)[i] = i == 0 ? 0xFF : 0x80;
        for (v = 0; v < 3; v++) {
            SetPt(&p, v * 3, v * 2); QDSetPatternOrigin(p);
            c.red = c.green = c.blue = 0; RGBForeColor(&c);
            SetRect(&r, 0, 0, 20, 20); FillRect(&r, &stripes);
            printf("origin %d:", v);
            for (i = 0; i < 10; i++) { GetCPixel(i, 4, &c); printf("%d", c.red == 0); }
            printf(" down ");
            for (i = 0; i < 10; i++) { GetCPixel(4, i, &c); printf("%d", c.red == 0); }
            printf("\n");
        }
        /* Whose it is: the port's, or everyone's. */
        {
            CGrafPtr other = world(32, 0, 0, 20, 20);
            SetPt(&p, 3, 2); QDSetPatternOrigin(p);
            SetGWorld(other, NULL);
            QDGetPatternOrigin(&p); printf("in another port %d,%d", p.v, p.h);
            SetPt(&p, 1, 1); QDSetPatternOrigin(p);
            SetGWorld(port, NULL);
            QDGetPatternOrigin(&p); printf(" back %d,%d\n", p.v, p.h);
        }
        SetPt(&p, 0, 0); QDSetPatternOrigin(p);
    }
}

static void bitsAndAngles(void)
{
    static const unsigned char samples[][12] = {
        {1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12}, {7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7}, {1, 1, 2, 2, 3, 3, 3, 4, 4, 4, 4, 5},
        {0, 0, 1, 1, 1, 1, 9, 9, 9, 8, 8, 0},
    };
    static const short angles[] = {0, 30, 45, 89, 90, 91, 135, 180, 270, 359, -45};
    char packed[400], unpacked[400], big[300];
    Ptr from, to;
    unsigned int i, j;
    section("PackBits");
    for (i = 0; i < 4; i++) {
        from = (Ptr)samples[i]; to = packed;
        PackBits(&from, &to, 12);
        printf("%d took %ld:", i, (long)(from - (Ptr)samples[i]));
        for (j = 0; j < (unsigned)(to - packed); j++) printf(" %02x", (unsigned char)packed[j]);
        from = packed; to = unpacked;
        UnpackBits(&from, &to, 12);
        printf(" back %d %d\n", memcmp(unpacked, samples[i], 12) == 0, (int)(to - unpacked));
    }
    memset(big, 5, sizeof big);
    from = big; to = packed; PackBits(&from, &to, 127);
    printf("127 same:"); for (j = 0; j < (unsigned)(to - packed); j++) printf(" %02x", (unsigned char)packed[j]);
    printf("\n");
    section("Angles");
    for (i = 0; i < sizeof angles / sizeof *angles; i++) printf(" %d:%ld", angles[i], (long)SlopeFromAngle(angles[i]));
    printf("\n");
    for (i = 0; i < 7; i++) printf(" %d", AngleFromSlope((Fixed)(((long)i - 3) * 0x8000)));
    printf("\n");
}

static void edges(const char *text, int length, Fixed slop, int style)
{
    Point one;
    short locations[60];
    int i;
    SetPt(&one, 1, 1);
    printf("\"%s\" slop %ld style %d char", text, (long)slop, style);
    for (i = 0; i <= length; i++)
        printf(" %d", CharToPixel((Ptr)text, length, slop, i, 1, style, one, one) - TextWidth((Ptr)text, 0, i));
    MeasureJustified((Ptr)text, length, slop, (Ptr)locations, style, one, one);
    printf(" measure");
    for (i = 0; i <= length; i++) printf(" %d", locations[i] - TextWidth((Ptr)text, 0, i));
    printf("\n");
}

static void cut(const char *text, int width, int where)
{
    Str255 string;
    char bytes[64];
    short length = (short)strlen(text);
    int i, code;
    string[0] = (unsigned char)length;
    memcpy(string + 1, text, length); memcpy(bytes, text, length);
    code = TruncString(width, string, where);
    printf("cut \"%s\" to %d at %x: %d", text, width, where, code);
    for (i = 1; i <= string[0]; i++) printf("%c", string[i] == 0xC9 ? '$' : string[i] < 32 || string[i] > 126 ? '?' : string[i]);
    code = TruncText(width, bytes, &length, where);
    printf(" %d", code);
    for (i = 0; i < length; i++) printf("%c", (unsigned char)bytes[i] == 0xC9 ? '$' : bytes[i] < 32 || bytes[i] > 126 ? '?' : bytes[i]);
    printf("\n");
}

static void lineBreak(const char *text, int start, int width, int flags)
{
    Fixed left = (Fixed)width << 16;
    SInt32 offset = flags;
    int length = (int)strlen(text);
    int code = StyledLineBreak((Ptr)text, length, start, length, 0, &left, &offset);
    printf("break \"%s\" from %d in %d offset %d: code %d at %d left %ld\n", text, start, width, flags, code, (int)offset,
           (long)(left >> 16) - width + (offset > start ? TextWidth((Ptr)text, start, offset - start) : 0));
}

/* GetFormatOrder crashes on Mac OS X without one: no run goes right to left. */
static pascal Boolean leftToRight(short format, void *data) { return 0; }

static void layout(void)
{
    static const char *texts[] = {"a b c", "word", " lead", "trail  ", "", "   "};
    static const Fixed slops[] = {0, 0x40000, 0x50000, 0x8000, -0x20000};
    CGrafPtr port = world(32, 0, 0, 60, 300);
    Point one, pen;
    int i, j, k;
    short offsets[6];
    short order[8];
    SetPt(&one, 1, 1);
    section("Text layout");
    SetGWorld(port, NULL);
    TextFont(4); TextSize(9);
    for (i = 0; i < 6; i++) {
        int length = (int)strlen(texts[i]);
        printf("\"%s\" visible %ld portion", texts[i], (long)VisibleLength((Ptr)texts[i], length));
        for (k = 0; k < 4; k++) printf(" %ld", (long)PortionLine((Ptr)texts[i], length, k, one, one));
        printf("\n");
        for (j = 0; j < 5; j++) edges(texts[i], length, slops[j], 0);
        for (k = 1; k < 4; k++) edges(texts[i], length, 0x50000, k);
        MoveTo(10, 20);
        DrawJustified((Ptr)texts[i], length, 0x50000, 0, one, one);
        GetPen(&pen);
        printf("drawn to %d,%d\n", pen.v, pen.h - 10 - TextWidth((Ptr)texts[i], 0, length));
    }
    {
        const char *text = "ab cd";
        int width = TextWidth((Ptr)text, 0, 5);
        for (j = 0; j < 3; j++) {
            Fixed slop = slops[j];
            int last = -99;
            printf("PixelToChar slop %ld:", (long)slop);
            for (i = -2; i <= width + 8; i++) {
                Boolean leading = 9;
                Fixed remaining = 99;
                int at = PixelToChar((Ptr)text, 5, slop, (Fixed)i * 65536, &leading, &remaining, 0, one, one);
                int c, start = 0;
                for (c = 0; c <= 5; c++) if (i >= CharToPixel((Ptr)text, 5, slop, c, 1, 0, one, one)) start = c;
                if (at * 10 + leading != last || remaining) {
                    printf(" %s%d+%d:%d%c", i < 0 ? "before " : "", i < 0 ? 0 : start,
                           i < 0 ? i : i - CharToPixel((Ptr)text, 5, slop, start, 1, 0, one, one), at, leading ? 'L' : 'T');
                    if (remaining) printf("r%ld", (long)remaining);
                }
                last = at * 10 + leading;
            }
            printf("\n");
        }
    }
    for (i = 0; i < 4; i++) {
        static const short ranges[][2] = {{1, 3}, {3, 1}, {2, 2}, {0, 5}};
        for (j = 0; j < 6; j++) offsets[j] = -9;
        HiliteText((Ptr)"ab cd", 5, ranges[i][0], ranges[i][1], (void *)offsets);
        printf("hilite %d-%d:", ranges[i][0], ranges[i][1]);
        for (j = 0; j < 6; j++) printf(" %d", offsets[j]);
        printf("\n");
    }
    for (i = 0; i < 2; i++) {
        for (j = 0; j < 8; j++) order[j] = -9;
        GetFormatOrder((void *)order, 2, 5, i, leftToRight, NULL);
        printf("order %d:", i);
        for (j = 0; j < 8; j++) printf(" %d", order[j]);
        printf("\n");
    }
    {
        Rect r;
        short width;
        SetRect(&r, 9, 9, 9, 9);
        QDTextBounds(0, "", &r); printf("text bounds of none"); rect(&r);
        QDTextBounds(3, "abc", &r);
        width = TextWidth((Ptr)"abc", 0, 3);
        printf(" of abc below top %d above base %d within %d\n", r.top < 0, r.bottom >= 0, r.left >= -1 && r.right <= width + 1);
    }
    for (i = 0; i < 2; i++) {
        static const Fixed extra[] = {0x30000, 0x18000};
        int plain = TextWidth((Ptr)"ab c", 0, 4);
        CharExtra(extra[i]);
        printf("CharExtra %ld widens ab c by %d ab by %d space by %d\n", (long)extra[i], TextWidth((Ptr)"ab c", 0, 4) - plain,
               TextWidth((Ptr)"ab", 0, 2), CharWidth(' '));
        CharExtra(0);
    }
    {
        static const char *words[] = {"Macintosh", "a b c d e f"};
        for (i = 0; i < 2; i++) {
            int length = (int)strlen(words[i]), all = TextWidth((Ptr)words[i], 0, length);
            for (j = 0; j < 2; j++) {
                cut(words[i], all, j ? 0x4000 : 0); cut(words[i], all - 1, j ? 0x4000 : 0);
                cut(words[i], all / 2, j ? 0x4000 : 0); cut(words[i], CharWidth((short)0xC9), j ? 0x4000 : 0);
                cut(words[i], 2, j ? 0x4000 : 0); cut(words[i], 0, j ? 0x4000 : 0);
            }
        }
    }
    {
        const char *text = "one two  three";
        int one = TextWidth((Ptr)text, 0, 3), two = TextWidth((Ptr)text, 0, 7), all = TextWidth((Ptr)text, 0, 14);
        for (i = 0; i < 2; i++) {
            lineBreak(text, 0, all, i); lineBreak(text, 0, all - 1, i); lineBreak(text, 0, two, i); lineBreak(text, 0, two - 1, i);
            lineBreak(text, 0, two + 1, i); lineBreak(text, 0, one, i); lineBreak(text, 0, one - 1, i); lineBreak(text, 0, 1, i);
            lineBreak(text, 4, two - one, i); lineBreak(text, 9, 12, i);
        }
        lineBreak("one\rtwo", 0, 200, 1);
        lineBreak("wonderful", 0, 20, 1); lineBreak("wonderful", 0, 20, 0);
        lineBreak("   ", 0, 1, 1); lineBreak("", 0, 10, 1);
        lineBreak(text, 0, all + 1, 0); lineBreak(text, 0, all + 1, 1); lineBreak(text, 4, 10, 1); lineBreak(text, 2, 10, 1);
        lineBreak(text, 5, 10, 1); lineBreak(text, 5, 10, 0); lineBreak(text, 3, 4, 1); lineBreak("one  ", 0, 400, 1);
        lineBreak("one-two", 0, TextWidth((Ptr)"one-tw", 0, 6), 1); lineBreak("one\rtwo", 0, 5, 1);
    }
    {
        static const short fonts[] = {4, 4, 4, 4, 3, 3, 0, 0, 20, 20}, sizes[] = {10, 12, 18, 24, 9, 24, 0, 12, 12, 24};
        static const short faces[] = {0, 1, 2};
        for (i = 0; i < 10; i++) {
            TextFont(fonts[i]); TextSize(sizes[i]);
            printf("font %d size %d space %d portion", fonts[i], sizes[i], CharWidth(' '));
            for (j = 0; j < 3; j++) { TextFace(faces[j]); printf(" %ld", (long)PortionLine((Ptr)"a b", 3, 0, one, one)); }
            TextFace(0);
            SetPt(&pen, 3, 1); printf(" tripled %ld", (long)PortionLine((Ptr)"a b", 3, 0, pen, one));
            SpaceExtra(0x20000); printf(" space extra %ld", (long)PortionLine((Ptr)"a b", 3, 0, one, one)); SpaceExtra(0);
            CharExtra(0x20000); printf(" char extra %ld\n", (long)PortionLine((Ptr)"a b", 3, 0, one, one)); CharExtra(0);
        }
        TextFont(4); TextSize(9);
        for (i = 5; i <= 20; i++) { cut("Macintosh", i, 0); cut("Macintosh", i, 0x4000); }
    }
    printf("text flags %d", QDSwapTextFlags(5) != 5);
    printf(" %lu", (unsigned long)QDSwapTextFlags(7));
    printf(" %lu\n", (unsigned long)QDSwapTextFlags(0));
}

static sigjmp_buf mark;

static void crashed(int signal) { siglongjmp(mark, signal); }

/* Runs a section; if it crashes the program, says so and goes on. */
static void guarded(void (*section)(void))
{
    if (!sigsetjmp(mark, 1)) section();
    else printf("\ncrashed\n");
}

int main(void)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    signal(SIGBUS, crashed);
    signal(SIGSEGV, crashed);
#ifdef GRAPHITE
    static QDGlobals qd;
    InitGraf(&qd.thePort);
#endif
    guarded(ports);
    guarded(patterns);
    guarded(globals);
    guarded(coordinates);
    guarded(regionRects);
    guarded(pixelMaps);
    guarded(buffers);
    guarded(bitsAndAngles);
    guarded(layout);
    section("End");
    return 0;
}
