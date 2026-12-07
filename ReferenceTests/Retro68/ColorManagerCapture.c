/*
 * Captures color tables and the Color Manager, color ports, pixel maps and
 * pixel patterns, palettes and graphics devices. Writes "ColorManager.txt".
 * The calls likeliest to be missing or to change the screen come last.
 */
#include "ProbeLog.h"
#include <Windows.h>

/* These headers leave out the record a color port's grafVars holds. */
typedef struct { RGBColor rgbOpColor, rgbHiliteColor; } GrafVars;
enum { screenDeviceBit = 13 };

static void color(const RGBColor *c)
{
    add(" %04X%04X%04X", c->red, c->green, c->blue);
}

static void table(CTabHandle t)
{
    int i, count;
    if (!t) {
        add(" nil");
        return;
    }
    count = (*t)->ctSize + 1;
    add(" size %d handle %ld flags %04X", (*t)->ctSize, GetHandleSize((Handle)t), (unsigned short)(*t)->ctFlags);
    for (i = 0; i < count && i < 256; i++) {
        add(" %d:", (*t)->ctTable[i].value);
        add("%04X%04X%04X", (*t)->ctTable[i].rgb.red, (*t)->ctTable[i].rgb.green, (*t)->ctTable[i].rgb.blue);
    }
}

static const RGBColor samples[] = {
    { 0, 0, 0 }, { 0xFFFF, 0xFFFF, 0xFFFF }, { 0xFFFF, 0, 0 }, { 0, 0xFFFF, 0 }, { 0, 0, 0xFFFF },
    { 0x8000, 0x8000, 0x8000 }, { 0x1234, 0x5678, 0x9ABC }, { 0xCCCC, 0x9999, 0x6666 }, { 0xC000, 0x9000, 0x6000 },
    { 0x0100, 0x0200, 0x0300 }, { 0xF000, 0xF000, 0xF000 }, { 0x7FFF, 0, 0x8000 }
};
enum { sampleCount = sizeof samples / sizeof samples[0] };

static void tables(void)
{
    static const short ids[] = { 1, 2, 4, 8, 33, 34, 36, 40, 32, 64, 65, 66, 68, 72, 0, 3, 127 };
    int i;
    for (i = 0; i < sizeof ids / sizeof ids[0]; i++) {
        CTabHandle t;
        start("GetCTable %d", ids[i]);
        t = GetCTable(ids[i]);
        add(" err %d", QDError());
        if (t)
            add(" seed %ld", (*t)->ctSeed);
        table(t);
        end();
        if (t)
            DisposeCTable(t);
    }
    start("GetCTSeed");
    {
        long a = GetCTSeed(), b = GetCTSeed(), c = GetCTSeed();
        add(" %ld %ld %ld", a, b - a, c - b);
    }
    end();
}

static void inWorld(short depth)
{
    GWorldPtr world, old;
    GDHandle oldDevice;
    Rect bounds = rect(0, 0, 8, 8);
    int i;
    GetGWorld(&old, &oldDevice);
    if (NewGWorld(&world, depth, &bounds, 0, 0, 0))
        return;
    LockPixels(GetGWorldPixMap(world));
    SetGWorld(world, 0);

    start("depth %d Color2Index", depth);
    for (i = 0; i < sampleCount; i++)
        add(" %ld", Color2Index((RGBColor *)&samples[i]));
    add(" err %d", QDError());
    end();

    start("depth %d Index2Color", depth);
    {
        static const long indexes[] = { 0, 1, 2, 3, 15, 16, 100, 255, 256, -1 };
        for (i = 0; i < 10; i++) {
            RGBColor c = { 0x1111, 0x2222, 0x3333 };
            Index2Color(indexes[i], &c);
            add(" %ld:%d", indexes[i], QDError());
            color(&c);
        }
    }
    end();

    start("depth %d RealColor", depth);
    for (i = 0; i < sampleCount; i++)
        add(" %d", RealColor((RGBColor *)&samples[i]) != 0);
    end();

    start("depth %d InvertColor", depth);
    for (i = 0; i < sampleCount; i++) {
        RGBColor c = samples[i];
        InvertColor(&c);
        color(&c);
    }
    end();

    start("depth %d GetGray", depth);
    {
        RGBColor back = samples[1], fore = samples[0];
        add(" %d", GetGray(GetGDevice(), &back, &fore) != 0);
        color(&fore);
        back = samples[2]; fore = samples[4];
        add(" %d", GetGray(GetGDevice(), &back, &fore) != 0);
        color(&fore);
    }
    end();

    start("depth %d SaveFore", depth);
    {
        ColorSpec fore, back, hil;
        RGBForeColor((RGBColor *)&samples[6]);
        RGBBackColor((RGBColor *)&samples[7]);
        SaveFore(&fore);
        SaveBack(&back);
        add(" fore %d", fore.value); color(&fore.rgb);
        add(" back %d", back.value); color(&back.rgb);
        ForeColor(blackColor);
        BackColor(whiteColor);
        RestoreFore(&fore);
        RestoreBack(&back);
        GetForeColor(&fore.rgb);
        GetBackColor(&back.rgb);
        add(" restored"); color(&fore.rgb); color(&back.rgb);
        hil.value = 0;
        (void)hil;
        ForeColor(blackColor);
        BackColor(whiteColor);
    }
    end();

    SetGWorld(old, oldDevice);
    DisposeGWorld(world);
}

