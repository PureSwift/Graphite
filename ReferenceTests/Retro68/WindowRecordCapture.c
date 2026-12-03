/*
 * Captures what a window's record holds, and how the Window Manager calls
 * change it, writing "WindowRecord.txt" next to itself. It refuses to run if
 * that file is already there. The file is flushed after every line, so a call
 * that crashes leaves the lines before it.
 *
 * It opens windows of its own on the screen and disposes of them. dump
 * prints the record's fields past the port, the port's rectangles, and each
 * region's size and box (regions of a window are in global coordinates,
 * but for visRgn and clipRgn). Addresses are reported only as nil, set or
 * which of the probe's windows they are.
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
static WindowRecord storage;
static WindowPtr first, second;

static void line(const char *text)
{
    long count = strlen(text);
    FSWrite(out, &count, text);
    count = 1;
    FSWrite(out, &count, "\r");
    FlushVol(0, 0);
}

static const char *which(const void *p)
{
    if (!p) return "nil";
    if (p == (const void *)first) return "first";
    if (p == (const void *)second) return "second";
    return "another";
}

static void region(char *text, const char *name, RgnHandle r)
{
    char *end = text + strlen(text);
    if (!r) sprintf(end, " %s nil", name);
    else sprintf(end, " %s size %d box (%d,%d,%d,%d)", name, (int)(*r)->rgnSize,
        (*r)->rgnBBox.top, (*r)->rgnBBox.left, (*r)->rgnBBox.bottom, (*r)->rgnBBox.right);
}

static void dump(const char *label, WindowPtr window)
{
    static char text[1200];
    WindowPeek w = (WindowPeek)window;
    GrafPtr p = (GrafPtr)window;
    GrafPtr current;
    GetPort(&current);

    sprintf(text, "%s ->", label);
    sprintf(text + strlen(text), " windowKind %d visible %d hilited %d goAwayFlag %d spareFlag %d variant %d",
        w->windowKind, (int)(unsigned char)w->visible, (int)(unsigned char)w->hilited,
        (int)(unsigned char)w->goAwayFlag, (int)(unsigned char)w->spareFlag, (int)GetWVariant(window));
    region(text, "strucRgn", w->strucRgn);
    region(text, "contRgn", w->contRgn);
    region(text, "updateRgn", w->updateRgn);
    sprintf(text + strlen(text), " windowDefProc %s dataHandle %s", w->windowDefProc ? "set" : "nil",
        w->dataHandle ? "set" : "nil");
    if (w->titleHandle) {
        unsigned char *title = *w->titleHandle;
        sprintf(text + strlen(text), " title \"%.*s\" titleHandleSize %ld", title[0], title + 1,
            (long)GetHandleSize((Handle)w->titleHandle));
    } else {
        strcat(text, " title nil");
    }
    sprintf(text + strlen(text), " titleWidth %d controlList %s nextWindow %s windowPic %s refCon %ld",
        w->titleWidth, w->controlList ? "set" : "nil", which(w->nextWindow), w->windowPic ? "set" : "nil",
        (long)w->refCon);
    line(text);

    sprintf(text, "%s port -> device %d rowBytes %d bounds (%d,%d,%d,%d) portRect (%d,%d,%d,%d)", label,
        p->device, p->portBits.rowBytes,
        p->portBits.bounds.top, p->portBits.bounds.left, p->portBits.bounds.bottom, p->portBits.bounds.right,
        p->portRect.top, p->portRect.left, p->portRect.bottom, p->portRect.right);
    region(text, "visRgn", p->visRgn);
    region(text, "clipRgn", p->clipRgn);
    sprintf(text + strlen(text), " txFont %d txSize %d pnSize (%d,%d) fgColor %ld bkColor %ld current %s",
        p->txFont, p->txSize, p->pnSize.v, p->pnSize.h, p->fgColor, p->bkColor, which(current));
    line(text);

    sprintf(text, "%s front -> %s", label, which(FrontWindow()));
    line(text);
}

static void layout(void)
{
    char text[600];
    sprintf(text, "sizeof(WindowRecord) -> %d", (int)sizeof(WindowRecord));
    line(text);
#define AT(field) sprintf(text, "offset " #field " -> %d", (int)offsetof(WindowRecord, field)); line(text)
    AT(windowKind); AT(visible); AT(hilited); AT(goAwayFlag); AT(spareFlag); AT(strucRgn); AT(contRgn);
    AT(updateRgn); AT(windowDefProc); AT(dataHandle); AT(titleHandle); AT(titleWidth); AT(controlList);
    AT(nextWindow); AT(windowPic); AT(refCon);
}

int main(void)
{
    static const unsigned char name[] = { 16, 'W','i','n','d','o','w','R','e','c','o','r','d','.','t','x','t' };
    static const short procs[] = { 0, 1, 2, 3, 4, 5, 8, 12, 16 };
    Rect bounds = { 60, 40, 160, 240 }, other = { 100, 100, 220, 300 }, dirty = { 5, 5, 20, 30 };
    GrafPtr screen;
    WindowPtr w;
    char text[200];
    int i;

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
    sprintf(text, "FrontWindow before any of ours -> %s", FrontWindow() ? "set" : "nil");
    line(text);
    GetPort(&screen);

    line("# A new invisible window, in storage given");
    first = NewWindow(&storage, &bounds, "\pProbe", false, documentProc, (WindowPtr)-1L, true, 1234);
    sprintf(text, "NewWindow with storage -> returned %s", first == (WindowPtr)&storage ? "the storage" : "other");
    line(text);
    dump("NewWindow invisible", first);

    ShowWindow(first);
    dump("ShowWindow", first);

    line("# A second window, visible, in front");
    second = NewWindow(0, &other, "\pSecond window", true, noGrowDocProc, (WindowPtr)-1L, false, -1);
    dump("NewWindow second", second);
    dump("first after second", first);

    SelectWindow(first);
    dump("SelectWindow first", first);
    dump("second after SelectWindow first", second);

    SendBehind(first, second);
    dump("SendBehind first behind second", first);

    HiliteWindow(first, true);
    dump("HiliteWindow first true", first);
    HiliteWindow(first, false);

    line("# Port, title, refCon");
    SetPort(first);
    SetWTitle(first, "\pA much longer window title");
    dump("SetWTitle", first);
    SetWTitle(first, "\p");
    dump("SetWTitle empty", first);
    SetWRefCon(first, 0x12345678);
    sprintf(text, "GetWRefCon -> %lx", (unsigned long)GetWRefCon(first));
    line(text);

    line("# Moving and sizing");
    SelectWindow(first);
    MoveWindow(first, 20, 50, false);
    dump("MoveWindow 20,50", first);
    SizeWindow(first, 150, 80, true);
    dump("SizeWindow 150,80", first);

    line("# Updates");
    SetPort(first);
    ValidRect(&first->portRect);
    dump("ValidRect all", first);
    InvalRect(&dirty);
    dump("InvalRect 5,5,20,30", first);
    SetPort(screen);
    BeginUpdate(first);
    dump("BeginUpdate", first);
    EndUpdate(first);
    dump("EndUpdate", first);

    line("# Hiding, closing");
    HideWindow(first);
    dump("HideWindow", first);
    ShowHide(first, true);
    dump("ShowHide true", first);
    CloseWindow(first);
    sprintf(text, "FrontWindow after CloseWindow first -> %s", which(FrontWindow()));
    line(text);
    DisposeWindow(second);
    sprintf(text, "FrontWindow after DisposeWindow second -> %s", FrontWindow() ? "set" : "nil");
    line(text);
    first = second = 0;
    SetPort(screen);

    line("# Window definitions: regions for the same bounds");
    for (i = 0; i < (int)(sizeof procs / sizeof procs[0]); i++) {
        w = NewWindow(0, &bounds, "\pProbe", true, procs[i], (WindowPtr)-1L, true, 0);
        if (!w) {
            sprintf(text, "procID %d -> nil", procs[i]);
            line(text);
            continue;
        }
        first = w;
        sprintf(text, "procID %d", procs[i]);
        dump(text, w);
        DisposeWindow(w);
        first = 0;
    }
    line("done");
    return 0;
}
