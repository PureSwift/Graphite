/*
 * Captures graphics worlds: what NewGWorld gives at each depth (the color
 * port, its pixel map, color table and device), the rows' widths, its flags
 * and errors, GetGWorld and SetGWorld, locking, what drawing and the color
 * calls leave in a world's pixels, CopyBits between depths, and UpdateGWorld.
 * It writes "GWorld.txt" next to itself and refuses to run if that file is
 * already there. The file is flushed after every line, so a call that crashes
 * leaves the lines before it; the calls most likely to crash come last.
 *
 * Everything is drawn offscreen. Addresses are never printed, only whether two
 * are the same. A pixel dump gives each row's bytes up to the last pixel.
 */
#include <Quickdraw.h>
#include <MacMemory.h>
#include <Files.h>
#include <Fonts.h>
#include <stdarg.h>
#include <stdio.h>
#include <string.h>

static short out;
static GrafPort port;
static unsigned char bits[4 * 16];
static GDHandle screen;

static char text[2000];
static int used;

static void add(const char *format, ...)
{
    va_list arguments;
    va_start(arguments, format);
    used += vsnprintf(text + used, sizeof text - used, format, arguments);
    va_end(arguments);
}

static void start(const char *format, ...)
{
    va_list arguments;
    va_start(arguments, format);
    used = vsnprintf(text, sizeof text, format, arguments);
    va_end(arguments);
    add(" ->");
}

static void end(void)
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

static RGBColor rgb(unsigned short red, unsigned short green, unsigned short blue)
{
    RGBColor c;
    c.red = red; c.green = green; c.blue = blue;
    return c;
}

static void addRect(const char *name, const Rect *r)
{
    add(" %s (%d,%d,%d,%d)", name, r->top, r->left, r->bottom, r->right);
}

static void addColor(const char *name, const RGBColor *c)
{
    add(" %s %04X,%04X,%04X", name, c->red, c->green, c->blue);
}

static void addRegion(const char *name, RgnHandle r)
{
    if (!r) { add(" %s nil", name); return; }
    add(" %s size %d", name, (int)(*r)->rgnSize);
    addRect("box", &(*r)->rgnBBox);
}

static void addPattern(const char *name, PixPatHandle p)
{
    int i;
    if (!p) { add(" %s nil", name); return; }
    add(" %s type %d data ", name, (*p)->patType);
    for (i = 0; i < 8; i++) add("%02X", (*p)->pat1Data.pat[i]);
}

/* The current port and device, against a world and the probe's own. */
static void where(const char *label, GWorldPtr world)
{
    CGrafPtr current;
    GDHandle device;
    GetGWorld(&current, &device);
    start("%s", label);
    add(" port %s", (GrafPtr)current == &port ? "mine" : world && current == (CGrafPtr)world ? "world" : "other");
    add(" device %s", device == screen ? "main" : world && device == GetGWorldDevice(world) ? "world" : "other");
    add(" thePort %s", qd.thePort == (GrafPtr)current ? "same" : "differs");
    end();
}

static void dumpPixMap(const char *label, PixMapHandle handle)
{
    PixMap *map = *handle;
    CTabHandle table = map->pmTable;
    start("%s", label);
    add(" rowBytes 0x%04X", (unsigned short)map->rowBytes);
    addRect("bounds", &map->bounds);
    add(" version %d packType %d packSize %ld hRes %ld vRes %ld pixelType %d pixelSize %d cmpCount %d cmpSize %d"
        " planeBytes %ld reserved %ld table %s",
        map->pmVersion, map->packType, (long)map->packSize, (long)map->hRes, (long)map->vRes, map->pixelType,
        map->pixelSize, map->cmpCount, map->cmpSize, (long)map->planeBytes, (long)map->pmReserved,
        table ? "set" : "nil");
    end();
    if (table) {
        int count = (*table)->ctSize + 1, i;
        start("%s, color table", label);
        add(" flags 0x%04X size %d seed %s", (*table)->ctFlags, (*table)->ctSize,
            (*table)->ctSeed == map->pixelSize ? "depth" : (*table)->ctSeed < 1024 ? "small" : "large");
        for (i = 0; i < count && i < 256; i++) {
            if (count > 16 && i > 3 && i < count - 2) continue;
            add(" [%d] %d", i, (*table)->ctTable[i].value);
            addColor("", &(*table)->ctTable[i].rgb);
        }
        end();
    }
}

