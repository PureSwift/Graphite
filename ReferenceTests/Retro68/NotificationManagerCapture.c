/*
 * Captures the Notification Manager's rules for NMInstall and NMRemove,
 * writing "NotificationManager.txt" next to itself. It refuses to run if
 * that file is already there. Each line is a call and what it returned;
 * the file is flushed after every line. Every request installed is removed
 * before the program ends.
 *
 * It records how a record changes when it is installed (qType, qLink, the
 * private fields), installing a record twice, a record of the wrong qType,
 * removing a record that was removed or never installed, and the queue's
 * order. Pointers are recorded as nil or set.
 */
#include <Multiverse.h>
#include <Files.h>
#include <MacMemory.h>
#include <stdio.h>
#include <string.h>

/* nmType: the qType of a Notification Manager request. */
#define nmType 8

static short out;

static void line(const char *text)
{
    long count = strlen(text);
    FSWrite(out, &count, text);
    count = 1;
    FSWrite(out, &count, "\r");
    FlushVol(0, 0);
}

static const char *ptr(const void *p) { return p ? "set" : "nil"; }

static void show(const char *label, NMRec *r, NMRec *other)
{
    char text[300];
    sprintf(text, "%s: qLink %s%s qType %d nmFlags %04X nmPrivate %s nmReserved %d nmMark %d nmIcon %s nmSound %s nmStr %s nmResp %s nmRefCon %ld",
            label, ptr(r->qLink), (other && (void *)r->qLink == (void *)other) ? " (other)" : "",
            r->qType, (unsigned)(unsigned short)r->nmFlags, r->nmPrivate ? "set" : "zero", r->nmReserved, r->nmMark,
            ptr(r->nmIcon), ptr(r->nmSound), ptr(r->nmStr),
            r->nmResp == (ProcPtr)-1 ? "-1" : ptr((const void *)r->nmResp), r->nmRefCon);
    line(text);
}

static void fresh(NMRec *r)
{
    memset(r, 0, sizeof *r);
    r->qType = nmType;
}

static void call(const char *label, OSErr error)
{
    char text[120];
    sprintf(text, "%s -> %d", label, error);
    line(text);
}

int main(void)
{
    static NMRec a, b, c;
    short volume;
    Str255 message = "\pNM probe";
    OSErr error;

    if (FSOpen("\pNotificationManager.txt", 0, &volume) == noErr) {
        FSClose(volume);
        return 1;
    }
    if (Create("\pNotificationManager.txt", 0, 'Grph', 'TEXT') != noErr) return 1;
    if (FSOpen("\pNotificationManager.txt", 0, &out) != noErr) return 2;

    fresh(&a);
    fresh(&b);
    fresh(&c);
    {
        char text[80];
        sprintf(text, "nmType %d sizeof(NMRec) %ld", nmType, (long)sizeof(NMRec));
        line(text);
    }

    /* Install and look at the record. */
    a.nmRefCon = 77;
    show("A before install", &a, &b);
    call("NMInstall A", NMInstall(&a));
    show("A after install", &a, &b);
    call("NMInstall A again", NMInstall(&a));
    show("A after second install", &a, &b);

    /* A second record goes on the end of the queue. */
    call("NMInstall B", NMInstall(&b));
    show("A with B queued", &a, &b);
    show("B with A queued", &b, &a);

    /* Removal. */
    call("NMRemove A", NMRemove(&a));
    show("A after remove", &a, &b);
    show("B after A removed", &b, &a);
    call("NMRemove A again", NMRemove(&a));
    call("NMRemove C never installed", NMRemove(&c));
    call("NMRemove B", NMRemove(&b));

    /* A record that can be installed again after it was removed. */
    call("NMInstall A after remove", NMInstall(&a));
    call("NMRemove A reinstalled", NMRemove(&a));

    /* A record of the wrong type, and one with qType left zero. */
    c.qType = 0;
    call("NMInstall C with qType 0", NMInstall(&c));
    show("C after install with qType 0", &c, &a);
    call("NMRemove C with qType 0", NMRemove(&c));
    c.qType = 99;
    call("NMInstall C with qType 99", NMInstall(&c));
    show("C after install with qType 99", &c, &a);
    call("NMRemove C with qType 99", NMRemove(&c));

    /* An automatic-removal response and a message, removed at once. */
    fresh(&c);
    c.nmResp = (ProcPtr)-1;
    c.nmStr = message;
    call("NMInstall C with nmResp -1 and a message", NMInstall(&c));
    show("C with nmResp -1", &c, &a);
    call("NMRemove C with nmResp -1", NMRemove(&c));
    call("NMRemove C with nmResp -1 again", NMRemove(&c));

    /* Order: install three, remove the middle one, then the others. */
    fresh(&a);
    fresh(&b);
    fresh(&c);
    NMInstall(&a);
    NMInstall(&b);
    NMInstall(&c);
    show("A of three", &a, &b);
    show("B of three", &b, &c);
    show("C of three", &c, &a);
    call("NMRemove B of three", NMRemove(&b));
    show("A after B removed", &a, &c);
    call("NMRemove A of three", NMRemove(&a));
    call("NMRemove C of three", NMRemove(&c));

    line("done");
    FSClose(out);
    FlushVol(0, 0);
    (void)error;
    return 0;
}
