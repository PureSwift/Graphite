/*
 * Captures how the Mixed Mode Manager lays out routine descriptors and
 * which routine record CallUniversalProc runs, writing "MixedMode.txt" next
 * to itself. It refuses to run if that file is already there. The file is
 * flushed after every line, so a call that crashes leaves the lines before
 * it; the calls most likely to crash come last. Descriptors called are
 * never disposed, so that no two share an address, except in "Reuse".
 *
 * It records the bytes NewRoutineDescriptor and NewFatRoutineDescriptor
 * write, then calls descriptors built by hand: plain and fat ones, 68k code
 * given without a descriptor, dispatched sets with and without indexable
 * selectors, a default routine and kDontPassSelector, and relative targets.
 * Its 68k code is "moveq #n,d0; rts", so a 68k routine returns n.
 */
#include <MixedMode.h>
#include <MacMemory.h>
#include <Files.h>
#include <stdio.h>
#include <string.h>

/* Retro68's Multiversal headers leave these out; the values are Apple's,
   from Inside Macintosh: PowerPC System Software. */
enum {
    kProcDescriptorIsRelative = 0x01,
    kDontPassSelector = 0x08,
    kRoutineIsDispatchedDefaultRoutine = 0x10,
    kSelectorsAreIndexable = 0x01
};

static short out;

static void line(const char *text)
{
    long count = strlen(text);
    FSWrite(out, &count, text);
    count = 1;
    FSWrite(out, &count, "\r");
    FlushVol(0, 0);
}

static void dump(const char *label, const void *bytes, long count)
{
    char text[400];
    int used = snprintf(text, sizeof text, "%s:", label);
    long i;
    for (i = 0; i < count && used < (int)sizeof text - 4; i++)
        used += snprintf(text + used, sizeof text - used, "%s%02X", i % 4 ? "" : " ", ((const unsigned char *)bytes)[i]);
    line(text);
}

/* A descriptor from NewRoutineDescriptor or NewFatRoutineDescriptor. */
static void described(const char *call, UniversalProcPtr upp)
{
    char text[160];
    snprintf(text, sizeof text, "%s -> %s, MemError %d, GetPtrSize %ld",
             call, upp ? "descriptor" : "nil", MemError(), upp ? GetPtrSize((Ptr)upp) : 0L);
    line(text);
    if (upp) dump("  bytes", upp, GetPtrSize((Ptr)upp));
}

/* PowerPC targets: each returns its letter and keeps its arguments. */
static long seen[3];

static long targetA(long a, long b, long c) { seen[0] = a; seen[1] = b; seen[2] = c; return 0xA; }
static long targetB(long a, long b, long c) { seen[0] = a; seen[1] = b; seen[2] = c; return 0xB; }
static long targetC(long a, long b, long c) { seen[0] = a; seen[1] = b; seen[2] = c; return 0xC; }

/* C, a 4-byte result and two 4-byte parameters. */
enum { kPlainInfo = kCStackBased | (kFourByteCode << 4) | (kFourByteCode << 6) | (kFourByteCode << 8) };

/* Pascal with a 2-byte selector on the stack, a 4-byte result and two 4-byte parameters. */
enum { kStackDispatchedInfo = kStackDispatchedPascalStackBased | (kFourByteCode << 4) | (kTwoByteCode << 6)
                              | (kFourByteCode << 8) | (kFourByteCode << 10) };

/* C with a 2-byte selector in D0, a 4-byte result and two 4-byte parameters. */
enum { kDispatchedInfo = kD0DispatchedCStackBased | (kFourByteCode << 4) | (kTwoByteCode << 6)
                         | (kFourByteCode << 8) | (kFourByteCode << 10) };

/* "moveq #n,d0; rts" in its own block. */
static Ptr code68k(int n)
{
    Ptr p = NewPtr(4);
    p[0] = 0x70; p[1] = (char)n; p[2] = 0x4E; p[3] = 0x75;
    return p;
}

typedef struct { unsigned char isa; unsigned short flags; long target; unsigned long selector; unsigned long info; } Record;

/* A descriptor of count records, in a block with extra bytes after it. */
static RoutineDescriptor *build(unsigned char rdFlags, int count, const Record *records, long extra)
{
    long size = offsetof(RoutineDescriptor, routineRecords) + count * sizeof(RoutineRecord) + extra;
    RoutineDescriptor *rd = (RoutineDescriptor *)NewPtrClear(size);
    int i;
    rd->goMixedModeTrap = 0xAAFE;
    rd->version = kRoutineDescriptorVersion;
    rd->routineDescriptorFlags = rdFlags;
    rd->routineCount = count - 1;
    for (i = 0; i < count; i++) {
        rd->routineRecords[i].procInfo = records[i].info;
        rd->routineRecords[i].ISA = records[i].isa;
        rd->routineRecords[i].routineFlags = records[i].flags;
        rd->routineRecords[i].procDescriptor = (ProcPtr)records[i].target;
        rd->routineRecords[i].selector = records[i].selector;
    }
    return rd;
}