static void dumpPort(const char *label, GWorldPtr world)
{
    CGrafPtr p = (CGrafPtr)world;
    start("%s, port", label);
    add(" device %d portVersion 0x%04X grafVars %s chExtra %d pnLocHFrac %d", p->device,
        (unsigned short)p->portVersion, p->grafVars ? "set" : "nil", p->chExtra, (unsigned short)p->pnLocHFrac);
    addRect("portRect", &p->portRect);
    addRegion("visRgn", p->visRgn);
    addRegion("clipRgn", p->clipRgn);
    addPattern("bkPixPat", p->bkPixPat);
    addPattern("pnPixPat", p->pnPixPat);
    addPattern("fillPixPat", p->fillPixPat);
    addColor("rgbFg", &p->rgbFgColor);
    addColor("rgbBk", &p->rgbBkColor);
    end();
    start("%s, pen and text", label);
    add(" pnLoc (%d,%d) pnSize (%d,%d) pnMode %d pnVis %d txFont %d txFace %d txMode %d txSize %d spExtra %ld"
        " fgColor %ld bkColor %ld colrBit %d patStretch %d picSave %s rgnSave %s polySave %s grafProcs %s",
        p->pnLoc.v, p->pnLoc.h, p->pnSize.v, p->pnSize.h, p->pnMode, p->pnVis, p->txFont, (int)p->txFace,
        p->txMode, p->txSize, (long)p->spExtra, (long)p->fgColor, (long)p->bkColor, p->colrBit, p->patStretch,
        p->picSave ? "set" : "nil", p->rgnSave ? "set" : "nil", p->polySave ? "set" : "nil",
        p->grafProcs ? "set" : "nil");
    end();
}

static void dumpDevice(const char *label, GWorldPtr world)
{
    GDHandle handle = GetGWorldDevice(world);
    PixMapHandle map = GetGWorldPixMap(world);
    start("%s, device", label);
    if (handle == screen) { add(" main"); end(); return; }
    if (!handle) { add(" nil"); end(); return; }
    {
        GDevice *d = *handle;
        add(" refNum %d id %d type %d resPref %d flags 0x%04X refCon %ld mode %ld next %s", d->gdRefNum, d->gdID,
            d->gdType, d->gdResPref, (unsigned short)d->gdFlags, (long)d->gdRefCon, (long)d->gdMode,
            d->gdNextGD ? "set" : "nil");
        addRect("rect", &d->gdRect);
        add(" gdPMap %s", d->gdPMap == map ? "the world's" : "another");
        if (d->gdPMap)
            add(" depth %d rowBytes 0x%04X base %s table %s", (*d->gdPMap)->pixelSize,
                (unsigned short)(*d->gdPMap)->rowBytes,
                (*d->gdPMap)->baseAddr == (*map)->baseAddr ? "same" : "differs",
                (*d->gdPMap)->pmTable == (*map)->pmTable ? "same" : "differs");
        end();
    }
}

