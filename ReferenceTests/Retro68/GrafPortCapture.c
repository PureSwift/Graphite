/*
 * Captures what a GrafPort holds, and how the calls that open, switch and
 * change a port move its fields, writing "GrafPort.txt" next to itself. It
 * refuses to run if that file is already there. The file is flushed after
 * every line, so a call that crashes leaves the lines before it; the calls
 * most likely to crash come last.
 *
 * Every port here is made by the probe, over a 32 by 16 pixel bitmap in
 * memory, never the screen. dump prints every field of a port's record but
 * the addresses (a region's size and box stand in for its handle); the
 * pixel base address is reported as whether it is the probe's bitmap.
 */
#include <Quickdraw.h>
#include <MacMemory.h>
#include <Files.h>
#include <Fonts.h>
#include <stdio.h>
#include <string.h>

static short out;
static GrafPort port, other;
static BitMap bits;
static char pixels[4 * 16];

static void line(const char *text)
{
    long count = strlen(text);
    FSWrite(out, &count, text);
    count = 1;
    FSWrite(out, &count, "\r");
    FlushVol(0, 0);
}

static int pat(char *text, int used, const char *name, const Pattern *p)
{
    int i;
    used += snprintf(text + used, 600 - used, " %s", name);
    for (i = 0; i < 8; i++) used += snprintf(text + used, 600 - used, "%s%02X", i ? "" : " ", p->pat[i]);
    return used;
}

static int region(char *text, int used, const char *name, RgnHandle r)
{
    /* text has room for 600 bytes */
    if (!r) return used + snprintf(text + used, 600 - used, " %s nil", name);
    return used + snprintf(text + used, 600 - used, " %s size %d box (%d,%d,%d,%d)", name,
        (int)(*r)->rgnSize, (*r)->rgnBBox.top, (*r)->rgnBBox.left, (*r)->rgnBBox.bottom, (*r)->rgnBBox.right);
}

/* Every field of a port's record. */
static void dump(const char *label, GrafPtr p)
{
    char text[600];
    int used = snprintf(text, sizeof text, "%s ->", label);
    used += snprintf(text + used, sizeof text - used,
        " device %d base %s rowBytes %d bounds (%d,%d,%d,%d) portRect (%d,%d,%d,%d)",
        p->device, p->portBits.baseAddr == pixels ? "bitmap" : "other", p->portBits.rowBytes,
        p->portBits.bounds.top, p->portBits.bounds.left, p->portBits.bounds.bottom, p->portBits.bounds.right,
        p->portRect.top, p->portRect.left, p->portRect.bottom, p->portRect.right);
    used = region(text, used, "visRgn", p->visRgn);
    used = region(text, used, "clipRgn", p->clipRgn);
    used = pat(text, used, "bkPat", &p->bkPat);
    used = pat(text, used, "fillPat", &p->fillPat);
    used += snprintf(text + used, sizeof text - used, " pnLoc (%d,%d) pnSize (%d,%d) pnMode %d",
        p->pnLoc.v, p->pnLoc.h, p->pnSize.v, p->pnSize.h, p->pnMode);
    used = pat(text, used, "pnPat", &p->pnPat);
    used += snprintf(text + used, sizeof text - used,
        " pnVis %d txFont %d txFace %d txMode %d txSize %d spExtra %ld fgColor %ld bkColor %ld colrBit %d patStretch %d"
        " picSave %s rgnSave %s polySave %s grafProcs %s",
        p->pnVis, p->txFont, (int)p->txFace, p->txMode, p->txSize, (long)p->spExtra, p->fgColor, p->bkColor,
        p->colrBit, p->patStretch, p->picSave ? "set" : "nil", p->rgnSave ? "set" : "nil",
        p->polySave ? "set" : "nil", p->grafProcs ? "set" : "nil");
    line(text);
}

static void here(const char *label)
{
    GrafPtr current;
    char text[100];
    GetPort(&current);
    snprintf(text, sizeof text, "%s -> current is %s", label,
             current == &port ? "port" : current == &other ? "other" : current ? "another" : "nil");
    line(text);
}

static void point(const char *label, Point p)
{
    char text[100];
    snprintf(text, sizeof text, "%s -> (%d,%d)", label, p.v, p.h);
    line(text);
}

