/*
 * Captures how the first window of a program that has already been through its
 * event loop becomes the active one, shown as BBEdit Lite 6.1 shows its own:
 * made invisible, sent behind nil, unhilited and shown with ShowHide. It has the
 * same SIZE flags as ActivateEventCapture.
 *
 * It writes "FirstWindow.txt" in its own folder, and refuses to run if that is
 * already there. Lines are as ActivateEventCapture's; a "later" line is the
 * state half a second further on, with no Window Manager call in between.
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
        if (WaitNextEvent(everyEvent, &event, 1, 0) && event.what != nullEvent)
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

static void bbedit(const char *what)
{
    a = make(20, false);
    SendBehind(a, 0);
    HiliteWindow(a, false);
    ShowHide(a, true);
    step(what);
    step("later");
}

int main(void)
{
    static const unsigned char file[] = { 15, 'F','i','r','s','t','W','i','n','d','o','w','.','t','x','t' };
    short ref;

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

    step("events before any window");
    step("more events");

    bbedit("ShowHide A true");
    HiliteWindow(a, false);
    step("HiliteWindow A false, in front");
    step("later");
    SelectWindow(a);
    step("SelectWindow A, in front, not hilited");
    HiliteWindow(a, false);
    SelectWindow(a);
    step("HiliteWindow A false, SelectWindow A");
    DisposeWindow(a);
    a = 0;
    drain();

    bbedit("ShowHide A true again, after a window has gone");
    DisposeWindow(a);
    a = 0;
    drain();

    line("done");
    FSClose(out);
    FlushVol(0, 0);
    return 0;
}
