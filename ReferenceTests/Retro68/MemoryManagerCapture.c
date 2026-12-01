/*
 * Captures the Memory Manager's rules for handles and pointers in the
 * application heap, writing "MemoryManager.txt" next to itself. It refuses
 * to run if that file is already there. Each line is a call, what it
 * returned and MemError after it; the file is flushed after every line, so
 * a call that crashes leaves the lines before it.
 *
 * It records sizes and their errors, empty and purged handles, the state
 * bits HGetState gives, locking and purging, growing a locked block that
 * another block follows, master pointer reuse, and the same calls on nil.
 */
#include <MacMemory.h>
#include <Files.h>
#include <stdio.h>
#include <string.h>

static short out;

static void line(const char *text)
{
    long count = strlen(text);
    FSWrite(out, &count, text);
    count = 1;
    FSWrite(out, &count, "\r");
    FlushVol(0, 0);
}

static void note(const char *call, long value)
{
    char text[160];
    snprintf(text, sizeof text, "%s -> %ld (%08lX) MemError %d", call, value, (unsigned long)value, MemError());
    line(text);
}

/* A call's own MemError, then the handle's size and GetHandleSize's. */
static void sized(const char *call, Handle h)
{
    char text[160];
    short error = MemError();
    long size = GetHandleSize(h);
    snprintf(text, sizeof text, "%s: MemError %d; GetHandleSize -> %ld", call, error, size);
    line(text);
}

static void pointerSized(const char *call, Ptr p)
{
    char text[160];
    short error = MemError();
    long size = GetPtrSize(p);
    snprintf(text, sizeof text, "%s: MemError %d; GetPtrSize -> %ld", call, error, size);
    line(text);
}

static void state(const char *label, Handle h)
{
    char text[160];
    snprintf(text, sizeof text, "%s: master %s, HGetState %02X, size %ld",
             label, *h ? "set" : "nil", (unsigned char)HGetState(h), (long)GetHandleSize(h));
    line(text);
}

