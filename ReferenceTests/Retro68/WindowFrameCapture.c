/*
 * Captures, pixel for pixel, a zoomable document window and its scroll bars:
 * the window BBEdit Lite 6.1 opens (procID 8 with a close box). It draws on
 * the main screen, which must be 32 bits deep, and reads the screen back.
 *
 * It writes "WindowFrame.txt" in its own folder, and refuses to run if that
 * is already there. Each picture is a line naming it with the window's content
 * and structure boxes, then one line of hex per row of pixels, a set bit
 * black, from two pixels outside the structure.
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
#include <Gestalt.h>
#include <stdio.h>
#include <string.h>

static short out;
static GDHandle screen;

static void line(const char *text)
{
    long count = strlen(text);
    FSWrite(out, &count, text);
    count = 1;
    FSWrite(out, &count, "\r");
    FlushVol(0, 0);
}

static void settle(void)
{
    EventRecord event;
    long until = TickCount() + 30;
    while (TickCount() < until)
        if (WaitNextEvent(everyEvent, &event, 5, 0) && event.what == updateEvt) {
            BeginUpdate((WindowPtr)event.message);
            EndUpdate((WindowPtr)event.message);
        }
}

/* One row of text per row of pixels: runs of "count*rrggbb". */
static void picture(const char *label, WindowPtr window)
{
    static char text[4000];
    WindowPeek peek = (WindowPeek)window;
    Rect structure = (**peek->strucRgn).rgnBBox, content = (**peek->contRgn).rgnBBox;
    Rect area = structure;
    PixMapPtr map = *(**screen).gdPMap;
    long rowBytes = map->rowBytes & 0x3FFF;
    short x, y;

    InsetRect(&area, -2, -2);
    sprintf(text, "%s: structure (%d,%d,%d,%d) content (%d,%d,%d,%d) size %d %d", label,
        structure.top, structure.left, structure.bottom, structure.right,
        content.top, content.left, content.bottom, content.right,
        area.right - area.left, area.bottom - area.top);
    line(text);

    for (y = area.top; y < area.bottom; ++y) {
        const unsigned long *row = (const unsigned long *)
            (map->baseAddr + (y - map->bounds.top) * rowBytes) - map->bounds.left;
        unsigned long run = 0, value = 0;
        int used = 0;
        for (x = area.left; x <= area.right; ++x) {
            unsigned long pixel = x < area.right ? row[x] & 0xFFFFFF : 0xFF000000;
            if (run && pixel != value) {
                if (used < sizeof text - 20) used += sprintf(text + used, "%lu*%06lx ", run, value);
                run = 0;
            }
            value = pixel;
            ++run;
        }
        text[used] = 0;
        line(text);
    }
}

static void make(const char *name, short height, short width, ConstStr255Param title)
{
    Rect bounds, vertical, horizontal;
    WindowPtr window;
    ControlHandle down, across;
    char label[100];

    SetRect(&bounds, 100, 80, 100 + width, 80 + height);
    window = NewWindow(0, &bounds, title, true, 8 /* zoomDocProc */, (WindowPtr)-1L, true, 0);
    SetPort(window);
    /* Where a document window keeps its scroll bars. */
    SetRect(&vertical, width - 15, -1, width + 1, height - 14);
    SetRect(&horizontal, -1, height - 15, width - 14, height + 1);
    down = NewControl(window, &vertical, "\p", true, 0, 0, 0, scrollBarProc, 0);
    across = NewControl(window, &horizontal, "\p", true, 0, 0, 0, scrollBarProc, 0);

#define SHOW(what) \
    do { DrawControls(window); DrawGrowIcon(window); settle(); \
         sprintf(label, "%s %s", name, what); picture(label, window); } while (0)

    HiliteControl(down, 254);
    HiliteControl(across, 254);
    SHOW("active, bars 254");

    HiliteControl(down, 0);
    HiliteControl(across, 0);
    SHOW("active, nothing to scroll");

    SetControlMaximum(down, 100);
    SetControlMaximum(across, 100);
    SHOW("active, at the start of 100");

    SetControlValue(down, 50);
    SetControlValue(across, 100);
    SHOW("active, down at 50 and across at 100");

    HiliteWindow(window, false);
    HiliteControl(down, 255);
    HiliteControl(across, 255);
    SHOW("inactive, bars 255");

    DisposeWindow(window);
    settle();
}

int main(void)
{
    static const unsigned char file[] = { 15, 'W','i','n','d','o','w','F','r','a','m','e','.','t','x','t' };
    short depth, ref;
    char text[100];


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

    screen = GetMainDevice();
    depth = (**(**screen).gdPMap).pixelSize;
    sprintf(text, "depth before -> %d", depth);
    line(text);
    if (depth == 32) {
        long qd = 0;
        Gestalt('qd  ', &qd);
        sprintf(text, "gestalt qd -> %lx", qd);
        line(text);
        HideCursor();
        settle();
        make("untitled 200x320", 200, 320, "\puntitled");
        make("empty title 120x240", 120, 240, "\p");
        ShowCursor();
    }

    line("done");
    FSClose(out);
    FlushVol(0, 0);
    return 0;
}
