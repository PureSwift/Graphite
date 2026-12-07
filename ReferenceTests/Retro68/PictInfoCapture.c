/*
 * Captures the Picture Utilities: what GetPictInfo, GetPixMapInfo and a
 * survey made with NewPictInfo report about pictures and pixel maps. Writes
 * "PictInfo.txt".
 */
#include "ProbeLog.h"

enum { returnColorTable = 1, returnPalette = 2, recordComments = 4, recordFontInfo = 8, suppressBlackAndWhite = 16 };

static Rect area;

static void table(CTabHandle t)
{
    int i, count;
    if (!t) {
        add(" table nil");
        return;
    }
    count = (*t)->ctSize + 1;
    add(" table %d flags %04X", count, (unsigned short)(*t)->ctFlags);
    for (i = 0; i < count && i < 12; i++)
        add(" %d:%04X%04X%04X", (*t)->ctTable[i].value, (*t)->ctTable[i].rgb.red, (*t)->ctTable[i].rgb.green,
            (*t)->ctTable[i].rgb.blue);
}

static void report(OSErr err, PictInfo *info)
{
    int i;
    add(" err %d", err);
    if (err)
        return;
    add(" version %d unique %ld palette %d", info->version, info->uniqueColors, info->thePalette != 0);
    if (info->thePalette) {
        add(" entries %d", (*info->thePalette)->pmEntries);
        for (i = 0; i < (*info->thePalette)->pmEntries && i < 12; i++) {
            ColorInfo *c = &(*info->thePalette)->pmInfo[i];
            add(" %04X%04X%04X,%d,%d", c->ciRGB.red, c->ciRGB.green, c->ciRGB.blue, c->ciUsage, c->ciTolerance);
        }
    }
    table(info->theColorTable);
    add(" res %08lX %08lX depth %d source %d,%d,%d,%d", (long)info->hRes, (long)info->vRes, info->depth,
        info->sourceRect.top, info->sourceRect.left, info->sourceRect.bottom, info->sourceRect.right);
    add(" text %ld line %ld rect %ld rrect %ld oval %ld arc %ld poly %ld rgn %ld bitmap %ld pixmap %ld",
        info->textCount, info->lineCount, info->rectCount, info->rRectCount, info->ovalCount, info->arcCount,
        info->polyCount, info->regionCount, info->bitMapCount, info->pixMapCount);
    add(" comments %ld unique %ld", info->commentCount, info->uniqueComments);
    if (info->commentHandle) {
        add(" size %ld", (long)GetHandleSize((Handle)info->commentHandle));
        bytes(*info->commentHandle, GetHandleSize((Handle)info->commentHandle));
    }
    add(" fonts %ld", info->uniqueFonts);
    if (info->fontHandle) {
        add(" size %ld", (long)GetHandleSize((Handle)info->fontHandle));
        for (i = 0; i < info->uniqueFonts && i < 8; i++) {
            FontSpec *f = &(*info->fontHandle)[i];
            add(" [%d %d %08lX %08lX %08lX %08lX %d %ld]", f->pictFontID, f->sysFontID, (long)f->size[0],
                (long)f->size[1], (long)f->size[2], (long)f->size[3], f->style, (long)f->nameOffset);
        }
    }
    if (info->fontNamesHandle) {
        add(" names");
        bytes(*info->fontNamesHandle, GetHandleSize(info->fontNamesHandle));
    }
}

static void picture(const char *name, PicHandle pic, short verb, short colors, short method)
{
    PictInfo info;
    memset(&info, 0, sizeof info);
    start("GetPictInfo %s verb %d colors %d method %d", name, verb, colors, method);
    report(GetPictInfo(pic, &info, verb, colors, method, 0), &info);
    end();
}