static void subTable(void)
{
    CTabHandle four = GetCTable(4), eight = GetCTable(8), copy;
    GWorldPtr world, old;
    GDHandle oldDevice;
    Rect bounds = rect(0, 0, 4, 4);
    if (!four || !eight)
        return;
    GetGWorld(&old, &oldDevice);
    if (NewGWorld(&world, 8, &bounds, 0, 0, 0))
        return;
    SetGWorld(world, 0);
    start("GetSubTable 4 in 8");
    copy = four;
    HandToHand((Handle *)&copy);
    GetSubTable(copy, 8, eight);
    add(" err %d", QDError());
    table(copy);
    end();
    start("GetSubTable 4 in device");
    copy = four;
    HandToHand((Handle *)&copy);
    GetSubTable(copy, 8, 0);
    add(" err %d", QDError());
    table(copy);
    end();

    start("MakeITable");
    {
        ITabHandle inverse = (ITabHandle)NewHandle(0);
        MakeITable(four, inverse, 3);
        add(" err %d size %ld", QDError(), GetHandleSize((Handle)inverse));
        add(" res %d", (*inverse)->iTabRes);
        bytes((char *)*inverse + 4, 600);
        DisposeHandle((Handle)inverse);
    }
    end();

    start("SetEntries");
    {
        ColorSpec specs[3];
        PixMapHandle map = (*GetGDevice())->gdPMap;
        CTabHandle t = (*map)->pmTable;
        long seed = (*t)->ctSeed;
        int i;
        for (i = 0; i < 3; i++) {
            specs[i].value = 10 + i;
            specs[i].rgb = samples[6 + i];
        }
        ProtectEntry(12, 1);
        add(" protect err %d", QDError());
        SetEntries(-1, 2, specs);
        add(" indexed err %d changed %d", QDError(), (*t)->ctSeed != seed);
        for (i = 10; i < 13; i++) {
            add(" %d:%04X", i, (unsigned short)(*t)->ctTable[i].value);
            color(&(*t)->ctTable[i].rgb);
        }
        ProtectEntry(12, 0);
        SetEntries(20, 2, specs);
        add(" sequence err %d", QDError());
        for (i = 20; i < 23; i++) {
            add(" %d:%04X", i, (unsigned short)(*t)->ctTable[i].value);
            color(&(*t)->ctTable[i].rgb);
        }
        ReserveEntry(20, 1);
        add(" reserve err %d %04X", QDError(), (unsigned short)(*t)->ctTable[20].value);
        add(" index of reserved %ld", Color2Index(&specs[0].rgb));
        ReserveEntry(20, 0);
        add(" after %ld %04X", Color2Index(&specs[0].rgb), (unsigned short)(*t)->ctTable[20].value);
        SetEntries(300, 0, specs);
        add(" far err %d", QDError());
    }
    end();

    SetGWorld(old, oldDevice);
    DisposeGWorld(world);
}