static void locking(const char *label, GWorldPtr world)
{
    PixMapHandle map = GetGWorldPixMap(world);
    Ptr before;
    Boolean locked;
    start("%s, pixels", label);
    add(" pixmap %s", map == ((CGrafPtr)world)->portPixMap ? "the port's" : "another");
    add(" state 0x%lX", (long)GetPixelsState(map));
    before = GetPixBaseAddr(map);
    add(" baseAddr %s", (*map)->baseAddr == before ? "pixels" : "not pixels");
    locked = LockPixels(map);
    add(" lock %d state 0x%lX error %d", locked != 0, (long)GetPixelsState(map), QDError());
    add(" baseAddr %s", (*map)->baseAddr == GetPixBaseAddr(map) ? "pixels" : "not pixels");
    add(" moved %d aligned4 %d", GetPixBaseAddr(map) != before, ((unsigned long)GetPixBaseAddr(map) & 3) == 0);
    UnlockPixels(map);
    add(" unlock state 0x%lX", (long)GetPixelsState(map));
    AllowPurgePixels(map);
    add(" allow 0x%lX", (long)GetPixelsState(map));
    NoPurgePixels(map);
    add(" disallow 0x%lX", (long)GetPixelsState(map));
    end();
}

static const short depths[] = { 1, 2, 4, 8, 16, 32 };

static void creation(void)
{
    char label[80];
    int d;
    for (d = 0; d < 6; d++) {
        GWorldPtr world = 0;
        Rect bounds = rect(0, 0, 16, 35);
        QDErr result = NewGWorld(&world, depths[d], &bounds, 0, 0, 0);
        sprintf(label, "depth %d", depths[d]);
        start("%s, NewGWorld", label);
        add(" %d error %d world %s", result, QDError(), world ? "set" : "nil");
        end();
        if (!world) continue;
        sprintf(label, "depth %d, after NewGWorld", depths[d]);
        where(label, world);
        sprintf(label, "depth %d", depths[d]);
        dumpPort(label, world);
        dumpPixMap(label, GetGWorldPixMap(world));
        dumpDevice(label, world);
        locking(label, world);
        DisposeGWorld(world);
    }
}

static void widths(void)
{
    static const short list[] = { 1, 2, 3, 4, 5, 7, 8, 9, 15, 16, 17, 31, 32, 33, 63, 64, 65, 100, 127, 128, 129, 640 };
    int d, i;
    for (d = 0; d < 6; d++) {
        start("rowBytes at depth %d", depths[d]);
        for (i = 0; i < (int)(sizeof list / sizeof list[0]); i++) {
            GWorldPtr world = 0;
            Rect bounds = rect(0, 0, 2, list[i]);
            if (NewGWorld(&world, depths[d], &bounds, 0, 0, 0) != noErr || !world) { add(" %d:error", list[i]); continue; }
            add(" %d:%d", list[i], (*GetGWorldPixMap(world))->rowBytes & 0x3FFF);
            DisposeGWorld(world);
        }
        end();
    }
}

static void attempt(const char *label, short depth, Rect bounds, GWorldFlags flags, int detail)
{
    GWorldPtr world = 0;
    QDErr result = NewGWorld(&world, depth, &bounds, 0, 0, flags);
    start("NewGWorld %s", label);
    add(" %d error %d world %s", result, QDError(), world ? "set" : "nil");
    if (world) {
        PixMapHandle map = GetGWorldPixMap(world);
        add(" depth %s %d rowBytes 0x%04X", (*map)->pixelSize == (*(*screen)->gdPMap)->pixelSize ? "screen's" : "own",
            depth ? (*map)->pixelSize : 0, (unsigned short)(*map)->rowBytes);
        addRect("bounds", &(*map)->bounds);
        add(" device %s state 0x%lX", GetGWorldDevice(world) == screen ? "main" : "own", (long)GetPixelsState(map));
    }
    end();
    if (world && detail) {
        dumpPort(label, world);
        dumpDevice(label, world);
    }
    if (world) DisposeGWorld(world);
}