static void shapes(void)
{
    Rect r = rect(1, 2, 21, 42), small = rect(2, 2, 10, 10);
    PolyHandle p;
    RgnHandle g = NewRgn();
    Handle h = NewHandle(3);
    RGBColor red = { 0xFFFF, 0, 0 }, teal = { 0x1234, 0x5678, 0x9ABC };

    MoveTo(2, 3); LineTo(20, 30); LineTo(40, 30);
    RGBForeColor(&red);
    FrameRect(&r); PaintRect(&r); FrameRoundRect(&r, 8, 8); PaintOval(&r); FrameArc(&r, 0, 90);
    RGBForeColor(&teal);
    p = OpenPoly(); MoveTo(2, 2); LineTo(30, 5); LineTo(10, 25); LineTo(2, 2); ClosePoly();
    PaintPoly(p);
    SetRectRgn(g, 1, 2, 11, 12);
    PaintRgn(g);
    ForeColor(blackColor);
    TextFont(3); TextSize(9); TextFace(0); MoveTo(4, 20); DrawString("\pone");
    TextSize(18); DrawString("\ptwo");
    TextFace(bold); DrawString("\pthree");
    TextFont(4); TextSize(12); TextFace(0); DrawString("\pfour");
    TextFont(0); TextSize(0);
    PicComment(100, 0, 0);
    PicComment(150, 3, h);
    PicComment(150, 3, h);
    CopyBits(&qd.thePort->portBits, &qd.thePort->portBits, &small, &small, srcCopy, 0);
    KillPoly(p);
    DisposeRgn(g);
    DisposeHandle(h);
}

static void plain(void)
{
    Rect r = rect(1, 2, 21, 42);
    FrameRect(&r);
}

static PicHandle record(void (*scene)(void))
{
    PicHandle pic = OpenPicture(&area);
    scene();
    ClosePicture();
    return pic;
}

static void survey(PicHandle first, PicHandle second, PixMapHandle map)
{
    PictInfoID id = 0;
    PictInfo info;
    OSErr err;
    start("NewPictInfo");
    err = NewPictInfo(&id, returnColorTable | recordComments | recordFontInfo, 8, 0, 0);
    add(" err %d id %d", err, id != 0);
    add(" record %d", RecordPictInfo(id, first));
    add(" again %d", RecordPictInfo(id, second));
    add(" pixmap %d", RecordPixMapInfo(id, map));
    end();
    memset(&info, 0, sizeof info);
    start("RetrievePictInfo");
    report(RetrievePictInfo(id, &info, 8), &info);
    end();
    start("DisposePictInfo");
    add(" %d", DisposePictInfo(id));
    add(" retrieve %d", RetrievePictInfo(id, &info, 8));
    add(" dispose %d", DisposePictInfo(id));
    end();
}

int main(void)
{
    GWorldPtr world, screen;
    GDHandle device;
    PicHandle color, simple, mono, extended;
    GrafPort port;
    PictInfo info;
    OpenCPicParams params;
    Rect bounds = rect(0, 0, 64, 64);
    RGBColor red = { 0xFFFF, 0, 0 };
    Rect half = rect(0, 0, 32, 64);

    if (!begin("\pPictInfo.txt"))
        return 1;
    area = bounds;
    GetGWorld(&screen, &device);
    OpenPort(&port);
    mono = record(shapes);

    if (NewGWorld(&world, 8, &bounds, 0, 0, 0) != noErr)
        return 1;
    LockPixels(GetGWorldPixMap(world));
    SetGWorld(world, 0);
    EraseRect(&area);
    RGBForeColor(&red);
    PaintRect(&half);
    ForeColor(blackColor);
    color = record(shapes);
    simple = record(plain);
    params.srcRect = bounds;
    params.hRes = 0x00900000;
    params.vRes = 0x00900000;
    params.version = -2;
    params.reserved1 = 0;
    params.reserved2 = 0;
    extended = OpenCPicture(&params);
    plain();
    ClosePicture();

    picture("color", color, 0, 0, 0);
    picture("color", color, returnColorTable | recordComments | recordFontInfo, 8, 0);
    picture("color", color, returnColorTable, 3, 1);
    picture("color", color, returnPalette | suppressBlackAndWhite, 8, 2);
    picture("simple", simple, returnColorTable, 4, 0);
    picture("mono", mono, returnColorTable | recordComments | recordFontInfo, 8, 0);
    picture("extended", extended, 0, 0, 0);

    start("GetPixMapInfo");
    memset(&info, 0, sizeof info);
    EraseRect(&area);
    RGBForeColor(&red);
    PaintRect(&half);
    report(GetPixMapInfo(GetGWorldPixMap(world), &info, returnColorTable, 8, 0, 0), &info);
    end();
    start("GetPixMapInfo suppressed");
    memset(&info, 0, sizeof info);
    report(GetPixMapInfo(GetGWorldPixMap(world), &info, returnPalette | suppressBlackAndWhite, 4, 1, 0), &info);
    end();

    survey(color, simple, GetGWorldPixMap(world));
    SetGWorld(screen, device);
    finish();
    return 0;
}