static void pixMapFields(PixMapHandle h)
{
    PixMap *m;
    if (!h) {
        add(" nil");
        return;
    }
    m = *h;
    add(" handle %ld base %d rowBytes %04X bounds %d,%d,%d,%d version %d packType %d packSize %ld res %08lX %08lX",
        GetHandleSize((Handle)h), m->baseAddr != 0, (unsigned short)m->rowBytes, m->bounds.top, m->bounds.left,
        m->bounds.bottom, m->bounds.right, m->pmVersion, m->packType, m->packSize, (long)m->hRes, (long)m->vRes);
    add(" type %d size %d cmpCount %d cmpSize %d table %d", m->pixelType, m->pixelSize, m->cmpCount, m->cmpSize, m->pmTable != 0);
    if (m->pmTable)
        add(" tableSize %d seed %ld", (*m->pmTable)->ctSize, (*m->pmTable)->ctSeed);
}

static void patternFields(PixPatHandle h)
{
    PixPat *p;
    if (!h) {
        add(" nil");
        return;
    }
    p = *h;
    add(" handle %ld type %d map %d data %ld xdata %d valid %d xmap %d pat1", GetHandleSize((Handle)h), p->patType, p->patMap != 0,
        p->patData ? GetHandleSize(p->patData) : -1, p->patXData != 0, p->patXValid, p->patXMap != 0);
    bytes(&p->pat1Data, 8);
    pixMapFields(p->patMap);
    if (p->patData && GetHandleSize(p->patData) > 0 && GetHandleSize(p->patData) <= 64) {
        add(" data");
        bytes(*p->patData, GetHandleSize(p->patData));
    }
}

static void colorPorts(void)
{
    CGrafPort port;
    PixMapHandle map, other;
    PixPatHandle pattern, copy;

    OpenCPort(&port);
    start("OpenCPort");
    add(" err %d device %d version %04X chExtra %d pnHFrac %04X", QDError(), port.device, (unsigned short)port.portVersion,
        port.chExtra, (unsigned short)port.pnLocHFrac);
    add(" rect %d,%d,%d,%d", port.portRect.top, port.portRect.left, port.portRect.bottom, port.portRect.right);
    add(" fg %ld bk %ld", port.fgColor, port.bkColor);
    color(&port.rgbFgColor); color(&port.rgbBkColor);
    add(" pnSize %d,%d mode %d font %d vars %d", port.pnSize.h, port.pnSize.v, port.pnMode, port.txFont, port.grafVars != 0);
    if (port.grafVars) {
        GrafVars *vars = (GrafVars *)*port.grafVars;
        add(" opColor"); color(&vars->rgbOpColor);
        add(" hilite"); color(&vars->rgbHiliteColor);
    }
    pixMapFields(port.portPixMap);
    end();

    start("OpColor and HiliteColor");
    {
        RGBColor a = samples[6], b = samples[7];
        OpColor(&a);
        HiliteColor(&b);
        if (port.grafVars) {
            GrafVars *vars = (GrafVars *)*port.grafVars;
            color(&vars->rgbOpColor);
            color(&vars->rgbHiliteColor);
        }
    }
    end();

    start("PenPixPat default");
    patternFields(port.pnPixPat);
    end();

    map = NewPixMap();
    start("NewPixMap");
    add(" err %d", QDError());
    pixMapFields(map);
    end();
    start("CopyPixMap from port");
    other = NewPixMap();
    CopyPixMap(port.portPixMap, other);
    add(" err %d same table %d", QDError(), (*other)->pmTable == (*port.portPixMap)->pmTable);
    pixMapFields(other);
    end();
    DisposePixMap(other);

    pattern = NewPixPat();
    start("NewPixPat");
    add(" err %d", QDError());
    patternFields(pattern);
    end();

    start("MakeRGBPat");
    MakeRGBPat(pattern, (RGBColor *)&samples[6]);
    add(" err %d", QDError());
    patternFields(pattern);
    end();

    start("CopyPixPat");
    copy = NewPixPat();
    CopyPixPat(pattern, copy);
    add(" err %d", QDError());
    patternFields(copy);
    end();

    start("PenPixPat and PenPat");
    PenPixPat(copy);
    add(" holds %d", port.pnPixPat == copy);
    PenPat(&qd.gray);
    add(" after PenPat holds %d type %d", port.pnPixPat == copy, (*port.pnPixPat)->patType);
    BackPixPat(copy);
    add(" back holds %d", port.bkPixPat == copy);
    BackPat(&qd.white);
    add(" after BackPat holds %d", port.bkPixPat == copy);
    end();

    start("FillCRect");
    {
        Rect r = rect(0, 0, 2, 4);
        RGBColor c;
        int h;
        SetPortPix((*GetGDevice())->gdPMap);
        add(" port map is screen %d", port.portPixMap == (*GetGDevice())->gdPMap);
        FillCRect(&r, pattern);
        add(" err %d", QDError());
        for (h = 0; h < 4; h++) {
            GetCPixel(h, 0, &c);
            color(&c);
        }
        add(" fillPixPat holds %d", port.fillPixPat == pattern);
    }
    end();

    CloseCPort(&port);
    DisposePixPat(pattern);
    DisposePixMap(map);

    start("GetPixPat missing");
    add(" %d err %d", GetPixPat(1234) != 0, QDError());
    end();
    start("GetCCursor missing");
    add(" %d", GetCCursor(1234) != 0);
    end();
    start("GetNewPalette missing");
    add(" %d", GetNewPalette(1234) != 0);
    end();
}

