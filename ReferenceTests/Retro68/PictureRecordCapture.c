/*
 * Captures what OpenPicture records, in a GrafPort and in a color world, what
 * DrawPicture gives the port's procedures, and what the procedures are called
 * with when a program installs its own. Writes "PictureRecord.txt".
 */
#include "ProbeLog.h"

static Rect area;
static GrafPort mono;
static unsigned char monoBits[64 * 8];
static GWorldPtr world;
static Pattern gray, black;

static void setUpMono(void)
{
    OpenPort(&mono);
    mono.portBits.baseAddr = (Ptr)monoBits;
    mono.portBits.rowBytes = 8;
    mono.portBits.bounds = rect(0, 0, 64, 64);
    mono.portRect = mono.portBits.bounds;
    RectRgn(mono.visRgn, &mono.portRect);
    ClipRect(&mono.portRect);
}

static void reset(void)
{
    PenNormal();
    TextFont(0);
    TextSize(0);
    TextFace(0);
    TextMode(srcOr);
    ForeColor(blackColor);
    BackColor(whiteColor);
    BackPat(&qd.white);
    SetOrigin(0, 0);
    ClipRect(&area);
}

static void dump(PicHandle pic)
{
    long size;
    if (!pic) {
        add(" nil");
        return;
    }
    size = GetHandleSize((Handle)pic);
    add(" size %ld picSize %d", size, (*pic)->picSize);
    HLock((Handle)pic);
    bytes(*pic, size > 1500 ? 1500 : size);
    HUnlock((Handle)pic);
}

typedef void (*Scene)(void);

static void record(const char *port, const char *name, Scene scene)
{
    PicHandle pic;
    reset();
    start("record %s %s", port, name);
    pic = OpenPicture(&area);
    if (scene)
        scene();
    ClosePicture();
    add(" err %d", QDError());
    dump(pic);
    end();
    if (pic)
        KillPicture(pic);
}

static void nothing(void) {}
static void aLine(void) { MoveTo(2, 3); LineTo(20, 30); }
static void shortLines(void) { MoveTo(2, 3); Line(4, 5); Line(-6, 7); LineTo(200, 3); }
static void rects(void)
{
    Rect r = rect(1, 2, 11, 22), s = rect(3, 4, 13, 24);
    FrameRect(&r); PaintRect(&r); EraseRect(&r); InvertRect(&r); FillRect(&r, &gray);
    FrameRect(&s); FrameRect(&s);
}
static void rounds(void)
{
    Rect r = rect(1, 2, 21, 42);
    FrameRoundRect(&r, 8, 10); PaintRoundRect(&r, 8, 10); EraseRoundRect(&r, 6, 6); InvertRoundRect(&r, 8, 10);
    FillRoundRect(&r, 8, 10, &gray);
}
static void ovals(void)
{
    Rect r = rect(1, 2, 21, 42), s = rect(2, 3, 22, 43);
    FrameOval(&r); PaintOval(&r); EraseOval(&s); InvertOval(&s); FillOval(&s, &gray);
}
static void arcs(void)
{
    Rect r = rect(1, 2, 21, 42);
    FrameArc(&r, 0, 90); PaintArc(&r, 0, 90); PaintArc(&r, 45, -180); EraseArc(&r, 0, 90);
    InvertArc(&r, 10, 20); FillArc(&r, 0, 90, &gray);
}
static void regions(void)
{
    RgnHandle a = NewRgn(), b = NewRgn();
    SetRectRgn(a, 1, 2, 11, 12);
    SetRectRgn(b, 20, 2, 31, 12);
    UnionRgn(a, b, b);
    FrameRgn(a); PaintRgn(b); EraseRgn(b); InvertRgn(a); FillRgn(b, &gray);
    DisposeRgn(a);
    DisposeRgn(b);
}
static void polygons(void)
{
    PolyHandle p = OpenPoly();
    MoveTo(2, 2); LineTo(30, 5); LineTo(10, 25); LineTo(2, 2);
    ClosePoly();
    FramePoly(p); PaintPoly(p); ErasePoly(p); InvertPoly(p); FillPoly(p, &gray);
    KillPoly(p);
}
static void pen(void)
{
    Rect r = rect(1, 2, 11, 22);
    PenSize(3, 4); PenMode(patXor); PenPat(&gray); BackPat(&black);
    FrameRect(&r);
    PenNormal(); FrameRect(&r);
}
static void hidden(void)
{
    Rect r = rect(1, 2, 11, 22);
    HidePen(); FrameRect(&r); MoveTo(1, 1); LineTo(9, 9); ShowPen(); PaintRect(&r);
}
static void colors(void)
{
    Rect r = rect(1, 2, 11, 22);
    RGBColor teal = { 0x1234, 0x5678, 0x9ABC }, pink = { 0xFFFF, 0x8000, 0x8000 };
    ForeColor(redColor); BackColor(cyanColor); PaintRect(&r);
    RGBForeColor(&teal); RGBBackColor(&pink); PaintRect(&r);
}
static void clipping(void)
{
    Rect r = rect(1, 2, 11, 22), c = rect(0, 0, 8, 8);
    ClipRect(&c); PaintRect(&r); SetOrigin(5, 6); PaintRect(&r); ClipRect(&area); PaintRect(&r);
}
static void textOps(void)
{
    MoveTo(4, 20); DrawString("\pHi");
    DrawString("\pthere");
    MoveTo(4, 40); DrawChar('x');
    Move(0, 5); DrawChar('y');
    TextFont(3); TextSize(18); TextFace(bold + italic); TextMode(srcXor);
    MoveTo(300, 40); DrawText("abcd", 1, 2);
}
static void comments(void)
{
    Handle h = NewHandle(5);
    memcpy(*h, "hello", 5);
    PicComment(100, 0, 0);
    PicComment(150, 5, h);
    PicComment(151, 3, h);
    DisposeHandle(h);
}
static void bits(void)
{
    static unsigned char small[8 * 2], big[16 * 12];
    BitMap map;
    Rect from, to = rect(2, 2, 10, 18);
    int i;
    for (i = 0; i < sizeof small; i++) small[i] = i * 17;
    for (i = 0; i < sizeof big; i++) big[i] = i < 100 ? 0xF0 : i;
    map.baseAddr = (Ptr)small; map.rowBytes = 2; map.bounds = rect(0, 0, 8, 16);
    from = map.bounds;
    CopyBits(&map, &qd.thePort->portBits, &from, &to, srcCopy, 0);
    map.baseAddr = (Ptr)big; map.rowBytes = 12; map.bounds = rect(0, 0, 16, 96);
    from = map.bounds;
    CopyBits(&map, &qd.thePort->portBits, &from, &to, srcXor, 0);
}

