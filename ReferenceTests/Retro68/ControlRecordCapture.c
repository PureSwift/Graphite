/*
 * Captures what a scroll bar's control record holds, and how the Control
 * Manager calls change it, writing "ControlRecord.txt" next to itself. It
 * refuses to run if that file is already there. The file is flushed after
 * every line, so a call that crashes leaves the lines before it.
 *
 * It opens a window of its own, makes scroll bars in it and disposes of
 * them. Programs read the record themselves, and BBEdit Lite 6.1 makes its
 * window's scroll bars invisible, with empty rectangles, and places them
 * later. Addresses are reported only as nil, set or which of the probe's
 * controls and windows they are.
 */
#include <Quickdraw.h>
#include <MacMemory.h>
#include <Windows.h>
#include <Files.h>
#include <Fonts.h>
#include <Menus.h>
#include <TextEdit.h>
#include <Dialogs.h>
#include <stddef.h>
#include <stdio.h>
#include <string.h>

static short out;
static WindowPtr window;
static ControlHandle first, second;

static void line(const char *text)
{
    long count = strlen(text);
    FSWrite(out, &count, text);
    count = 1;
    FSWrite(out, &count, "\r");
    FlushVol(0, 0);
}

static void number(const char *label, long value)
{
    char text[200];
    sprintf(text, "%s -> %ld", label, value);
    line(text);
}

static const char *which(ControlHandle c)
{
    if (!c) return "nil";
    if (c == first) return "first";
    if (c == second) return "second";
    return "another";
}

static void dump(const char *label, ControlHandle control)
{
    static char text[600];
    ControlPtr c = *control;
    unsigned long proc = (unsigned long)c->contrlDefProc;

    sprintf(text, "%s -> nextControl %s owner %s rect (%d,%d,%d,%d) vis %d hilite %d value %d min %d max %d",
        label, which(c->nextControl), c->contrlOwner == window ? "window" : c->contrlOwner ? "another" : "nil",
        c->contrlRect.top, c->contrlRect.left, c->contrlRect.bottom, c->contrlRect.right,
        (int)c->contrlVis, (int)c->contrlHilite, c->contrlValue, c->contrlMin, c->contrlMax);
    sprintf(text + strlen(text), " defProc %s defProcHighByte %ld data %s action %s rfCon %ld title \"%.*s\"",
        proc ? "set" : "nil", (long)(proc >> 24), c->contrlData ? "set" : "nil",
        c->contrlAction ? "set" : "nil", (long)c->contrlRfCon, c->contrlTitle[0], c->contrlTitle + 1);
    sprintf(text + strlen(text), " handleSize %ld", (long)GetHandleSize((Handle)control));
    line(text);

    sprintf(text, "%s list -> %s", label, which((ControlHandle)((WindowPeek)window)->controlList));
    line(text);
}

static void layout(void)
{
    char text[200];
    number("sizeof(ControlRecord)", sizeof(ControlRecord));
#define AT(field) sprintf(text, "offset " #field " -> %d", (int)offsetof(ControlRecord, field)); line(text)
    AT(nextControl); AT(contrlOwner); AT(contrlRect); AT(contrlVis); AT(contrlHilite); AT(contrlValue);
    AT(contrlMin); AT(contrlMax); AT(contrlDefProc); AT(contrlData); AT(contrlAction); AT(contrlRfCon);
    AT(contrlTitle);
}

/* The part TestControl finds at points down the middle of a vertical bar, as runs. */
static void parts(const char *label, ControlHandle control)
{
    static char text[600];
    Rect r = (**control).contrlRect;
    Point p;
    short v, from, found, last = -1;

    sprintf(text, "%s parts ->", label);
    p.h = (r.left + r.right) / 2;
    from = r.top;
    for (v = r.top; v <= r.bottom; ++v) {
        p.v = v;
        found = v < r.bottom ? TestControl(control, p) : -2;
        if (v == r.top) last = found;
        if (found != last) {
            sprintf(text + strlen(text), " %d..%d:%d", from, v - 1, last);
            from = v;
            last = found;
        }
    }
    line(text);
}

