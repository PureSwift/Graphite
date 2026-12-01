/*
 * Captures how the Event Manager hands Apple events to a program as
 * high-level events, writing "HighLevelEvents.txt" next to itself. It
 * refuses to run if that file is already there. Its SIZE resource
 * (HighLevelEventCapture.r) makes it aware of high-level events.
 *
 * It records:
 * - the events it gets as it starts, with how AEProcessAppleEvent takes
 *   the launch event, and the EventRecord's message and `where`;
 * - whether FlushEvents removes a queued high-level event, or stops at one;
 * - the order GetNextEvent gives queued low- and high-level events in;
 * - which event AEProcessAppleEvent delivers after two were retrieved, and
 *   what it returns for records it can't deliver.
 *
 * Events to itself are sent to its own process serial number, not
 * kCurrentProcess, so that they go through its event queue; every line
 * says whether they did.
 */
#include <Quickdraw.h>
#include <Fonts.h>
#include <Windows.h>
#include <Menus.h>
#include <TextEdit.h>
#include <Dialogs.h>
#include <Events.h>
#include <Files.h>
#include <Processes.h>
#include <AppleEvents.h>
#include <stdio.h>
#include <string.h>

static short out;
static ProcessSerialNumber self;

static void line(const char *text)
{
    long count = strlen(text);
    FSWrite(out, &count, text);
    count = 1;
    FSWrite(out, &count, "\r");
}

static void code(char *to, unsigned long value)
{
    int i;
    for (i = 0; i < 4; ++i) {
        unsigned char c = (unsigned char)(value >> (24 - 8 * i));
        to[i] = (c >= 32 && c < 127) ? (char)c : '.';
    }
    to[4] = 0;
}

static void describe(const char *label, Boolean found, const EventRecord *e)
{
    char text[200], message[5];
    code(message, (unsigned long)e->message);
    snprintf(text, sizeof text, "%s: found=%d what=%d message=%08lX '%s' where.v=%04X where.h=%04X",
             label, found, e->what, (unsigned long)e->message, message,
             (unsigned short)e->where.v, (unsigned short)e->where.h);
    line(text);
}

static pascal OSErr handler(const AppleEvent *event, AppleEvent *reply, long refcon)
{
    char text[120], classText[5], idText[5];
    DescType type;
    Size size;
    long number = 0;
    OSType eventClass = 0, eventID = 0;
    AEGetAttributePtr((AppleEvent *)event, keyEventClassAttr, typeType, &type, (Ptr)&eventClass, 4, &size);
    AEGetAttributePtr((AppleEvent *)event, keyEventIDAttr, typeType, &type, (Ptr)&eventID, 4, &size);
    AEGetParamPtr((AppleEvent *)event, 'num ', 'long', &type, (Ptr)&number, 4, &size);
    code(classText, eventClass);
    code(idText, eventID);
    snprintf(text, sizeof text, "  handler: '%s' '%s' num=%ld", classText, idText, number);
    line(text);
    return noErr;
}

/* Sends 'Grph' 'test' with a number to its own PSN, without waiting. */
static void sendNumbered(long number)
{
    AEAddressDesc target;
    AppleEvent event, reply;
    char text[80];
    OSErr error;
    AECreateDesc(typeProcessSerialNumber, &self, sizeof self, &target);
    AECreateAppleEvent('Grph', 'test', &target, kAutoGenerateReturnID, kAnyTransactionID, &event);
    AEPutParamPtr(&event, 'num ', 'long', &number, 4);
    reply.descriptorType = typeNull;
    reply.dataHandle = 0;
    error = AESend(&event, &reply, kAENoReply, kAENormalPriority, kAEDefaultTimeout, 0, 0);
    snprintf(text, sizeof text, "send num=%ld: %d", number, error);
    line(text);
    AEDisposeDesc(&event);
    AEDisposeDesc(&target);
}

static void process(const char *label, EventRecord *e)
{
    char text[80];
    OSErr error = AEProcessAppleEvent(e);
    snprintf(text, sizeof text, "%s: AEProcessAppleEvent %d", label, error);
    line(text);
}

int main(void)
{
    static const unsigned char name[] = { 19, 'H','i','g','h','L','e','v','e','l','E','v','e','n','t','s','.','t','x','t' };
    EventRecord e, first = { 0 }, second = { 0 };
    Boolean found;
    int i, nulls = 0;
    char text[80];

    InitGraf(&qd.thePort);
    InitFonts();
    InitWindows();
    InitMenus();
    TEInit();
    InitDialogs(0);
    InitCursor();

    if (Create(name, 0, 'Grph', 'TEXT') != noErr) return 1;
    if (FSOpen(name, 0, &out) != noErr) return 2;
    GetCurrentProcess(&self);
    AEInstallEventHandler(kCoreEventClass, typeWildCard, NewAEEventHandlerUPP(handler), 0, false);
    AEInstallEventHandler('Grph', typeWildCard, NewAEEventHandlerUPP(handler), 0, false);

    line("# Launch");
    for (i = 0; i < 200 && nulls < 20; ++i) {
        found = WaitNextEvent(everyEvent, &e, 1, 0);
        if (!found || e.what == nullEvent) { ++nulls; continue; }
        describe("launch event", found, &e);
        if (e.what == kHighLevelEvent) process("launch", &e);
    }

    line("# FlushEvents");
    sendNumbered(1);
    PostEvent(app1Evt, 11);
    found = EventAvail(highLevelEventMask, &e);
    describe("queued high-level", found, &e);
    FlushEvents(everyEvent, 0);
    found = EventAvail(highLevelEventMask, &e);
    describe("high-level after FlushEvents(everyEvent, 0)", found, &e);
    found = EventAvail(app1Mask, &e);
    describe("app1 after FlushEvents(everyEvent, 0)", found, &e);

    line("# Order");
    sendNumbered(2);
    PostEvent(app1Evt, 12);
    for (i = 1; i <= 3; ++i) {
        found = GetNextEvent(everyEvent, &e);
        snprintf(text, sizeof text, "GetNextEvent %d", i);
        describe(text, found, &e);
        if (e.what == kHighLevelEvent) {
            if (first.what != kHighLevelEvent) first = e; else second = e;
        }
    }

    line("# Processing");
    process("last retrieved", &second);
    process("first retrieved, after", &first);
    found = EventAvail(highLevelEventMask, &e);
    describe("high-level left", found, &e);
    e.what = app1Evt;
    process("an app1 record", &e);
    e = second;
    process("the last again", &e);

    line("# FlushEvents stop mask");
    PostEvent(app1Evt, 21);
    sendNumbered(3);
    PostEvent(app1Evt, 22);
    FlushEvents(app1Mask, highLevelEventMask);
    for (i = 1; i <= 3; ++i) {
        found = GetNextEvent(everyEvent, &e);
        snprintf(text, sizeof text, "after FlushEvents(app1Mask, highLevelEventMask) %d", i);
        describe(text, found, &e);
        if (found && e.what == kHighLevelEvent) process("  it", &e);
    }

    FSClose(out);
    return 0;
}