static void called(const char *call, long result)
{
    char text[200];
    snprintf(text, sizeof text, "%s -> %lX; arguments %lX %lX", call, result, seen[0], seen[1]);
    line(text);
    seen[0] = seen[1] = seen[2] = 0;
}

static long plain(void *upp) { return CallUniversalProc((UniversalProcPtr)upp, kPlainInfo, 0x11L, 0x22L); }

static long dispatched(void *upp, short selector)
{
    return CallUniversalProc((UniversalProcPtr)upp, kDispatchedInfo, selector, 0x11L, 0x22L);
}

int main(void)
{
    static const unsigned char name[] = { 13, 'M','i','x','e','d','M','o','d','e','.','t','x','t' };
    static const unsigned long infos[] = { 0, 0x00000FD0, kPlainInfo, 0xFFFFFFFF };
    static const unsigned char isas[] = { kM68kISA, kPowerPCISA, 2, 0x10, 0x11 };
    char label[120];
    UniversalProcPtr upp;
    RoutineDescriptor *rd;
    Ptr code;
    int i;

    if (Create(name, 0, 'Grph', 'TEXT') != noErr) return 1;
    if (FSOpen(name, 0, &out) != noErr) return 2;

    line("# NewRoutineDescriptor");
    for (i = 0; i < (int)(sizeof infos / sizeof *infos); i++) {
        snprintf(label, sizeof label, "NewRoutineDescriptor(12345678, %08lX, PowerPC)", infos[i]);
        upp = NewRoutineDescriptor((ProcPtr)0x12345678, infos[i], kPowerPCISA);
        described(label, upp);
        if (upp) DisposeRoutineDescriptor(upp);
    }
    for (i = 0; i < (int)sizeof isas; i++) {
        snprintf(label, sizeof label, "NewRoutineDescriptor(12345678, 00000FD0, ISA %02X)", isas[i]);
        upp = NewRoutineDescriptor((ProcPtr)0x12345678, 0xFD0, isas[i]);
        described(label, upp);
        if (upp) DisposeRoutineDescriptor(upp);
    }
    upp = NewRoutineDescriptor(nil, 0xFD0, kPowerPCISA);
    described("NewRoutineDescriptor(nil, 00000FD0, PowerPC)", upp);
    if (upp) DisposeRoutineDescriptor(upp);
    upp = NewFatRoutineDescriptor((ProcPtr)0x11111110, (ProcPtr)0x22222220, 0xFD0);
    described("NewFatRoutineDescriptor(11111110, 22222220, 00000FD0)", upp);
    if (upp) DisposeRoutineDescriptor(upp);
    DisposeRoutineDescriptor(nil);
    snprintf(label, sizeof label, "DisposeRoutineDescriptor(nil): MemError %d", MemError());
    line(label);

    line("# Plain calls");
    upp = NewRoutineDescriptor((ProcPtr)targetA, kPlainInfo, kPowerPCISA);
    called("PowerPC descriptor", plain(upp));
    DisposeRoutineDescriptor(upp);
    code = code68k(7);
    called("68k code without a descriptor", plain(code));
    upp = NewRoutineDescriptor((ProcPtr)code, kPlainInfo, kM68kISA);
    called("68k descriptor", plain(upp));
    DisposeRoutineDescriptor(upp);

    line("# Fat");
    upp = NewFatRoutineDescriptor((ProcPtr)code, (ProcPtr)targetA, kPlainInfo);
    called("NewFatRoutineDescriptor(68k 7, PowerPC A)", plain(upp));
    {
        Record r[2] = { { kM68kISA, 0, (long)code, 0, kPlainInfo }, { kPowerPCISA, 0, (long)targetA, 0, kPlainInfo } };
        called("records 68k 7, PowerPC A", plain(build(0, 2, r, 0)));
    }
    {
        Record r[2] = { { kPowerPCISA, 0, (long)targetA, 0, kPlainInfo }, { kM68kISA, 0, (long)code, 0, kPlainInfo } };
        called("records PowerPC A, 68k 7", plain(build(0, 2, r, 0)));
    }
    {
        Record r[2] = { { kPowerPCISA, 0, (long)targetA, 0, kPlainInfo }, { kPowerPCISA, 0, (long)targetB, 0, kPlainInfo } };
        called("records PowerPC A, PowerPC B", plain(build(0, 2, r, 0)));
    }
    {
        Record r[2] = { { kM68kISA, 0, (long)code, 0, kPlainInfo }, { kM68kISA, 0, (long)code68k(8), 0, kPlainInfo } };
        called("records 68k 7, 68k 8", plain(build(0, 2, r, 0)));
    }
    {
        Record r[3] = { { kPowerPCISA, 0, (long)targetA, 0, kPlainInfo }, { kPowerPCISA, 0, (long)targetB, 0, kPlainInfo },
                        { kPowerPCISA, 0, (long)targetC, 0, kPlainInfo } };
        called("records PowerPC A, B, C", plain(build(0, 3, r, 0)));
    }
    {
        Record r[3] = { { kM68kISA, 0, (long)code, 0, kPlainInfo }, { kPowerPCISA, 0, (long)targetA, 0, kPlainInfo },
                        { kPowerPCISA, 0, (long)targetB, 0, kPlainInfo } };
        called("records 68k 7, PowerPC A, PowerPC B", plain(build(0, 3, r, 0)));
    }
    {
        Record r[3] = { { kPowerPCISA, 0, (long)targetA, 0, kPlainInfo }, { kPowerPCISA, 0, (long)targetB, 0, kPlainInfo },
                        { kM68kISA, 0, (long)code, 0, kPlainInfo } };
        called("records PowerPC A, PowerPC B, 68k 7", plain(build(0, 3, r, 0)));
    }
    {
        Record r[2] = { { kPowerPCISA, 0, (long)targetA, 0, kPlainInfo }, { kPowerPCISA, 0, (long)targetB, 0, kPlainInfo } };
        rd = build(0, 2, r, 0);
        rd->routineCount = 0;
        called("records PowerPC A, PowerPC B, routineCount 0", plain(rd));
    }

    line("# Routine flags");
    {
        Record r[2] = { { kPowerPCISA, 4, (long)targetA, 0, kPlainInfo }, { kM68kISA, 0, (long)code, 0, kPlainInfo } };
        called("records PowerPC A kUseNativeISA, 68k 7", plain(build(0, 2, r, 0)));
    }
    {
        Record r[2] = { { kM68kISA, 4, (long)code, 0, kPlainInfo }, { kPowerPCISA, 0, (long)targetA, 0, kPlainInfo } };
        called("records 68k 7 kUseNativeISA, PowerPC A", plain(build(0, 2, r, 0)));
    }
    {
        Record r[2] = { { kPowerPCISA, 4, (long)targetA, 0, kPlainInfo }, { kPowerPCISA, 0, (long)targetB, 0, kPlainInfo } };
        called("records PowerPC A kUseNativeISA, PowerPC B", plain(build(0, 2, r, 0)));
    }
    {
        Record r[2] = { { kPowerPCISA, 0, (long)targetA, 0, kPlainInfo }, { kPowerPCISA, 4, (long)targetB, 0, kPlainInfo } };
        called("records PowerPC A, PowerPC B kUseNativeISA", plain(build(0, 2, r, 0)));
    }

    line("# Reuse");
    {
        /* One block, called, then rewritten in place and called again. */
        Record r[2] = { { kPowerPCISA, 0, (long)targetA, 0, kPlainInfo }, { kM68kISA, 0, (long)code, 0, kPlainInfo } };
        rd = build(0, 2, r, 0);
        called("records PowerPC A, 68k 7", plain(rd));
        rd->routineRecords[0].ISA = kM68kISA; rd->routineRecords[0].procDescriptor = (ProcPtr)code;
        rd->routineRecords[1].ISA = kPowerPCISA; rd->routineRecords[1].procDescriptor = (ProcPtr)targetB;
        called("same block rewritten to 68k 7, PowerPC B", plain(rd));
        DisposePtr((Ptr)rd);
        {
            Record s[2] = { { kPowerPCISA, 0, (long)targetC, 0, kPlainInfo }, { kPowerPCISA, 0, (long)targetB, 0, kPlainInfo } };
            RoutineDescriptor *again = build(0, 2, s, 0);
            snprintf(label, sizeof label, "new block %s the disposed one: records PowerPC C, PowerPC B",
                     again == rd ? "at the address of" : "not at");
            called(label, plain(again));
        }
    }

    line("# Dispatched, selectors not indexable");
    {
        Record r[3] = {
            { kPowerPCISA, 0, (long)targetA, 5, kDispatchedInfo },
            { kPowerPCISA, kDontPassSelector, (long)targetB, 9, kDispatchedInfo },
            { kPowerPCISA, kRoutineIsDispatchedDefaultRoutine, (long)targetC, 1, kDispatchedInfo } };
        rd = build(kSelectorsAreNotIndexable, 3, r, 0);
        called("selector 5 (A)", dispatched(rd, 5));
        called("selector 9 (B, kDontPassSelector)", dispatched(rd, 9));
        called("selector 7 (none; C is the default)", dispatched(rd, 7));
        called("selector 1 (C's own)", dispatched(rd, 1));
        called("plain procedure information", plain(rd));
    }
    {
        Record r[4] = {
            { kPowerPCISA, 0, (long)targetA, 0, kDispatchedInfo },
            { kPowerPCISA, 0, (long)targetB, 1, kDispatchedInfo },
            { kPowerPCISA, 0, (long)targetC, 2, kDispatchedInfo },
            { kM68kISA, 0, (long)code68k(6), 3, kDispatchedInfo } };
        for (i = 0; i < 4; i++) {
            rd = build(kSelectorsAreNotIndexable, 4, r, 0);
            snprintf(label, sizeof label, "A 0, B 1, C 2, 68k 6 3: selector %d", i);
            called(label, dispatched(rd, i));
        }
    }
    {
        Record r[2] = {
            { kPowerPCISA, 0, (long)targetA, 3, kDispatchedInfo },
            { kPowerPCISA, 0, (long)targetB, 3, kDispatchedInfo } };
        called("two records with selector 3 (A, B)", dispatched(build(kSelectorsAreNotIndexable, 2, r, 0), 3));
    }
    {
        Record r[2] = {
            { kM68kISA, 0, (long)code, 4, kDispatchedInfo },
            { kPowerPCISA, 0, (long)targetA, 4, kDispatchedInfo } };
        called("selector 4 in 68k 7 and PowerPC A", dispatched(build(kSelectorsAreNotIndexable, 2, r, 0), 4));
    }

    line("# Dispatched, selectors indexable");
    {
        Record r[3] = {
            { kPowerPCISA, 0, (long)targetA, 100, kDispatchedInfo },
            { kPowerPCISA, 0, (long)targetB, 101, kDispatchedInfo },
            { kPowerPCISA, 0, (long)targetC, 102, kDispatchedInfo } };
        for (i = 0; i < 3; i++) {
            rd = build(kSelectorsAreIndexable, 3, r, 0);
            snprintf(label, sizeof label, "A 100, B 101, C 102: selector %d", i);
            called(label, dispatched(rd, i));
        }
        called("selector 101 (B's own)", dispatched(build(kSelectorsAreIndexable, 3, r, 0), 101));
    }

    line("# Stack dispatched");
    {
        Record r[3] = {
            { kPowerPCISA, 0, (long)targetA, 0, kStackDispatchedInfo },
            { kPowerPCISA, 0, (long)targetB, 1, kStackDispatchedInfo },
            { kPowerPCISA, 0, (long)targetC, 2, kStackDispatchedInfo } };
        for (i = 0; i < 3; i++) {
            rd = build(kSelectorsAreNotIndexable, 3, r, 0);
            snprintf(label, sizeof label, "A 0, B 1, C 2: selector %d", i);
            seen[0] = seen[1] = 0;
            called(label, CallUniversalProc((UniversalProcPtr)rd, kStackDispatchedInfo, (short)i, 0x11L, 0x22L));
        }
    }

    line("# Relative 68k");
    {
        Record r[1] = { { kM68kISA, kProcDescriptorIsRelative, 64, 0, kPlainInfo } };
        rd = build(0, 1, r, 64);
        BlockMoveData(code68k(9), (Ptr)rd + 64, 4);
        called("68k, relative 64 to 68k 9", plain(rd));
    }

    line("# Not found");
    {
        Record r[1] = { { kPowerPCISA, 0, (long)targetA, 5, kDispatchedInfo } };
        called("selector 6, no default", dispatched(build(kSelectorsAreNotIndexable, 1, r, 0), 6));
    }

    line("# Relative PowerPC, not needing preparation");
    {
        /* A copy of targetB's transition vector 64 bytes after the descriptor's start. */
        Record r[1] = { { kPowerPCISA, kProcDescriptorIsRelative, 64, 0, kPlainInfo } };
        rd = build(0, 1, r, 64);
        BlockMoveData((Ptr)targetB, (Ptr)rd + 64, 8);
        called("PowerPC, relative 64 to B's transition vector", plain(rd));
    }
    line("# Done");
    FSClose(out);
    return 0;
}
