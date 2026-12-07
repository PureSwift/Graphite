/*
 * What the QuickDraw probes share: lines written to a text file next to the
 * application, flushed one at a time, so a call that crashes leaves the lines
 * before it. A probe refuses to run if its file is already there.
 */
#include <Quickdraw.h>
#include <Files.h>
#include <Fonts.h>
#include <MacMemory.h>
#include <stdarg.h>
#include <stdio.h>
#include <string.h>

static short out;

static char text[8000];
static int used;

static void add(const char *format, ...)
{
    va_list arguments;
    va_start(arguments, format);
    if (used < (int)sizeof text - 1)
        used += vsnprintf(text + used, sizeof text - used, format, arguments);
    va_end(arguments);
}

static void start(const char *format, ...)
{
    va_list arguments;
    va_start(arguments, format);
    used = vsnprintf(text, sizeof text, format, arguments);
    va_end(arguments);
    add(" ->");
}

static void end(void)
{
    long count = strlen(text);
    FSWrite(out, &count, text);
    count = 1;
    FSWrite(out, &count, "\r");
    FlushVol(0, 0);
}

static void bytes(const void *data, long count)
{
    const unsigned char *p = data;
    long i;
    add(" ");
    for (i = 0; i < count; i++)
        add("%02X", p[i]);
}

static Rect rect(short top, short left, short bottom, short right)
{
    Rect r;
    r.top = top; r.left = left; r.bottom = bottom; r.right = right;
    return r;
}

static int begin(const unsigned char *name)
{
    InitGraf(&qd.thePort);
    InitFonts();
    if (Create(name, 0, 'ttxt', 'TEXT') != noErr)
        return 0;
    return FSOpen(name, 0, &out) == noErr;
}

static void finish(void)
{
    start("done");
    end();
    FSClose(out);
    FlushVol(0, 0);
}