static void entries(PaletteHandle p, int count)
{
    int i;
    for (i = 0; i < count; i++) {
        RGBColor c = { 0x1111, 0x2222, 0x3333 };
        short usage = 99, tolerance = 99;
        GetEntryColor(p, i, &c);
        GetEntryUsage(p, i, &usage, &tolerance);
        add(" %d:", i);
        color(&c);
        add(",%d,%d", usage, tolerance);
    }
}

static void palettes(void)
{
    PaletteHandle p, q;
    CTabHandle four = GetCTable(4), t;
    CWindowPtr window;
    Rect bounds = rect(60, 20, 160, 220);

    InitPalettes();
    start("PMgrVersion");
    add(" %04X", (unsigned short)PMgrVersion());
    end();

    p = NewPalette(4, four, pmTolerant, 0x1000);
    start("NewPalette 4 from clut 4");
    add(" handle %ld entries %d", GetHandleSize((Handle)p), (*p)->pmEntries);
    entries(p, 5);
    end();

    start("NewPalette 3 without table");
    q = NewPalette(3, 0, pmExplicit, 5);
    entries(q, 3);
    end();

    start("SetEntryColor and Usage");
    SetEntryColor(p, 1, (RGBColor *)&samples[6]);
    SetEntryUsage(p, 2, pmAnimated, 7);
    SetEntryUsage(p, 3, -1, 9);
    SetEntryColor(p, 7, (RGBColor *)&samples[6]);
    entries(p, 4);
    end();

    start("CopyPalette");
    CopyPalette(p, q, 1, 0, 2);
    add(" entries %d", (*q)->pmEntries);
    entries(q, 3);
    CopyPalette(p, q, 0, 2, 3);
    add(" grown %d", (*q)->pmEntries);
    entries(q, 5);
    end();

    start("ResizePalette");
    ResizePalette(q, 7);
    add(" %d", (*q)->pmEntries);
    entries(q, 7);
    ResizePalette(q, 2);
    add(" %d", (*q)->pmEntries);
    end();

    start("Palette2CTab");
    t = (CTabHandle)NewHandle(8);
    Palette2CTab(p, t);
    table(t);
    end();

    start("CTab2Palette");
    CTab2Palette(four, q, pmCourteous, 3);
    add(" entries %d", (*q)->pmEntries);
    entries(q, 4);
    end();

    start("PaletteUpdates");
    add(" %d", GetPaletteUpdates(p));
    SetPaletteUpdates(p, pmFgUpdates);
    add(" %04X", (unsigned short)GetPaletteUpdates(p));
    end();

    window = (CWindowPtr)NewCWindow(0, &bounds, "\pp", 1, 0, (WindowPtr)-1, 0, 0);
    if (window) {
        SetPort((GrafPtr)window);
        start("SetPalette");
        add(" none %d", GetPalette((WindowPtr)window) == 0);
        SetPalette((WindowPtr)window, p, 1);
        add(" set %d", GetPalette((WindowPtr)window) == p);
        ActivatePalette((WindowPtr)window);
        NSetPalette((WindowPtr)window, p, pmAllUpdates);
        add(" updates %04X", (unsigned short)GetPaletteUpdates(p));
        PmForeColor(1);
        add(" PmForeColor fg %ld", window->fgColor);
        color(&window->rgbFgColor);
        PmBackColor(2);
        add(" PmBackColor");
        color(&window->rgbBkColor);
        PmForeColor(99);
        color(&window->rgbFgColor);
        AnimateEntry((WindowPtr)window, 2, (RGBColor *)&samples[7]);
        add(" animated");
        entries(p, 3);
        AnimatePalette((WindowPtr)window, four, 2, 0, 2);
        add(" animated table");
        entries(p, 3);
        add(" Entry2Index %ld %ld", Entry2Index(0), Entry2Index(1));
        end();
        DisposeWindow((WindowPtr)window);
    }
    DisposePalette(p);
    DisposePalette(q);
}

