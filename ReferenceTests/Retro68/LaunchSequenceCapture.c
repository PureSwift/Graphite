/*
 * Captures what BBEdit Lite 6.1 gets when it shows its untitled window as it
 * starts: the event calls it makes before it, with their masks and sleep, then
 * the window made invisible, sent behind nil, unhilited, shown with ShowHide,
 * and GetNextEvent(activMask) straight after. It has the same SIZE flags as
 * ActivateEventCapture.
 *
 * It writes "LaunchSequence.txt" in its own folder, and refuses to run if that
 * is already there. Lines are as FirstWindowCapture's.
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

int main(void)
{
    static const unsigned char file[] = { 18, 'L','a','u','n','c','h','S','e','q','u','e','n','c','e','.','t','x','t' };
    short ref;
    EventRecord event;
    EventRecord launch;
    long until;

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

    OSEventAvail(everyEvent, &event);
    OSEventAvail(keyDownMask | autoKeyMask, &event);
    if (WaitNextEvent((short)0xFFC1, &launch, 15, 0)) { line("WaitNextEvent before the window:"); report(&launch); }
    else line("WaitNextEvent before the window: nothing");
    OSEventAvail(everyEvent, &event);
    OSEventAvail(keyDownMask | autoKeyMask, &event);
    /* BBEdit takes a while here, reading resources, without giving up time. */
    until = TickCount() + 60;
    while (TickCount() < until) {}

    a = make(20, false);
    SendBehind(a, 0);
    HiliteWindow(a, false);
    ShowHide(a, true);
    state("ShowHide A true");
    if (GetNextEvent(activMask, &event)) report(&event);
    else line("  GetNextEvent(activMask): nothing");
    state("GetNextEvent activMask");
    step("event loop");
    step("later");

    line("done");
    FSClose(out);
    FlushVol(0, 0);
    return 0;
}