static void scenes(const char *port)
{
    record(port, "nothing", nothing);
    record(port, "line", aLine);
    record(port, "short lines", shortLines);
    record(port, "rects", rects);
    record(port, "round rects", rounds);
    record(port, "ovals", ovals);
    record(port, "arcs", arcs);
    record(port, "regions", regions);
    record(port, "polygons", polygons);
    record(port, "pen", pen);
    record(port, "hidden pen", hidden);
    record(port, "colors", colors);
    record(port, "clipping", clipping);
    record(port, "text", textOps);
    record(port, "comments", comments);
    record(port, "bits", bits);
}

/* The procedures a program installs. */

static pascal void myLine(Point p) { add(" [line %d,%d]", p.h, p.v); StdLine(p); }
static pascal void myRect(GrafVerb v, const Rect *r) { add(" [rect %d %d,%d,%d,%d]", v, r->top, r->left, r->bottom, r->right); StdRect(v, r); }
static pascal void myRRect(GrafVerb v, const Rect *r, short w, short h) { add(" [rrect %d %d,%d,%d,%d %d %d]", v, r->top, r->left, r->bottom, r->right, w, h); StdRRect(v, r, w, h); }
static pascal void myOval(GrafVerb v, const Rect *r) { add(" [oval %d %d,%d,%d,%d]", v, r->top, r->left, r->bottom, r->right); StdOval(v, r); }
static pascal void myArc(GrafVerb v, const Rect *r, short a, short b) { add(" [arc %d %d,%d,%d,%d %d %d]", v, r->top, r->left, r->bottom, r->right, a, b); StdArc(v, r, a, b); }
static pascal void myPoly(GrafVerb v, PolyHandle p) { add(" [poly %d size %d]", v, (*p)->polySize); StdPoly(v, p); }
static pascal void myRgn(GrafVerb v, RgnHandle r) { add(" [rgn %d size %d]", v, (*r)->rgnSize); StdRgn(v, r); }
static pascal void myBits(const BitMap *s, const Rect *sr, const Rect *dr, short mode, RgnHandle mask)
{
    add(" [bits rowBytes %d %d,%d,%d,%d to %d,%d,%d,%d mode %d mask %d]", s->rowBytes & 0x3FFF, sr->top, sr->left, sr->bottom, sr->right,
        dr->top, dr->left, dr->bottom, dr->right, mode, mask != 0);
    StdBits(s, sr, dr, mode, mask);
}
static pascal void myComment(short kind, short size, Handle h) { add(" [comment %d %d %d]", kind, size, h != 0); StdComment(kind, size, h); }
static pascal short myMeas(short count, const void *p, Point *num, Point *den, FontInfo *info)
{
    short width = StdTxMeas(count, (Ptr)p, num, den, info);
    add(" [meas %d %d/%d %d/%d width %d info %d %d %d %d]", count, num->h, num->v, den->h, den->v, width,
        info->ascent, info->descent, info->widMax, info->leading);
    return width;
}
static pascal void myText(short count, const void *p, Point num, Point den)
{
    add(" [text %d %d/%d %d/%d]", count, num.h, num.v, den.h, den.v);
    StdText(count, (Ptr)p, num, den);
}
static pascal void myGetPic(void *p, short count) { StdGetPic(p, count); add(" [get %d]", count); }
static pascal void myPutPic(const void *p, short count) { add(" [put %d]", count); StdPutPic(p, count); }

