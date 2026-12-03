/*
 * Captures what TrackGoAway, DragWindow and MenuSelect do with a press and
 * release of the mouse, writing "Tracking.txt" next to itself. It refuses to
 * run if that file is already there. The file is flushed after every line.
 *
 * It needs a person (or a driver) at the mouse. The front window's title says
 * what to do next; every press is recorded with where it was released, so the
 * pointer need not be placed exactly. A key press ends the probe early.
 *
 *   1  press the close box, release inside it
 *   2  press the close box, release well outside it
 *   3  drag the title bar a short way, staying inside the limit
 *   4  drag the title bar far below and right of the limit
 *   5  drag the title bar to just past the limit's right edge
 *   6  click the title bar without moving
 *   7  drag the other (rear) window's title bar a short way
 *   8  press File, release on New
 *   9  press File, release on the dimmed Close
 *  10  press File, release outside every menu
 *  11  press Edit, release on Copy
 *  12  click File without dragging, then click elsewhere
 *
 * The drag limit is (60,60,400,500), as top, left, bottom, right.
 */
#include <Quickdraw.h>
#include <MacMemory.h>
#include <Windows.h>
#include <Events.h>
#include <Menus.h>
#include <Files.h>
#include <Fonts.h>
#include <TextEdit.h>
#include <Dialogs.h>
#include <stdio.h>
#include <string.h>

enum { kSteps = 12 };

static short out;
static WindowPtr window, rear;
static MenuHandle fileMenu, editMenu;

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
    if (p == (const void *)window) return "window";
    if (p == (const void *)rear) return "rear";
    return "another";
}

static Point mouse(void)
{
    Point p;
    GrafPtr saved, screen;
    GetPort(&saved);
    GetWMgrPort(&screen);
    SetPort(screen);
    GetMouse(&p);
    LocalToGlobal(&p);
    SetPort(saved);
    return p;
}

static void place(char *text, const char *name, WindowPtr w)
{
    Rect r = (**((WindowPeek)w)->contRgn).rgnBBox;
    sprintf(text + strlen(text), " %s content (%d,%d,%d,%d) visible %d hilited %d", name,
        r.top, r.left, r.bottom, r.right, (int)(unsigned char)((WindowPeek)w)->visible,
        (int)(unsigned char)((WindowPeek)w)->hilited);
}

static void state(const char *label)
{
    char text[400];
    sprintf(text, "%s ->", label);
    place(text, "window", window);
    place(text, "rear", rear);
    sprintf(text + strlen(text), " front %s", which(FrontWindow()));
    line(text);
}

static void reset(int step)
{
    static const char *names[] = {
        "1 close box, release inside", "2 close box, release outside", "3 drag a little",
        "4 drag far down right", "5 drag just past right limit", "6 click title", "7 drag rear window",
        "8 File > New", "9 File > Close (dimmed)", "10 File, release outside", "11 Edit > Copy",
        "12 click File, click away"
    };
    Str255 title;
    size_t n;
    EventRecord ignored;

    ShowWindow(window);
    MoveWindow(window, 200, 150, false);
    MoveWindow(rear, 120, 300, false);
    SelectWindow(window);
    n = strlen(names[step]);
    title[0] = (unsigned char)n;
    memcpy(title + 1, names[step], n);
    SetWTitle(window, title);
    while (GetNextEvent(updateMask | activMask, &ignored))
        if (ignored.what == updateEvt) {
            BeginUpdate((WindowPtr)ignored.message);
            EndUpdate((WindowPtr)ignored.message);
        }
    FlushEvents(everyEvent, 0);
}