static void flagsAndErrors(void)
{
    Rect small = rect(0, 0, 4, 8);
    attempt("away from the origin", 8, rect(10, 20, 26, 53), 0, 1);
    attempt("at negative coordinates", 8, rect(-5, -7, 3, 1), 0, 1);
    attempt("depth 0", 0, small, 0, 0);
    attempt("pixPurge", 8, small, pixPurge, 0);
    attempt("noNewDevice", 8, small, noNewDevice, 1);
    attempt("useTempMem", 8, small, useTempMem, 0);
    attempt("keepLocal", 8, small, keepLocal, 0);
    attempt("depth 3", 3, small, 0, 0);
    attempt("depth 24", 24, small, 0, 0);
    attempt("depth -1", -1, small, 0, 0);
    attempt("empty bounds", 8, rect(0, 0, 0, 0), 0, 0);
    attempt("no width", 8, rect(0, 4, 4, 4), 0, 0);
    attempt("inverted bounds", 8, rect(4, 8, 0, 0), 0, 0);
}

static void switching(void)
{
    GWorldPtr world = 0, other = 0;
    Rect bounds = rect(0, 0, 4, 8);
    SetGWorld((CGrafPtr)&port, screen);
    where("at first", 0);
    NewGWorld(&world, 8, &bounds, 0, 0, 0);
    NewGWorld(&other, 32, &bounds, 0, 0, 0);
    if (!world || !other) return;
    SetGWorld((CGrafPtr)world, 0); where("SetGWorld of world, nil", world);
    SetGWorld((CGrafPtr)&port, screen); where("SetGWorld of mine, main", world);
    SetPort((GrafPtr)world); where("SetPort of world", world);
    SetPort(&port); where("SetPort of mine", world);
    SetGWorld((CGrafPtr)world, screen); where("SetGWorld of world, main", world);
    SetGWorld((CGrafPtr)&port, GetGWorldDevice(world)); where("SetGWorld of mine, world's device", world);
    SetGWorld((CGrafPtr)&port, 0); where("SetGWorld of mine, nil", world);
    SetGWorld((CGrafPtr)world, 0);
    SetGWorld((CGrafPtr)other, GetGWorldDevice(world)); where("SetGWorld of other, world's device (world here is other)", other);
    SetGWorld((CGrafPtr)&port, screen);
    DisposeGWorld(other);
    DisposeGWorld(world);
}

/* The pixels of a world that has been locked. */
static void dumpPixels(const char *label, GWorldPtr world)
{
    PixMapHandle map = GetGWorldPixMap(world);
    const unsigned char *base = (const unsigned char *)GetPixBaseAddr(map);
    int rowBytes = (*map)->rowBytes & 0x3FFF;
    int height = (*map)->bounds.bottom - (*map)->bounds.top;
    int length = (((*map)->bounds.right - (*map)->bounds.left) * (*map)->pixelSize + 7) / 8;
    int row, i;
    start("%s", label);
    for (row = 0; row < height; row++) {
        add(" ");
        for (i = 0; i < length; i++) add("%02X", base[row * rowBytes + i]);
    }
    end();
}

static void colors(const char *label)
{
    CGrafPtr p = (CGrafPtr)qd.thePort;
    RGBColor fore, back;
    GetForeColor(&fore);
    GetBackColor(&back);
    start("%s", label);
    add(" fgColor %ld bkColor %ld error %d", (long)p->fgColor, (long)p->bkColor, QDError());
    addColor("rgbFg", &p->rgbFgColor);
    addColor("rgbBk", &p->rgbBkColor);
    addColor("GetForeColor", &fore);
    addColor("GetBackColor", &back);
    end();
}

static void pixel(const char *label, short h, short v)
{
    RGBColor c;
    GetCPixel(h, v, &c);
    start("%s", label);
    add(" GetPixel %d", GetPixel(h, v) != 0);
    addColor("GetCPixel", &c);
    end();
}