int main(void)
{
    static const unsigned char name[] = { 17, 'M','e','m','o','r','y','M','a','n','a','g','e','r','.','t','x','t' };
    Handle h, g, blocker, empty, a, b;
    Ptr p;
    long before;
    int i;

    if (Create(name, 0, 'Grph', 'TEXT') != noErr) return 1;
    if (FSOpen(name, 0, &out) != noErr) return 2;

    line("# Sizes");
    h = NewHandle(0);
    note("NewHandle(0)", (long)h);
    if (h) { state("  NewHandle(0)", h); DisposeHandle(h); }
    h = NewHandle(-1);
    note("NewHandle(-1)", (long)h);
    h = NewHandle(0x7FFFFFFF);
    note("NewHandle(0x7FFFFFFF)", (long)h);
    h = NewHandle(0x00FFFFFF);
    note("NewHandle(16 MB)", (long)h);
    if (h) DisposeHandle(h);
    h = NewHandleClear(7);
    note("NewHandleClear(7)", (long)h);
    note("  bytes zero", h && (*h)[0] == 0 && (*h)[6] == 0);
    note("  GetHandleSize", GetHandleSize(h));
    SetHandleSize(h, -1);
    sized("SetHandleSize(h, -1)", h);
    SetHandleSize(h, 5);
    sized("SetHandleSize(h, 5)", h);
    SetHandleSize(h, -2);
    sized("SetHandleSize(h, -2)", h);
    SetHandleSize(h, 0);
    sized("SetHandleSize(h, 0)", h);
    note("  master pointer set", *h != 0);
    SetHandleSize(h, 0x7FFFFFFF);
    sized("SetHandleSize(h, 0x7FFFFFFF)", h);
    DisposeHandle(h);
    note("DisposeHandle(h)", 0);

    line("# State");
    h = NewHandle(16);
    state("new", h);
    HLock(h); state("HLock", h);
    HPurge(h); state("HPurge", h);
    HSetRBit(h); state("HSetRBit", h);
    HUnlock(h); state("HUnlock", h);
    HNoPurge(h); state("HNoPurge", h);
    HClrRBit(h); state("HClrRBit", h);
    HSetState(h, (SignedByte)0xFF); state("HSetState(FF)", h);
    note("  MemError", 0);
    HSetState(h, 0); state("HSetState(00)", h);
    note("RecoverHandle(*h) == h", RecoverHandle(*h) == h);

    line("# Empty and purged");
    empty = NewEmptyHandle();
    note("NewEmptyHandle", (long)empty);
    state("  empty", empty);
    note("  GetHandleSize", GetHandleSize(empty));
    HLock(empty); note("  HLock", 0); state("  locked empty", empty);
    HUnlock(empty);
    HUnlock(empty); note("  HUnlock", 0);
    HPurge(empty); note("  HPurge", 0);
    HGetState(empty); note("  HGetState", 0);
    SetHandleSize(empty, 10);
    sized("  SetHandleSize(empty, 10)", empty);
    state("  after", empty);
    HPurge(h); HLock(h);
    EmptyHandle(h); note("EmptyHandle(locked, purgeable)", 0); state("  after", h);
    HUnlock(h);
    EmptyHandle(h); note("EmptyHandle(unlocked, purgeable)", 0); state("  after", h);
    ReallocateHandle(h, 12); note("ReallocateHandle(empty, 12)", 0); state("  after", h);
    HNoPurge(h);
    EmptyHandle(h); note("EmptyHandle(unpurgeable)", 0); state("  after", h);
    ReallocateHandle(h, 12);
    HLock(h);
    ReallocateHandle(h, 20); note("ReallocateHandle(locked, 20)", 0); state("  after", h);
    HUnlock(h);
    ReallocateHandle(h, 20); note("ReallocateHandle(unlocked, 20)", 0); state("  after", h);
    DisposeHandle(h);
    DisposeHandle(empty);
    note("DisposeHandle(empty)", 0);

    line("# Purging");
    a = NewHandle(1000);
    HPurge(a);
    before = (long)*a;
    PurgeMem(0x7FFFFFFF);
    note("PurgeMem(max)", 0);
    note("  purgeable master pointer nil", *a == 0);
    note("  GetHandleSize(purged)", GetHandleSize(a));
    DisposeHandle(a);

    line("# Growing a locked block");
    h = NewHandle(16);
    blocker = NewHandle(16);
    before = (long)*h;
    HLock(h);
    HLock(blocker);
    SetHandleSize(h, 200000);
    sized("SetHandleSize(locked, 200000)", h);
    note("  moved", (long)*h != before);
    HUnlock(h);
    SetHandleSize(h, 200000);
    sized("SetHandleSize(unlocked, 200000)", h);
    note("  moved", (long)*h != before);
    SetHandleSize(h, 8);
    sized("SetHandleSize(shrink, 8)", h);
    DisposeHandle(h);
    HUnlock(blocker);
    DisposeHandle(blocker);

    line("# Master pointer reuse");
    a = NewHandle(4);
    DisposeHandle(a);
    b = NewHandle(4);
    note("NewHandle after DisposeHandle reuses the master pointer", a == b);
    g = NewHandle(4);
    for (i = 0; i < 3; ++i) {
        Handle c = NewHandle(4);
        DisposeHandle(c);
    }
    note("  again", 0);
    DisposeHandle(b);
    DisposeHandle(g);

    line("# Pointers");
    p = NewPtr(0);
    note("NewPtr(0)", (long)p);
    if (p) { note("  GetPtrSize", GetPtrSize(p)); DisposePtr(p); }
    p = NewPtr(-1);
    note("NewPtr(-1)", (long)p);
    p = NewPtrClear(9);
    note("NewPtrClear(9) GetPtrSize", GetPtrSize(p));
    SetPtrSize(p, 3);
    pointerSized("SetPtrSize(3)", p);
    SetPtrSize(p, -1);
    pointerSized("SetPtrSize(-1)", p);
    SetPtrSize(p, 5);
    blocker = (Handle)NewPtr(16);
    SetPtrSize(p, 200000);
    pointerSized("SetPtrSize(200000) with a pointer after", p);
    DisposePtr((Ptr)blocker);
    DisposePtr(p);
    note("DisposePtr", 0);

    line("# Nil");
    note("GetHandleSize(nil)", GetHandleSize(0));
    HLock(0); note("HLock(nil)", 0);
    HUnlock(0); note("HUnlock(nil)", 0);
    HPurge(0); note("HPurge(nil)", 0);
    note("HGetState(nil)", (unsigned char)HGetState(0));
    SetHandleSize(0, 4); note("SetHandleSize(nil, 4)", 0);
    EmptyHandle(0); note("EmptyHandle(nil)", 0);
    DisposeHandle(0); note("DisposeHandle(nil)", 0);
    DisposePtr(0); note("DisposePtr(nil)", 0);
    note("GetPtrSize(nil)", GetPtrSize(0));

    line("# Done");
    FSClose(out);
    return 0;
}