static void layout(void)
{
    /* The menu list: the last entry's offset, the bar's right edge and the
       definition, then each menu's handle and left edge. */
    Handle list = *(Handle *)0x0A1C;
    char text[300];
    short last = *(short *)*list, offset;
    EventRecord ignored;

    sprintf(text, "screen (%d,%d,%d,%d) menuBarHeight %d lastRight %d", qd.screenBits.bounds.top,
        qd.screenBits.bounds.left, qd.screenBits.bounds.bottom, qd.screenBits.bounds.right,
        (int)GetMBarHeight(), (int)*(short *)(*list + 2));
    line(text);
    for (offset = 6; offset <= last; offset += 6) {
        MenuHandle m = *(MenuHandle *)(*list + offset);
        short left = *(short *)(*list + offset + 4);
        CalcMenuSize(m);
        sprintf(text, "menu %d left %d width %d height %d items %d", (**m).menuID, left, (**m).menuWidth,
            (**m).menuHeight, (int)CountMItems(m));
        line(text);
    }
    (void)ignored;
}

int main(void)
{
    static const unsigned char name[] = { 12, 'T','r','a','c','k','i','n','g','.','t','x','t' };
    Rect front = { 150, 200, 270, 440 }, back = { 300, 120, 400, 360 }, limit = { 60, 60, 400, 500 };
    EventRecord event;
    char text[400];
    int step = 0;

    if (Create(name, 0, 'Grph', 'TEXT') != noErr) return 1;
    if (FSOpen(name, 0, &out) != noErr) return 2;

    InitGraf(&qd.thePort);
    InitFonts();
    InitWindows();
    InitMenus();
    TEInit();
    InitDialogs(0);
    InitCursor();

    fileMenu = NewMenu(129, "\pFile");
    AppendMenu(fileMenu, "\pNew/N;Open\311;(-;(Close;Quit/Q");
    InsertMenu(fileMenu, 0);
    editMenu = NewMenu(130, "\pEdit");
    AppendMenu(editMenu, "\pCut;Copy");
    InsertMenu(editMenu, 0);
    DrawMenuBar();

    rear = NewWindow(0, &back, "\prear", true, noGrowDocProc, (WindowPtr)-1L, true, 0);
    window = NewWindow(0, &front, "\pwindow", true, noGrowDocProc, (WindowPtr)-1L, true, 0);

    line("# Layout");
    layout();
    reset(0);

    while (step < kSteps) {
        WindowPtr hit = 0;
        short part;
        Point end;

        if (!WaitNextEvent(everyEvent, &event, 10, 0)) continue;
        if (event.what == keyDown) break;
        if (event.what == updateEvt) {
            BeginUpdate((WindowPtr)event.message);
            EndUpdate((WindowPtr)event.message);
        }
        if (event.what != mouseDown) continue;

        part = FindWindow(event.where, &hit);
        sprintf(text, "# step %d: press (%d,%d) FindWindow %d %s", step + 1, event.where.v, event.where.h,
            part, which(hit));
        line(text);
        /* A press somewhere the step doesn't ask for is not counted. */
        if (step < 2 ? part != inGoAway : step < 7 ? part != inDrag : part != inMenuBar) continue;

        state("before");
        if (part == inGoAway) {
            Boolean result = TrackGoAway(hit, event.where);
            end = mouse();
            sprintf(text, "TrackGoAway -> %d released (%d,%d)", (int)(result != 0), end.v, end.h);
        } else if (part == inDrag) {
            DragWindow(hit, event.where, &limit);
            end = mouse();
            sprintf(text, "DragWindow %s released (%d,%d)", which(hit), end.v, end.h);
        } else {
            long choice = MenuSelect(event.where);
            end = mouse();
            sprintf(text, "MenuSelect -> menu %d item %d released (%d,%d) TheMenu %d",
                (int)(short)(choice >> 16), (int)(short)choice, end.v, end.h, (int)*(short *)0x0A26);
            line(text);
            sprintf(text, "MenuChoice -> %ld,%ld", MenuChoice() >> 16, MenuChoice() & 0xFFFF);
            HiliteMenu(0);
        }
        line(text);
        sprintf(text, "mouseUp left in queue %d", (int)(EventAvail(mUpMask, &event) != 0));
        line(text);
        state("after");

        if (++step < kSteps) reset(step);
    }

    line("done");
    FSClose(out);
    FlushVol(0, 0);
    return 0;
}