static void drawing(void)
{
    int d;
    for (d = 0; d < 6; d++) {
        GWorldPtr world = 0;
        Rect all = rect(0, 0, 4, 8), r;
        RGBColor color;
        char label[80];
        short depth = depths[d];
        NewGWorld(&world, depth, &all, 0, 0, 0);
        if (!world) continue;
        SetGWorld((CGrafPtr)world, 0);
        LockPixels(GetGWorldPixMap(world));
#define SHOW(what) (sprintf(label, "draw %d, %s", depth, what), dumpPixels(label, world))
        EraseRect(&all); SHOW("erased");
        r = rect(1, 1, 3, 3); PaintRect(&r); SHOW("painted black");
        r = rect(2, 2, 4, 6); InvertRect(&r); SHOW("inverted");
        ForeColor(redColor);
        sprintf(label, "draw %d, ForeColor red", depth); colors(label);
        r = rect(0, 0, 2, 4); PaintRect(&r); SHOW("painted red");
        color = rgb(0x8000, 0x4000, 0xC000); RGBForeColor(&color);
        sprintf(label, "draw %d, RGBForeColor", depth); colors(label);
        r = rect(0, 4, 2, 8); PaintRect(&r); SHOW("painted RGB");
        sprintf(label, "draw %d, pixel painted RGB", depth); pixel(label, 5, 0);
        color = rgb(0x2000, 0xC000, 0x6000); RGBBackColor(&color);
        sprintf(label, "draw %d, RGBBackColor", depth); colors(label);
        EraseRect(&all); SHOW("erased with RGB");
        FillRect(&all, &qd.gray); SHOW("filled gray");
        r = rect(0, 0, 2, 8); PenMode(patXor); PaintRect(&r); SHOW("pen xor");
        PenNormal();
        r = rect(2, 0, 4, 8); InvertRect(&r); SHOW("inverted colors");
        ForeColor(blackColor); BackColor(whiteColor);
        sprintf(label, "draw %d, black and white again", depth); colors(label);
        MoveTo(0, 0); LineTo(7, 3); SHOW("line");
        color = rgb(0x1234, 0x5678, 0x9ABC); SetCPixel(1, 3, &color); SHOW("SetCPixel");
        sprintf(label, "draw %d, pixel set", depth); pixel(label, 1, 3);
#undef SHOW
        SetGWorld((CGrafPtr)&port, screen);
        DisposeGWorld(world);
    }
}

static const unsigned short palette[8][3] = {
    { 0xFFFF, 0xFFFF, 0xFFFF }, { 0x0000, 0x0000, 0x0000 }, { 0xFFFF, 0x0000, 0x0000 }, { 0x0000, 0xFFFF, 0x0000 },
    { 0x0000, 0x0000, 0xFFFF }, { 0xFFFF, 0xFFFF, 0x0000 }, { 0x9999, 0x9999, 0x9999 }, { 0x6666, 0x6666, 0x6666 },
};

/* Eight columns of those colors in a world, which is left locked. */
static GWorldPtr striped(short depth)
{
    GWorldPtr world = 0;
    Rect all = rect(0, 0, 4, 8), r;
    int i;
    NewGWorld(&world, depth, &all, 0, 0, 0);
    if (!world) return 0;
    SetGWorld((CGrafPtr)world, 0);
    LockPixels(GetGWorldPixMap(world));
    for (i = 0; i < 8; i++) {
        RGBColor c = rgb(palette[i][0], palette[i][1], palette[i][2]);
        RGBForeColor(&c);
        r = rect(0, i, 4, i + 1);
        PaintRect(&r);
    }
    ForeColor(blackColor);
    SetGWorld((CGrafPtr)&port, screen);
    return world;
}

static void dumpBits(const char *label)
{
    int row;
    start("%s", label);
    for (row = 0; row < 4; row++) add(" %02X", bits[row * 4]);
    end();
}

