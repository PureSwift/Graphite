/*
 * Captures which Window Manager calls bring activate, update and OS events, in
 * what order, and what each call leaves the windows' hilited fields. It has the
 * SIZE flags of BBEdit Lite 6.1, and starts with the calls BBEdit makes to show
 * its first window.
 *
 * It writes "ActivateEvents.txt" in its own folder, and refuses to run if that
 * is already there. Each step is a line naming the calls, with the front window
 * and each window's hilited as they were straight after them, then a line for
 * each event that GetNextEvent returned in the half second after.
 */
#include <Quickdraw.h>
#include <MacMemory.h>
#include <Windows.h>
#include <Files.h>
#include <Fonts.h>
#include <Menus.h>
#include <TextEdit.h>
#include <Dialogs.h>
#include <Events.h>
#include <stdio.h>
#include <string.h>

static short out;
static WindowPtr a, b;

static void line(const char *text)
{
    long count = strlen(text);
    FSWrite(out, &count, text);
    count = 1;
    FSWrite(out, &count, "\r");
    FlushVol(0, 0);
}

static const char *name(long window)
{
    if (window == 0) return "none";
    if (window == (long)a) return "A";
    if (window == (long)b) return "B";
    return "other";
}

static void state(const char *step)
{
    char text[200];
    sprintf(text, "%s: front %s, A %d, B %d", step, name((long)FrontWindow()),
        a ? ((WindowPeek)a)->hilited != 0 : -1, b ? ((WindowPeek)b)->hilited != 0 : -1);
    line(text);
}

static void report(const EventRecord *event)
{
    char text[200];
    switch (event->what) {
    case activateEvt:
        sprintf(text, "  activate %s %s", name(event->message), event->modifiers & activeFlag ? "on" : "off");
        break;
    case updateEvt:
        sprintf(text, "  update %s", name(event->message));
        BeginUpdate((WindowPtr)event->message);
        EndUpdate((WindowPtr)event->message);
        break;
    case osEvt:
        sprintf(text, "  os %08lx", (unsigned long)event->message);
        break;
    case kHighLevelEvent:
        sprintf(text, "  high level");
        break;
    default:
        sprintf(text, "  what %d", event->what);
    }
    line(text);
}

static void drain(void)
{
    EventRecord event;
    long until = TickCount() + 30;
    while (TickCount() < until) {
        SystemTask();
        if (GetNextEvent(everyEvent, &event) && event.what != nullEvent)
            report(&event);
    }
}

static void step(const char *what)
{
    state(what);
    drain();
}

static WindowPtr make(short left, Boolean visible)
{
    Rect bounds;
    SetRect(&bounds, left, 80, left + 200, 220);
    return NewWindow(0, &bounds, "\pwindow", visible, 8 /* zoomDocProc */, (WindowPtr)-1L, true, 0);
}

int main(void)
{
    static const unsigned char file[] = { 18, 'A','c','t','i','v','a','t','e','E','v','e','n','t','s','.','t','x','t' };
    short ref;
    EventRecord event;
    char text[200];

    if (FSOpen(file, 0, &ref) == noErr) { FSClose(ref); return 1; }
    if (Create(file, 0, 'Grph', 'TEXT') != noErr) return 2;
    if (FSOpen(file, 0, &out) != noErr) return 3;

    InitGraf(&qd.thePort);
    InitFonts();
    InitWindows();
    InitMenus();
    TEInit();
    InitDialogs(0);
    InitCursor();

    /* As BBEdit shows its untitled window, before it has asked for any event. */
    a = make(20, false);
    state("NewWindow A invisible");
    SendBehind(a, 0);
    state("SendBehind A nil");
    HiliteWindow(a, false);
    state("HiliteWindow A false");
    ShowHide(a, true);
    step("ShowHide A true");
    step("nothing more");

    b = make(260, false);
    step("NewWindow B invisible in front");
    ShowWindow(b);
    step("ShowWindow B");
    SelectWindow(a);
    step("SelectWindow A");
    SelectWindow(a);
    step("SelectWindow A again");
    HiliteWindow(a, false);
    step("HiliteWindow A false");
    HiliteWindow(a, true);
    step("HiliteWindow A true");
    HideWindow(a);
    step("HideWindow A, in front");
    ShowWindow(a);
    step("ShowWindow A");
    ShowHide(a, false);
    step("ShowHide A false");
    ShowHide(a, true);
    step("ShowHide A true");
    SendBehind(a, 0);
    step("SendBehind A nil");
    BringToFront(a);
    step("BringToFront A");
    SelectWindow(b);
    SelectWindow(a);
    step("SelectWindow B, SelectWindow A");

    /* What a mask without activMask leaves. */
    SelectWindow(b);
    state("SelectWindow B");
    if (GetNextEvent(updateMask, &event)) report(&event);
    line("  (after GetNextEvent updateMask)");
    drain();

    DisposeWindow(b);
    b = 0;
    step("DisposeWindow B, in front");
    DisposeWindow(a);
    a = 0;
    step("DisposeWindow A, the last");

    a = make(20, true);
    step("NewWindow A visible, alone");
    DisposeWindow(a);
    a = make(20, false);
    drain();
    ShowWindow(a);
    step("ShowWindow A, alone");
    HideWindow(a);
    step("HideWindow A, alone");
    SelectWindow(a);
    step("SelectWindow A, hidden");
    ShowHide(a, true);
    step("ShowHide A true, alone");
    SelectWindow(a);
    step("SelectWindow A, in front already");
    DisposeWindow(a);
    a = 0;
    drain();

    sprintf(text, "done");
    line(text);
    FSClose(out);
    FlushVol(0, 0);
    return 0;
}
