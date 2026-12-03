/*
 * Captures QuickDraw's text: what GetFontInfo, CharWidth, StringWidth,
 * TextWidth and MeasureText give, and what DrawChar, DrawString and DrawText
 * draw, in every style, in the text modes, with SpaceExtra and CharExtra, and
 * at sizes the font has not. The font is the probe's own, in TextCapture.r.
 * It writes "Text.txt" next to itself and refuses to run if that file is
 * already there. The file is flushed after every line, so a call that crashes
 * leaves the lines before it.
 *
 * Everything is drawn in a port of the probe's own over its own 96 by 32
 * bitmap, never the screen. A picture's line gives the bitmap's 32 rows, each
 * 24 hex digits, the high bit leftmost. The pen starts at h 8, v 16.
 */
#include <Quickdraw.h>
#include <Fonts.h>
#include <MacMemory.h>
#include <Files.h>
#include <stdio.h>
#include <string.h>

#define ROW 12

static short out;
static short family;
static GrafPort port;
static unsigned char pixels[ROW * 32];

static const Pattern half = { { 0xAA, 0x55, 0xAA, 0x55, 0xAA, 0x55, 0xAA, 0x55 } };

static void line(const char *text)
{
    long count = strlen(text);
    FSWrite(out, &count, text);
    count = 1;
    FSWrite(out, &count, "\r");
    FlushVol(0, 0);
}

static void plain(void)
{
    Rect box = { 0, 0, 32, 96 };
    BitMap bits;
    memset(pixels, 0, sizeof pixels);
    InitPort(&port);
    bits.baseAddr = (Ptr)pixels;
    bits.rowBytes = ROW;
    bits.bounds = box;
    SetPortBits(&bits);
    port.portRect = box;
    RectRgn(port.visRgn, &box);
    TextFont(family);
    TextSize(12);
    MoveTo(8, 16);
}

/* The picture, and where the pen ended. */
static void picture(const char *label)
{
    char text[1000];
    int used, row, i;
    used = sprintf(text, "%s -> pen (%d,%d)", label, port.pnLoc.v, port.pnLoc.h);
    for (row = 0; row < 32; row++) {
        used += sprintf(text + used, " ");
        for (i = 0; i < ROW; i++)
            used += sprintf(text + used, "%02X", pixels[row * ROW + i]);
    }
    line(text);
}

static void number(const char *label, long value)
{
    char text[200];
    sprintf(text, "%s -> %ld", label, value);
    line(text);
}

static void info(const char *label)
{
    FontInfo f;
    char text[200];
    GetFontInfo(&f);
    sprintf(text, "%s -> ascent %d, descent %d, widMax %d, leading %d",
            label, f.ascent, f.descent, f.widMax, f.leading);
    line(text);
}

static const struct { const char *name; short face; } faces[] = {
    { "plain", 0 }, { "bold", 1 }, { "italic", 2 }, { "underline", 4 },
    { "outline", 8 }, { "shadow", 16 }, { "condense", 32 }, { "extend", 64 },
    { "bold italic", 3 }, { "bold underline", 5 }, { "bold outline", 9 },
    { "outline shadow", 24 }, { "italic shadow", 18 }, { "italic underline", 6 },
    { "underline shadow", 20 }, { "bold condense", 33 }, { "condense extend", 96 },
    { "all", 127 },
};
#define FACES ((int)(sizeof faces / sizeof faces[0]))

static const unsigned char sample[] = "\pAfgj Wai.";
static const unsigned char pair[] = "\pgaf";

static void measures(const char *label)
{
    char text[400];
    short locations[16];
    int used, i;
    sprintf(text, "StringWidth, %s", label);
    number(text, StringWidth(sample));
    memset(locations, 0, sizeof locations);
    MeasureText(sample[0], (Ptr)(sample + 1), (Ptr)locations);
    used = sprintf(text, "MeasureText, %s ->", label);
    for (i = 0; i <= sample[0]; i++) used += sprintf(text + used, " %d", locations[i]);
    line(text);
}