static void copying(void)
{
    static const short to[] = { 1, 2, 4, 8, 16, 32 };
    Rect all = rect(0, 0, 4, 8);
    static unsigned char source[4 * 2] = { 0xF0, 0, 0xCC, 0, 0xAA, 0, 0x00, 0 };
    BitMap map;
    int s, d;
    char label[80];

    map.baseAddr = (Ptr)source;
    map.rowBytes = 2;
    map.bounds = rect(0, 0, 4, 16);

    for (s = 0; s < 6; s++) {
        GWorldPtr from = striped(to[s]);
        if (!from) continue;
        sprintf(label, "stripes at %d", to[s]); dumpPixels(label, from);
        memset(bits, 0, sizeof bits);
        SetPort(&port);
        CopyBits((BitMap *)*GetGWorldPixMap(from), &port.portBits, &all, &all, srcCopy, 0);
        sprintf(label, "CopyBits %d to a BitMap", to[s]); dumpBits(label);
        memset(bits, 0, sizeof bits);
        CopyBits(&((GrafPtr)from)->portBits, &port.portBits, &all, &all, srcCopy, 0);
        sprintf(label, "CopyBits %d to a BitMap by portBits", to[s]); dumpBits(label);
        for (d = 0; d < 6; d++) {
            GWorldPtr into = 0;
            NewGWorld(&into, to[d], &all, 0, 0, 0);
            if (!into) continue;
            SetGWorld((CGrafPtr)into, 0);
            LockPixels(GetGWorldPixMap(into));
            EraseRect(&all);
            CopyBits((BitMap *)*GetGWorldPixMap(from), (BitMap *)*GetGWorldPixMap(into), &all, &all, srcCopy, 0);
            sprintf(label, "CopyBits %d to %d", to[s], to[d]); dumpPixels(label, into);
            SetGWorld((CGrafPtr)&port, screen);
            DisposeGWorld(into);
        }
        DisposeGWorld(from);
    }

    for (d = 0; d < 6; d++) {
        GWorldPtr into = 0;
        RGBColor color;
        NewGWorld(&into, to[d], &all, 0, 0, 0);
        if (!into) continue;
        SetGWorld((CGrafPtr)into, 0);
        LockPixels(GetGWorldPixMap(into));
        EraseRect(&all);
        CopyBits(&map, (BitMap *)*GetGWorldPixMap(into), &all, &all, srcCopy, 0);
        sprintf(label, "CopyBits BitMap to %d", to[d]); dumpPixels(label, into);
        color = rgb(0xFFFF, 0, 0); RGBForeColor(&color);
        color = rgb(0, 0, 0xFFFF); RGBBackColor(&color);
        CopyBits(&map, (BitMap *)*GetGWorldPixMap(into), &all, &all, srcCopy, 0);
        sprintf(label, "CopyBits BitMap to %d, red on blue", to[d]); dumpPixels(label, into);
        SetGWorld((CGrafPtr)&port, screen);
        DisposeGWorld(into);
    }
}

static void updated(const char *label, GWorldPtr *world, short depth, Rect bounds, GWorldFlags flags)
{
    GWorldPtr before = *world;
    PixMapHandle map = GetGWorldPixMap(*world);
    Ptr base = GetPixBaseAddr(map);
    GWorldFlags result;
    char more[100];
    result = UpdateGWorld(world, depth, &bounds, 0, 0, flags);
    start("UpdateGWorld %s", label);
    add(" 0x%lX error %d", (unsigned long)result, QDError());
    if (*world) {
        PixMapHandle now = GetGWorldPixMap(*world);
        add(" world %s pixmap %s base %s", *world == before ? "same" : "new", now == map ? "same" : "new",
            GetPixBaseAddr(now) == base ? "same" : "new");
        add(" depth %d rowBytes 0x%04X state 0x%lX", (*now)->pixelSize, (unsigned short)(*now)->rowBytes,
            (long)GetPixelsState(now));
        addRect("bounds", &(*now)->bounds);
        addRect("portRect", &((CGrafPtr)*world)->portRect);
        addRegion("visRgn", ((CGrafPtr)*world)->visRgn);
        addRegion("clipRgn", ((CGrafPtr)*world)->clipRgn);
    }
    end();
    if (*world) {
        sprintf(more, "UpdateGWorld %s, pixels", label);
        LockPixels(GetGWorldPixMap(*world));
        dumpPixels(more, *world);
        UnlockPixels(GetGWorldPixMap(*world));
    }
}