static QDProcs procs;

static void install(void)
{
    SetStdProcs(&procs);
    start("SetStdProcs fills");
    add(" %d%d%d%d%d%d%d%d%d%d%d%d%d", procs.textProc != 0, procs.lineProc != 0, procs.rectProc != 0, procs.rRectProc != 0,
        procs.ovalProc != 0, procs.arcProc != 0, procs.polyProc != 0, procs.rgnProc != 0, procs.bitsProc != 0,
        procs.commentProc != 0, procs.txMeasProc != 0, procs.getPicProc != 0, procs.putPicProc != 0);
    end();
    procs.textProc = NewQDTextProc(myText);
    procs.lineProc = NewQDLineProc(myLine);
    procs.rectProc = NewQDRectProc(myRect);
    procs.rRectProc = NewQDRRectProc(myRRect);
    procs.ovalProc = NewQDOvalProc(myOval);
    procs.arcProc = NewQDArcProc(myArc);
    procs.polyProc = NewQDPolyProc(myPoly);
    procs.rgnProc = NewQDRgnProc(myRgn);
    procs.bitsProc = NewQDBitsProc(myBits);
    procs.commentProc = NewQDCommentProc(myComment);
    procs.txMeasProc = NewQDTexMeasProc(myMeas);
    procs.getPicProc = NewQDGetPicProc(myGetPic);
    procs.putPicProc = NewQDPutPicProc(myPutPic);
}

static void trace(const char *name, Scene scene)
{
    reset();
    start("procs %s", name);
    scene();
    add(" pen %d,%d", qd.thePort->pnLoc.h, qd.thePort->pnLoc.v);
    end();
}

static void measure(void)
{
    MoveTo(4, 20);
    add(" widths %d %d", StringWidth("\pHello"), CharWidth('W'));
}

static void traces(void)
{
    PicHandle pic;
    trace("line", aLine);
    trace("short lines", shortLines);
    trace("rects", rects);
    trace("round rects", rounds);
    trace("ovals", ovals);
    trace("arcs", arcs);
    trace("regions", regions);
    trace("polygons", polygons);
    trace("hidden pen", hidden);
    trace("text", textOps);
    trace("measure", measure);
    trace("comments", comments);
    trace("bits", bits);

    reset();
    start("procs record and replay");
    pic = OpenPicture(&area);
    aLine();
    rects();
    textOps();
    ClosePicture();
    add(" | replay");
    reset();
    DrawPicture(pic, &area);
    add(" | replay doubled");
    {
        Rect twice = rect(0, 0, 128, 128);
        DrawPicture(pic, &twice);
    }
    end();
    KillPicture(pic);
}

int main(void)
{
    GDHandle device;
    GWorldPtr screen;
    Rect bounds = rect(0, 0, 64, 64);
    if (!begin("\pPictureRecord.txt"))
        return 1;
    area = bounds;
    gray = qd.gray;
    black = qd.black;

    GetGWorld(&screen, &device);
    setUpMono();
    scenes("mono");

    if (NewGWorld(&world, 8, &bounds, 0, 0, 0) == noErr) {
        LockPixels(GetGWorldPixMap(world));
        SetGWorld(world, 0);
        scenes("color");
        SetGWorld(screen, device);
    }

    SetPort(&mono);
    reset();
    start("OpenCPicture");
    {
        OpenCPicParams params;
        PicHandle pic;
        params.srcRect = area;
        params.hRes = 0x00900000;
        params.vRes = 0x00900000;
        params.version = -2;
        params.reserved1 = 0;
        params.reserved2 = 0;
        pic = OpenCPicture(&params);
        rects();
        ClosePicture();
        dump(pic);
        if (pic)
            KillPicture(pic);
    }
    end();

    install();
    mono.grafProcs = &procs;
    SetPort(&mono);
    traces();
    mono.grafProcs = 0;

    finish();
    return 0;
}