static void metrics(void)
{
    static const char codes[] = { ' ', '.', 'A', 'B', 'W', 'a', 'f', 'g', 'i', 'j', 'Z', '~', '\r', '\t', 0 };
    static const short sizes[] = { 12, 24, 18, 9, 6, 36, 13, 0 };
    char label[80];
    int i, f;

    plain();
    number("GetFNum", family);
    for (f = 0; f < FACES; f++) {
        plain(); TextFace(faces[f].face);
        sprintf(label, "GetFontInfo, %s", faces[f].name); info(label);
        measures(faces[f].name);
        sprintf(label, "CharWidth of A, %s", faces[f].name); number(label, CharWidth('A'));
        sprintf(label, "CharWidth of space, %s", faces[f].name); number(label, CharWidth(' '));
    }

    plain();
    for (i = 0; i < (int)sizeof codes; i++) {
        sprintf(label, "CharWidth %d", (unsigned char)codes[i]);
        number(label, CharWidth((unsigned char)codes[i]));
    }
    number("CharWidth 200", CharWidth(200));
    number("TextWidth from 0 for 0", TextWidth((Ptr)(sample + 1), 0, 0));
    number("TextWidth from 2 for 4", TextWidth((Ptr)(sample + 1), 2, 4));

    for (i = 0; i < (int)(sizeof sizes / sizeof sizes[0]); i++) {
        plain(); TextSize(sizes[i]);
        sprintf(label, "GetFontInfo at %d", sizes[i]); info(label);
        sprintf(label, "at %d", sizes[i]); measures(label);
        TextFace(1);
        sprintf(label, "bold at %d", sizes[i]); measures(label);
    }

    plain(); SpaceExtra(0x00028000);
    number("StringWidth of one space, spExtra 2.5", StringWidth("\p "));
    number("StringWidth of two spaces, spExtra 2.5", StringWidth("\p  "));
    number("StringWidth of three spaces, spExtra 2.5", StringWidth("\p   "));
    measures("spExtra 2.5");
    plain(); SpaceExtra(0x00004000);
    number("StringWidth of A space A space A, spExtra 0.25", StringWidth("\pA A A"));
    number("StringWidth of five spaces, spExtra 0.25", StringWidth("\p     "));
    plain(); SpaceExtra(-0x00018000);
    number("StringWidth of three spaces, spExtra -1.5", StringWidth("\p   "));
    plain(); CharExtra(0x00030000);
    number("StringWidth with CharExtra 3 in a GrafPort", StringWidth(sample));
}

static void pen(void)
{
    plain(); DrawChar('A'); picture("DrawChar A");
    plain(); DrawChar('Z'); picture("DrawChar of a missing character");
    plain(); DrawString(sample); picture("DrawString");
    plain(); DrawString("\pBZ~a"); picture("DrawString with missing characters");
    plain(); DrawText((Ptr)(sample + 1), 2, 4); picture("DrawText from 2 for 4");
    plain(); DrawString("\p"); picture("DrawString of nothing");
    plain(); MoveTo(0, 16); DrawString("\pjfA"); picture("DrawString overhanging the left edge");
    plain(); MoveTo(90, 16); DrawString("\pAW"); picture("DrawString past the right edge");
}

static void styles(void)
{
    char label[80];
    int f;
    for (f = 0; f < FACES; f++) {
        plain(); TextFace(faces[f].face); DrawString(sample);
        sprintf(label, "style %s", faces[f].name); picture(label);
        plain(); TextFace(faces[f].face); DrawString(pair);
        sprintf(label, "style %s, short", faces[f].name); picture(label);
    }
}

/* Vertical stripes four pixels wide, to see what a mode does over ink. */
static void stripes(void)
{
    int row, i;
    for (row = 0; row < 32; row++)
        for (i = 0; i < ROW; i++) pixels[row * ROW + i] = 0xF0;
}