int main(void)
{
    static const unsigned char name[] = { 17, 'C','o','n','t','r','o','l','R','e','c','o','r','d','.','t','x','t' };
    Rect bounds = { 60, 40, 360, 440 }, empty = { 0, 0, 0, 0 }, vertical = { 10, 20, 210, 36 };
    char text[200];

    if (Create(name, 0, 'Grph', 'TEXT') != noErr) return 1;
    if (FSOpen(name, 0, &out) != noErr) return 2;

    InitGraf(&qd.thePort);
    InitFonts();
    InitWindows();
    InitMenus();
    TEInit();
    InitDialogs(0);
    InitCursor();

    line("# Layout");
    layout();

    window = NewWindow(0, &bounds, "\pProbe", true, documentProc, (WindowPtr)-1L, true, 0);
    SetPort(window);

    line("# An invisible scroll bar with an empty rectangle, as BBEdit makes it");
    first = NewControl(window, &empty, "\p", false, 0, 0, 0, scrollBarProc, 0);
    dump("NewControl invisible", first);
    number("GetControlVariant", GetControlVariant(first));

    line("# A second, visible");
    second = NewControl(window, &vertical, "\pTitle", true, 5, 0, 10, scrollBarProc, 1234);
    dump("NewControl second", second);
    dump("first after second", first);

    line("# Showing and hiding");
    ShowControl(first);
    dump("ShowControl", first);
    HideControl(first);
    dump("HideControl", first);

    line("# Highlighting");
    HiliteControl(second, 254);
    dump("HiliteControl 254", second);
    parts("hilite 254", second);
    HiliteControl(second, 255);
    dump("HiliteControl 255", second);
    parts("hilite 255", second);
    HiliteControl(second, 1);
    dump("HiliteControl 1", second);
    HiliteControl(second, 0);
    dump("HiliteControl 0", second);
    parts("value 5 of 0..10", second);

    line("# Values and ranges");
    SetControlMaximum(second, 100);
    dump("SetControlMaximum 100", second);
    SetControlValue(second, 50);
    dump("SetControlValue 50", second);
    number("GetControlValue", GetControlValue(second));
    parts("value 50 of 0..100", second);
    SetControlValue(second, 200);
    dump("SetControlValue 200", second);
    parts("value 100 of 0..100", second);
    SetControlValue(second, -5);
    dump("SetControlValue -5", second);
    parts("value 0 of 0..100", second);
    SetControlValue(second, 20);
    SetControlMinimum(second, 30);
    dump("SetControlMinimum 30 above the value", second);
    number("GetControlMinimum", GetControlMinimum(second));
    SetControlMaximum(second, 25);
    dump("SetControlMaximum 25 below the minimum", second);
    number("GetControlMaximum", GetControlMaximum(second));
    parts("maximum below minimum", second);
    SetControlMaximum(second, 30);
    dump("SetControlMaximum 30 at the minimum", second);
    parts("maximum at minimum", second);
    SetControlMinimum(second, 0);
    dump("SetControlMinimum 0", second);

    line("# Moving, sizing and the rest");
    MoveControl(first, 50, 60);
    dump("MoveControl 50,60 invisible", first);
    SizeControl(first, 16, 120);
    dump("SizeControl 16,120 invisible", first);
    SetControlReference(first, 0x12345678);
    number("GetControlReference", GetControlReference(first));
    SetControlTitle(first, "\pA much longer control title");
    dump("SetControlTitle", first);

    line("# Disposing");
    DisposeControl(second);
    second = 0;
    dump("after DisposeControl second", first);
    DisposeControl(first);
    first = 0;
    sprintf(text, "list after DisposeControl first -> %s", ((WindowPeek)window)->controlList ? "set" : "nil");
    line(text);

    DisposeWindow(window);
    line("done");
    FSClose(out);
    FlushVol(0, 0);
    return 0;
}