static void deviceFields(GDHandle h)
{
    GDevice *d = *h;
    add(" handle %ld ref %d id %d type %d res %d flags %04X rect %d,%d,%d,%d mode %ld next %d", GetHandleSize((Handle)h), d->gdRefNum,
        d->gdID, d->gdType, d->gdResPref, (unsigned short)d->gdFlags, d->gdRect.top, d->gdRect.left, d->gdRect.bottom,
        d->gdRect.right, d->gdMode, d->gdNextGD != 0);
}

static void devices(void)
{
    GDHandle main = GetMainDevice(), made;
    short h = 0, v = 0;
    int i;
    Rect r = rect(0, 0, 100, 100), far = rect(5000, 5000, 5100, 5100);

    start("main device");
    deviceFields(main);
    add(" depth %d", (*(*main)->gdPMap)->pixelSize);
    end();

    start("TestDeviceAttribute");
    for (i = 0; i < 16; i++)
        add(" %d", TestDeviceAttribute(main, i) != 0);
    end();

    start("ScreenRes");
    ScreenRes(&h, &v);
    add(" %d %d", h, v);
    end();

    start("GetMaxDevice");
    add(" %d %d", GetMaxDevice(&r) == main, GetMaxDevice(&far) == 0);
    end();

    start("HasDepth");
    for (i = 1; i <= 64; i *= 2)
        add(" %d:%d", i, HasDepth(main, i, 1, 1));
    add(" 3:%d", HasDepth(main, 3, 1, 1));
    end();

    start("NewGDevice");
    made = NewGDevice(0, -1);
    add(" err %d", QDError());
    if (made) {
        deviceFields(made);
        add(" pmap %d itable %d", (*made)->gdPMap != 0, (*made)->gdITable != 0);
        pixMapFields((*made)->gdPMap);
        SetDeviceAttribute(made, screenDeviceBit, 1);
        add(" flags %04X", (unsigned short)(*made)->gdFlags);
        SetDeviceAttribute(made, screenDeviceBit, 0);
        add(" %04X", (unsigned short)(*made)->gdFlags);
        DisposeGDevice(made);
    }
    end();

    start("GetCWMgrPort");
    {
        CGrafPtr port = 0;
        GetCWMgrPort(&port);
        add(" %d", port != 0);
    }
    end();

    /* GDeviceChanged, CTabChanged and PortChanged on the main device or the
     * current port hung this probe on Mac OS 9.2.2, so they are not called. */

    start("NewScreenBuffer");
    {
        GDHandle device = 0;
        PixMapHandle map = 0;
        short err = NewScreenBuffer(&r, 0, &device, &map);
        add(" err %d device %d", err, device == main);
        pixMapFields(map);
        if (map)
            DisposeScreenBuffer(map);
    }
    end();
}

static void portFields(void)
{
    GrafPtr port = qd.thePort;
    start("GrafDevice and ColorBit");
    add(" device %d colrBit %d", port->device, port->colrBit);
    GrafDevice(5);
    ColorBit(7);
    add(" now %d %d", port->device, port->colrBit);
    GrafDevice(0);
    ColorBit(0);
    end();
}

int main(void)
{
    GrafPort port;
    if (!begin("\pColorManager.txt"))
        return 1;
    InitWindows();
    InitCursor();
    OpenPort(&port);

    portFields();
    tables();
    inWorld(1);
    inWorld(2);
    inWorld(4);
    inWorld(8);
    inWorld(16);
    inWorld(32);
    subTable();
    colorPorts();
    SetPort(&port);
    devices();
    palettes();

    finish();
    return 0;
}