static void modes(void)
{
    static const struct { const char *name; short mode; } list[] = {
        { "srcCopy", srcCopy }, { "srcOr", srcOr }, { "srcXor", srcXor }, { "srcBic", srcBic },
        { "notSrcCopy", notSrcCopy }, { "notSrcOr", notSrcOr }, { "notSrcXor", notSrcXor }, { "notSrcBic", notSrcBic },
    };
    char label[80];
    int m;
    for (m = 0; m < 8; m++) {
        plain(); stripes(); TextMode(list[m].mode); DrawString(pair);
        sprintf(label, "mode %s", list[m].name); picture(label);
        plain(); stripes(); TextMode(list[m].mode); TextFace(4); DrawString(pair);
        sprintf(label, "mode %s, underline", list[m].name); picture(label);
    }
    plain(); stripes(); TextMode(srcCopy); TextFace(2); DrawString(pair); picture("mode srcCopy, italic");
    plain(); stripes(); TextMode(srcCopy); TextFace(16); DrawString(pair); picture("mode srcCopy, shadow");
    plain(); stripes(); TextMode(srcXor); TextFace(8); DrawString(pair); picture("mode srcXor, outline");
}

static void state(void)
{
    plain(); ForeColor(whiteColor); stripes(); DrawString(pair); picture("fore color white");
    plain(); ForeColor(redColor); DrawString(pair); picture("fore color red");
    plain(); BackColor(blackColor); TextMode(srcCopy); DrawString(pair); picture("back color black, srcCopy");
    plain(); BackPat(&half); TextMode(srcCopy); DrawString(pair); picture("back pattern, srcCopy");
    plain(); PenPat(&half); PenMode(patXor); PenSize(3, 3); DrawString(pair); picture("pen pattern, mode and size");
    plain(); HidePen(); DrawString(pair); ShowPen(); picture("pen hidden");
    plain();
    {
        Rect clip = { 10, 10, 18, 18 };
        ClipRect(&clip);
        DrawString(sample);
    }
    picture("clipped");
    plain(); SetOrigin(4, 2); MoveTo(12, 18); DrawString(pair); picture("origin 4,2");
    plain(); SpaceExtra(0x00028000); DrawString("\pa a a"); picture("spExtra 2.5");
    plain(); SpaceExtra(0x00028000); TextFace(4); DrawString("\pa a a"); picture("spExtra 2.5, underline");
    plain(); SpaceExtra(0x00004000); DrawString("\p. . . . ."); picture("spExtra 0.25");
    plain(); TextFace(4); DrawString("\pA g j"); picture("underline over spaces and descenders");
    plain(); TextFace(4); DrawChar('g'); DrawChar('a'); picture("underline, two DrawChars");
    plain(); TextFace(2); DrawChar('A'); DrawChar('W'); picture("italic, two DrawChars");
    plain();
    {
        RgnHandle rgn = NewRgn();
        OpenRgn();
        DrawString(pair);
        CloseRgn(rgn);
        number("size of the region of a DrawString", (**rgn).rgnSize);
        picture("DrawString in an open region");
        DisposeRgn(rgn);
    }
}

static void scaled(void)
{
    static const short sizes[] = { 24, 18, 9, 6 };
    char label[80];
    int i;
    for (i = 0; i < 4; i++) {
        plain(); TextSize(sizes[i]); MoveTo(8, 22); DrawString(pair);
        sprintf(label, "size %d", sizes[i]); picture(label);
        plain(); TextSize(sizes[i]); TextFace(1); MoveTo(8, 22); DrawString(pair);
        sprintf(label, "size %d, bold", sizes[i]); picture(label);
    }
}

int main(void)
{
    static const unsigned char name[] = "\pText.txt";

    InitGraf(&qd.thePort);
    InitFonts();
    if (Create(name, 0, 'Grph', 'TEXT') != noErr) return 1;
    if (FSOpen(name, 0, &out) != noErr) return 2;
    OpenPort(&port);
    GetFNum("\pGraphiteProbe", &family);

    metrics();
    pen();
    styles();
    modes();
    state();
    scaled();

    line("done");
    FSClose(out);
    FlushVol(0, 0);
    return 0;
}