int main(void)
{
    static const unsigned char name[] = { 12, 'G','r','a','f','P','o','r','t','.','t','x','t' };
    Rect box = { 0, 0, 16, 32 }, small = { 2, 3, 8, 12 }, big = { -100, -100, 100, 100 }, back;
    Point where;
    PenState saved;
    RgnHandle rgn;
    GrafPtr original;

    if (Create(name, 0, 'Grph', 'TEXT') != noErr) return 1;
    if (FSOpen(name, 0, &out) != noErr) return 2;

    line("# Before any port of ours");
    GetPort(&original);
    line(original ? "GetPort -> a port is current" : "GetPort -> nil");

    line("# A new port");
    OpenPort(&port);
    dump("OpenPort", &port);
    here("after OpenPort");
    bits.baseAddr = pixels;
    bits.rowBytes = 4;
    bits.bounds = box;
    SetPortBits(&bits);
    dump("SetPortBits", &port);
    port.portRect = box;
    RectRgn(port.visRgn, &box);
    RectRgn(port.clipRgn, &box);
    dump("after making the port 32 by 16", &port);

    line("# Origin, size and position");
    SetOrigin(10, 20);
    dump("SetOrigin 10,20", &port);
    where.h = 0; where.v = 0; LocalToGlobal(&where); point("LocalToGlobal 0,0", where);
    where.h = 5; where.v = 7; GlobalToLocal(&where); point("GlobalToLocal 5,7", where);
    SetOrigin(0, 0);
    dump("SetOrigin 0,0", &port);
    PortSize(20, 10);
    dump("PortSize 20,10", &port);
    MovePortTo(3, 4);
    dump("MovePortTo 3,4", &port);
    SetOrigin(-5, -6);
    dump("SetOrigin -5,-6", &port);
    SetOrigin(0, 0);

    line("# The clip region");
    ClipRect(&small);
    dump("ClipRect 2,3,8,12", &port);
    ClipRect(&big);
    dump("ClipRect larger than the port", &port);
    rgn = NewRgn(); RectRgn(rgn, &small);
    SetClip(rgn);
    dump("SetClip", &port);
    SetRect(&back, 0, 0, 0, 0); RectRgn(rgn, &back);
    GetClip(rgn);
    {
        char text[600];
        int used = snprintf(text, sizeof text, "GetClip into a region ->");
        region(text, used, "rgn", rgn);
        line(text);
    }
    DisposeRgn(rgn);

    line("# The pen");
    MoveTo(5, 6); dump("MoveTo 5,6", &port);
    Move(1, 2); dump("Move 1,2", &port);
    PenSize(3, 4); dump("PenSize 3,4", &port);
    PenSize(0, 0); dump("PenSize 0,0", &port);
    PenSize(-2, -3); dump("PenSize -2,-3", &port);
    PenMode(patXor); dump("PenMode patXor", &port);
    PenPat(&qd.gray); dump("PenPat gray", &port);
    HidePen(); dump("HidePen", &port);
    HidePen(); dump("HidePen again", &port);
    ShowPen(); dump("ShowPen", &port);
    ShowPen(); dump("ShowPen again", &port);
    GetPenState(&saved);
    PenNormal(); dump("PenNormal", &port);
    SetPenState(&saved); dump("SetPenState to the saved one", &port);
    PenNormal();
    BackPat(&qd.black); dump("BackPat black", &port);
    BackPat(&qd.white);

    line("# Text and colors");
    TextFont(3); dump("TextFont 3", &port);
    TextFace(bold | italic); dump("TextFace bold+italic", &port);
    TextFace(0xFF); dump("TextFace 0xFF", &port);
    TextFace(0);
    TextMode(srcXor); dump("TextMode srcXor", &port);
    TextSize(12); dump("TextSize 12", &port);
    TextSize(0); dump("TextSize 0", &port);
    SpaceExtra(0x00018000); dump("SpaceExtra 1.5", &port);
    ForeColor(redColor); dump("ForeColor red", &port);
    BackColor(greenColor); dump("BackColor green", &port);
    ForeColor(blackColor); BackColor(whiteColor);

    line("# Two ports");
    OpenPort(&other);
    here("after OpenPort other");
    SetPort(&port);
    here("SetPort port");
    SetPort(&other);
    here("SetPort other");
    SetPort(0);
    here("SetPort nil");
    SetPort(&port);

    line("# InitPort");
    MoveTo(9, 9); PenSize(5, 5); TextFont(3); TextSize(12); SetOrigin(7, 7);
    InitPort(&port);
    dump("InitPort after changes", &port);
    here("after InitPort");

    line("# Closing");
    SetPort(&other);
    ClosePort(&port);
    here("ClosePort of a port that is not current");
    ClosePort(&other);
    here("ClosePort of the current port");
    line("done");
    return 0;
}