static void updating(void)
{
    static const struct { const char *name; GWorldFlags flags; } ways[] = {
        { "no flags", 0 }, { "clipPix", clipPix }, { "stretchPix", stretchPix },
    };
    char label[100];
    int w;
    for (w = 0; w < 3; w++) {
        GWorldPtr world = striped(8);
        if (!world) return;
        UnlockPixels(GetGWorldPixMap(world));
        sprintf(label, "with the same, %s", ways[w].name);
        updated(label, &world, 8, rect(0, 0, 4, 8), ways[w].flags);
        sprintf(label, "offset, %s", ways[w].name);
        updated(label, &world, 8, rect(1, 2, 5, 10), ways[w].flags);
        sprintf(label, "larger, %s", ways[w].name);
        updated(label, &world, 8, rect(0, 0, 6, 12), ways[w].flags);
        sprintf(label, "smaller, %s", ways[w].name);
        updated(label, &world, 8, rect(0, 0, 3, 5), ways[w].flags);
        sprintf(label, "deeper, %s", ways[w].name);
        updated(label, &world, 32, rect(0, 0, 3, 5), ways[w].flags);
        sprintf(label, "to depth 3, %s", ways[w].name);
        updated(label, &world, 3, rect(0, 0, 3, 5), ways[w].flags);
        if (world) DisposeGWorld(world);
    }
    {
        GWorldPtr world = striped(8);
        if (!world) return;
        SetGWorld((CGrafPtr)world, 0);
        updated("of the current world", &world, 16, rect(0, 0, 6, 12), 0);
        where("after UpdateGWorld of the current world", world);
        SetGWorld((CGrafPtr)&port, screen);
        if (world) DisposeGWorld(world);
    }
}

static void last(void)
{
    GWorldPtr world = 0;
    Rect all = rect(0, 0, 4, 8);
    NewGWorld(&world, 8, &all, 0, 0, 0);
    if (!world) return;
    start("OffscreenVersion"); add(" %ld", (long)OffscreenVersion()); end();
    start("QDDone"); add(" %d %d", QDDone((GrafPtr)world) != 0, QDDone(0) != 0); end();
    start("PixMap32Bit"); add(" %d", PixMap32Bit(GetGWorldPixMap(world)) != 0); end();
    SetGWorld((CGrafPtr)world, 0);
    DisposeGWorld(world);
    where("after DisposeGWorld of the current world", 0);
}

int main(void)
{
    static const unsigned char name[] = "\pGWorld.txt";

    InitGraf(&qd.thePort);
    InitFonts();
    if (Create(name, 0, 'Grph', 'TEXT') != noErr) return 1;
    if (FSOpen(name, 0, &out) != noErr) return 2;
    OpenPort(&port);
    port.portBits.baseAddr = (Ptr)bits;
    port.portBits.rowBytes = 4;
    port.portBits.bounds = rect(0, 0, 16, 32);
    port.portRect = port.portBits.bounds;
    RectRgn(port.visRgn, &port.portRect);
    screen = GetMainDevice();

    start("main device");
    add(" depth %d type %d flags 0x%04X", (*(*screen)->gdPMap)->pixelSize, (*screen)->gdType,
        (unsigned short)(*screen)->gdFlags);
    end();

    creation();
    widths();
    flagsAndErrors();
    switching();
    drawing();
    copying();
    updating();
    last();

    start("done"); end();
    FSClose(out);
    FlushVol(0, 0);
    return 0;
}
