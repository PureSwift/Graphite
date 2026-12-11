// A Mac program: exercises the Font Manager and prints what it answers.
// Built for Mac OS X with Carbon, and (PROBE_CLASSIC) for Mac OS 9 with the classic Toolbox, where it writes "FontManager.txt".
#ifdef PROBE_CLASSIC
#include <Quickdraw.h>
#include <MacMemory.h>
#include <Files.h>
#include <Fonts.h>
#include <Windows.h>
#include <Menus.h>
#include <TextEdit.h>
#include <Dialogs.h>
#include <stdarg.h>
#include <stdio.h>
#include <string.h>
// Names the headers here give another way, or leave to the low-memory globals.
#define boldPixels bold
#define italicPixels italic
#define shadowPixels shadow
#define curStyle unused
#define GetDefFontSize() (LMGetSysFontSiz() == 0 ? 12 : LMGetSysFontSiz())
#define GetAppFont() LMGetApFontID()
#define GetSysFont() LMGetSysFontFam()
static short out;
static void P(const char *format, ...) {
    char text[1024]; va_list list; va_start(list, format); vsprintf(text, format, list); va_end(list);
    long count = strlen(text); FSWrite(out, &count, text);
}
#else
#include <Carbon/Carbon.h>
#include <stdio.h>
#include <string.h>
#define P printf
#endif

static void four(const char *label, unsigned long code) {
    P("%s '%c%c%c%c'\n", label, (int)(code >> 24 & 255), (int)(code >> 16 & 255), (int)(code >> 8 & 255), (int)(code & 255));
}

static void swap(const char *label, short family, short size, short face) {
    FMInput in; memset(&in, 0, sizeof in);
    in.family = family; in.size = size; in.face = face; in.needBits = false; in.device = 0;
    in.numer.h = in.numer.v = 1; in.denom.h = in.denom.v = 1;
    FMOutPtr o = FMSwapFont(&in);
    if (!o) { P("%s null\n", label); return; }
    P("%s err %d handle %d bold %d italic %d ulOffset %d ulShadow %d ulThick %d shadow %d extra %d\n", label, o->errNum, o->fontHandle != NULL,
      o->boldPixels, o->italicPixels, o->ulOffset, o->ulShadow, o->ulThick, o->shadowPixels, o->extra);
    P("  ascent>0 %d descent>0 %d widMax>0 %d leading>=0 %d curStyle %d numer %d/%d denom %d/%d\n", o->ascent > 0, o->descent > 0, o->widMax > 0,
      o->leading >= 0, o->curStyle, o->numer.h, o->numer.v, o->denom.h, o->denom.v);
}

static void classic(void) {
    P("== Fonts\n");
    P("def size %d app font %d sys font %d\n", GetDefFontSize(), GetAppFont(), GetSysFont());
    { Str255 n; GetFontName(GetSysFont(), n); P("sys font name \"%.*s\"", n[0], n + 1); GetFontName(GetAppFont(), n); P(" app font name \"%.*s\"\n", n[0], n + 1); }
    short times = 0, geneva = 0, none = 77;
    GetFNum("\005Times", &times); GetFNum("\006Geneva", &geneva); GetFNum("\014NoSuchFamily", &none);
    P("fnum times %d geneva %d none %d\n", times, geneva, none);
    Boolean a = RealFont(times, 12), b = RealFont(times, 37), c = RealFont(12345, 12), d = RealFont(times, 0), e = RealFont(0, 12);
    P("real times12 %d times37 %d unknown %d size0 %d system %d\n", a, b, c, d, e);
    Boolean preferred = GetOutlinePreferred();
    SetOutlinePreferred(true); a = GetOutlinePreferred(); SetOutlinePreferred(false); b = GetOutlinePreferred();
    P("outline preferred default %d set %d cleared %d\n", preferred, a, b);
    Boolean preserve = GetPreserveGlyph();
    SetPreserveGlyph(true); a = GetPreserveGlyph(); SetPreserveGlyph(false); b = GetPreserveGlyph();
    P("preserve glyph default %d set %d cleared %d\n", preserve, a, b);
    SetOutlinePreferred(true);
    Point one; one.h = one.v = 1;
    Point two; two.h = two.v = 2;
    TextFont(times); TextSize(24); TextFace(0);
    a = IsOutline(one, one); b = IsOutline(two, one);
    TextFont(12345); c = IsOutline(one, one);
    P("isoutline times %d scaled %d unknown %d\n", a, b, c);
    TextFont(times); TextSize(24);
    FMetricRec m; memset(&m, 0, sizeof m);
    FontMetrics(&m);
    FontInfo info; GetFontInfo(&info);
    P("metrics ascent>0 %d descent>0 %d leading>=0 %d widMax>0 %d table %d\n", m.ascent > 0, m.descent > 0, m.leading >= 0, m.widMax > 0, m.wTabHandle != NULL);
    P("metrics round ascent same %d descent same %d\n", ((m.ascent + 0x8000) >> 16) == info.ascent || ((m.ascent + 0xFFFF) >> 16) == info.ascent,
      ((m.descent + 0x8000) >> 16) == info.descent || ((m.descent + 0xFFFF) >> 16) == info.descent);
    if (m.wTabHandle) {
        WidthTable *w = (WidthTable *)*m.wTabHandle;
        long size = GetHandleSize(m.wTabHandle);
        P("width table size %ld struct %ld fID same %d fSize %d face %d aSize %d tabSize %d\n", size, (long)sizeof(WidthTable), w->fID == times, w->fSize, w->face, w->aSize, w->tabSize);
        P("  A>0 %d space>0 %d A matches %d inNumer %d/%d inDenom %d/%d\n", w->tabData['A'] > 0, w->tabData[' '] > 0,
          ((w->tabData['A'] + 0x8000) >> 16) == CharWidth('A'), w->inNumer.h, w->inNumer.v, w->inDenom.h, w->inDenom.v);
    }
    swap("swap plain", times, 24, 0);
    swap("swap bold", times, 24, bold);
    swap("swap italic", times, 24, italic);
    swap("swap underline", times, 24, underline);
    swap("swap shadow", times, 24, shadow);
    swap("swap outline", times, 24, outline);
    swap("swap all", times, 24, bold | italic | underline | outline | shadow | condense | extend);
    { short h = 0; GetFNum("\011Helvetica", &h); swap("swap helvetica bold italic", h, 24, bold | italic); short m = 0; GetFNum("\006Monaco", &m); swap("swap monaco bold italic", m, 12, bold | italic);
      swap("swap condense", times, 24, condense); swap("swap extend", times, 24, extend); swap("swap outline shadow", times, 24, outline | shadow); }
    swap("swap unknown", 12345, 24, 0);
    swap("swap size 0", times, 0, 0);
    short yMax = 99, yMin = 99; Fixed aw[2] = {0, 0}, lsb[2] = {0, 0}; Rect bounds[2]; memset(bounds, 0, sizeof bounds);
    OSErr err = OutlineMetrics(2, "Ag", one, one, &yMax, &yMin, aw, lsb, bounds);
    P("outline metrics err %d yMax>0 %d yMin<0 %d aw A>0 %d g>0 %d\n", err, yMax > 0, yMin < 0, aw[0] > 0, aw[1] > 0);
    P("  A top>bottom %d right>left %d bottom %d top is yMax %d; g bottom is yMin %d top>0 %d\n", bounds[0].top > bounds[0].bottom, bounds[0].right > bounds[0].left,
      bounds[0].bottom, bounds[0].top == yMax || bounds[1].top == yMax, bounds[1].bottom == yMin, bounds[1].top > 0);
    P("  raw yMax %d yMin %d A %d,%d,%d,%d g %d,%d,%d,%d lsb %ld %ld ascent %d descent %d\n", yMax, yMin, bounds[0].top, bounds[0].left, bounds[0].bottom, bounds[0].right,
      bounds[1].top, bounds[1].left, bounds[1].bottom, bounds[1].right, (long)lsb[0], (long)lsb[1], info.ascent, info.descent);
    P("  lsb A matches left %d aw A matches width %d\n", ((lsb[0] + 0x8000) >> 16) == bounds[0].left || (lsb[0] >> 16) == bounds[0].left,
      ((aw[0] + 0x8000) >> 16) == CharWidth('A'));
    err = OutlineMetrics(2, "Ag", one, one, NULL, NULL, NULL, NULL, NULL); P("outline metrics nulls err %d\n", err);
    err = OutlineMetrics(0, "Ag", one, one, &yMax, &yMin, aw, lsb, bounds); P("outline metrics none err %d\n", err);
    SetFScaleDisable(true); SetFScaleDisable(false); SetFractEnable(true);
    short wide = StringWidth("\005Hello"); SetFractEnable(false);
    P("fract width same %d\n", wide == StringWidth("\005Hello"));
}

#ifndef PROBE_CLASSIC
static void carbon(void) {
    P("== Carbon\n");
    SInt16 min = -1; Boolean on = IsAntiAliasedTextEnabled(&min); P("antialias default %d min %d\n", on, min);
    OSStatus s = SetAntiAliasedTextEnabled(false, 9); min = -1; on = IsAntiAliasedTextEnabled(&min); P("antialias off err %d %d min %d\n", (int)s, on, min);
    s = SetAntiAliasedTextEnabled(true, 4); min = -1; on = IsAntiAliasedTextEnabled(&min); P("antialias on err %d %d min %d\n", (int)s, on, min);
    on = IsAntiAliasedTextEnabled(NULL); P("antialias null %d\n", on);
    short times = 0; GetFNum("\005Times", &times);
    TextFont(times); TextSize(24); TextFace(0);
    Rect r = {9, 9, 9, 9}; QDTextBounds(2, "Ag", &r);
    FontInfo info; GetFontInfo(&info);
    P("text bounds top<0 %d left>=0 %d bottom>0 %d right>left %d within ascent %d within width %d\n", r.top < 0, r.left >= 0, r.bottom > 0, r.right > r.left,
      -r.top <= info.ascent, r.right <= TextWidth("Ag", 0, 2) + 2);
    QDTextBounds(0, "Ag", &r); P("text bounds empty %d %d %d %d\n", r.top, r.left, r.bottom, r.right);
    FontInfo fetched; memset(&fetched, 0, sizeof fetched);
    OSErr e = FetchFontInfo(times, 24, 0, &fetched);
    P("fetch err %d same %d\n", e, fetched.ascent == info.ascent && fetched.descent == info.descent && fetched.widMax == info.widMax && fetched.leading == info.leading);
    e = FetchFontInfo(12345, 24, 0, &fetched); P("fetch unknown err %d\n", e);

    FMGeneration g = FMGetGeneration(); P("generation>0 %d same again %d\n", g > 0, g == FMGetGeneration());
    FMFontFamily family = FMGetFontFamilyFromName("\005Times"); P("family from name same %d\n", family == times);
    family = FMGetFontFamilyFromName("\014NoSuchFamily"); P("family from missing name %d\n", family);
    family = FMGetFontFamilyFromName("\005times"); P("family other case same %d\n", family == times);

    FMFontFamilyIterator fi; memset(&fi, 0, sizeof fi);
    s = FMCreateFontFamilyIterator(NULL, NULL, kFMDefaultOptions, &fi); P("family iterator err %d\n", (int)s);
    int count = 0, sawTimes = 0, named = 0; FMFontFamily f = 0; Str255 name;
    while ((s = FMGetNextFontFamily(&fi, &f)) == noErr && count < 5000) {
        count++; if (f == times) sawTimes = 1;
        if (FMGetFontFamilyName(f, name) == noErr && name[0]) named++;
    }
    P("families some %d all named %d saw times %d end err %d\n", count > 3, named == count, sawTimes, (int)s);
    s = FMGetNextFontFamily(&fi, &f); P("family past end err %d\n", (int)s);
    s = FMResetFontFamilyIterator(NULL, NULL, kFMDefaultOptions, &fi); P("family reset err %d\n", (int)s);
    int again = 0; while (FMGetNextFontFamily(&fi, &f) == noErr && again < 5000) again++;
    P("families again same %d\n", again == count);
    s = FMDisposeFontFamilyIterator(&fi); P("family dispose err %d\n", (int)s);
    s = FMCreateFontFamilyIterator(NULL, NULL, kFMGlobalIterationScope, &fi); P("family iterator global err %d\n", (int)s);
    int global = 0; while (FMGetNextFontFamily(&fi, &f) == noErr && global < 5000) global++;
    P("families global same %d\n", global == count);
    FMDisposeFontFamilyIterator(&fi);

    FMFontIterator ti; memset(&ti, 0, sizeof ti);
    s = FMCreateFontIterator(NULL, NULL, kFMDefaultOptions, &ti); P("font iterator err %d\n", (int)s);
    int fontCount = 0; FMFont font = 0, first = 0;
    while ((s = FMGetNextFont(&ti, &font)) == noErr && fontCount < 20000) { if (!fontCount) first = font; fontCount++; }
    P("fonts at least families %d first nonzero %d end err %d\n", fontCount >= count, first != 0, (int)s);
    s = FMResetFontIterator(NULL, NULL, kFMDefaultOptions, &ti); P("font reset err %d\n", (int)s);
    s = FMGetNextFont(&ti, &font); P("font after reset err %d same first %d\n", (int)s, font == first);
    s = FMDisposeFontIterator(&ti); P("font dispose err %d\n", (int)s);

    FMFontFamilyInstanceIterator ii; memset(&ii, 0, sizeof ii);
    s = FMCreateFontFamilyInstanceIterator(times, &ii); P("instance iterator err %d\n", (int)s);
    int instances = 0, plain = 0, bolds = 0, sized = 0; FMFontStyle style = 0; FMFontSize size = 0; FMFont plainFont = 0;
    while ((s = FMGetNextFontFamilyInstance(&ii, &font, &style, &size)) == noErr && instances < 500) {
        instances++; if (style == 0) { plain++; if (size == 0) plainFont = font; } if (style == bold) bolds++; if (size) sized++;
    }
    P("instances some %d plain %d bold %d end err %d\n", instances > 0, plain > 0, bolds > 0, (int)s);
    s = FMResetFontFamilyInstanceIterator(times, &ii); P("instance reset err %d\n", (int)s);
    again = 0; while (FMGetNextFontFamilyInstance(&ii, &font, &style, &size) == noErr && again < 500) again++;
    P("instances again same %d\n", again == instances);
    s = FMDisposeFontFamilyInstanceIterator(&ii); P("instance dispose err %d\n", (int)s);
    s = FMCreateFontFamilyInstanceIterator(12345, &ii); P("instance iterator unknown err %d\n", (int)s);
    if (s == noErr) { s = FMGetNextFontFamilyInstance(&ii, &font, &style, &size); P("instance unknown next err %d\n", (int)s); FMDisposeFontFamilyInstanceIterator(&ii); }

    style = 99; font = 0;
    s = FMGetFontFromFontFamilyInstance(times, 0, &font, &style); P("font of plain err %d nonzero %d intrinsic %d iterated %d\n", (int)s, font != 0, style, plainFont == 0 || font == plainFont);
    FMFont regular = font;
    FMFont heavy = 0; style = 99;
    s = FMGetFontFromFontFamilyInstance(times, bold, &heavy, &style); P("font of bold err %d other %d intrinsic %d\n", (int)s, heavy != regular, style);
    FMGeneration fg = 0;
    s = FMGetFontFamilyGeneration(times, &fg); P("family generation err %d >0 %d\n", (int)s, fg > 0);
    s = FMGetFontFamilyGeneration(12345, &fg); P("family generation unknown err %d\n", (int)s);
    s = FMGetFontGeneration(regular, &fg); P("font generation err %d >0 %d\n", (int)s, fg > 0);
    s = FMGetFontGeneration(0, &fg); P("font generation invalid err %d\n", (int)s);
    FourCharCode format = 0;
    s = FMGetFontFormat(regular, &format); P("format err %d", (int)s); four("", format);
    s = FMGetFontFormat(0, &format); P("format invalid err %d\n", (int)s);
    ByteCount actual = 0; UInt8 directory[2048];
    s = FMGetFontTableDirectory(regular, 0, NULL, &actual); P("directory size err %d >12 %d sixteens %d\n", (int)s, actual > 12, actual >= 12 && (actual - 12) % 16 == 0);
    ByteCount whole = actual; actual = 0; memset(directory, 0, sizeof directory);
    s = FMGetFontTableDirectory(regular, sizeof directory, directory, &actual);
    unsigned tables = directory[4] << 8 | directory[5];
    P("directory err %d same size %d tables match %d\n", (int)s, actual == whole, 12 + tables * 16 == whole);
    actual = 0; s = FMGetFontTableDirectory(regular, 12, directory, &actual); P("directory short err %d actual %ld\n", (int)s, (long)actual);
    s = FMGetFontTableDirectory(0, sizeof directory, directory, &actual); P("directory invalid err %d\n", (int)s);
    UInt8 head[64]; actual = 0;
    s = FMGetFontTable(regular, 'head', 0, 0, NULL, &actual); P("head size err %d %ld\n", (int)s, (long)actual);
    actual = 0; memset(head, 0, sizeof head);
    s = FMGetFontTable(regular, 'head', 0, sizeof head, head, &actual); P("head err %d actual %ld magic %02x%02x%02x%02x\n", (int)s, (long)actual, head[12], head[13], head[14], head[15]);
    actual = 0; memset(head, 0, sizeof head);
    s = FMGetFontTable(regular, 'head', 12, 4, head, &actual); P("head part err %d actual %ld magic %02x%02x%02x%02x\n", (int)s, (long)actual, head[0], head[1], head[2], head[3]);
    actual = 77; s = FMGetFontTable(regular, 'head', 50, 20, head, &actual); P("head past err %d actual %ld\n", (int)s, (long)actual);
    actual = 77; s = FMGetFontTable(regular, 'head', 500, 20, head, &actual); P("head beyond err %d actual %ld\n", (int)s, (long)actual);
    actual = 77; s = FMGetFontTable(regular, 'zzzz', 0, sizeof head, head, &actual); P("missing table err %d actual %ld\n", (int)s, (long)actual);
    s = FMGetFontTable(0, 'head', 0, sizeof head, head, &actual); P("table invalid font err %d\n", (int)s);
    FSSpec spec; memset(&spec, 0, sizeof spec);
    s = FMGetFontContainer(regular, &spec); P("container err %d named %d\n", (int)s, spec.name[0] > 0);
    s = FMGetFontContainer(0, &spec); P("container invalid err %d\n", (int)s);
    FSSpec other; memset(&other, 0, sizeof other);
    s = FMGetFontContainerFromFontFamilyInstance(times, 0, 12, &other);
    P("container of instance err %d same %d\n", (int)s, other.vRefNum == spec.vRefNum && other.parID == spec.parID && !memcmp(other.name, spec.name, spec.name[0] + 1));
    s = FMGetFontContainerFromFontFamilyInstance(12345, 0, 12, &other); P("container of unknown err %d\n", (int)s);
    family = 0; style = 99;
    s = FMGetFontFamilyInstanceFromFont(regular, &family, &style); P("instance of font err %d same family %d style %d\n", (int)s, family == times, style);
    family = 0; style = 99;
    s = FMGetFontFamilyInstanceFromFont(heavy, &family, &style); P("instance of bold err %d same family %d style %d\n", (int)s, family == times, style);
    s = FMGetFontFamilyInstanceFromFont(0, &family, &style); P("instance of invalid err %d\n", (int)s);
    ByteCount resourceSize = 0;
    s = FMGetFontFamilyResource(times, 0, 0, 0, NULL, &resourceSize); P("family resource size err %d >0 %d\n", (int)s, resourceSize > 0);
    if (s == noErr && resourceSize > 0 && resourceSize < 1000000) {
        Ptr buffer = NewPtr(resourceSize); ByteCount got = 0;
        s = FMGetFontFamilyResource(times, 0, 0, resourceSize, buffer, &got);
        P("family resource err %d same size %d id same %d\n", (int)s, got == resourceSize, (short)((UInt8)buffer[2] << 8 | (UInt8)buffer[3]) == times);
        DisposePtr(buffer);
    }
    s = FMGetFontFamilyResource(12345, 0, 0, 0, NULL, &resourceSize); P("family resource unknown err %d\n", (int)s);
    CGFontRef cg = NULL; style = 99;
    s = FMFontGetCGFontRefFromFontFamilyInstance(times, 0, &cg, &style); P("cgfont err %d nonnull %d style %d\n", (int)s, cg != NULL, style);
    cg = NULL;
    s = FMFontGetCGFontRefFromFontFamilyInstance(12345, 0, &cg, &style); P("cgfont unknown err %d nonnull %d\n", (int)s, cg != NULL);
}
#endif

#ifdef PROBE_CLASSIC
int main(void) {
    InitGraf(&qd.thePort); InitFonts(); InitWindows(); InitMenus(); TEInit(); InitDialogs(NULL); InitCursor();
    FSSpec spec;
    FSMakeFSSpec(0, 0, "\017FontManager.txt", &spec);
    FSpDelete(&spec); FSpCreate(&spec, 'ttxt', 'TEXT', smSystemScript);
    FSpOpenDF(&spec, fsRdWrPerm, &out);
    Rect r; SetRect(&r, 40, 60, 300, 200);
    WindowPtr window = NewWindow(NULL, &r, "\005Fonts", true, documentProc, (WindowPtr)-1, false, 0);
    SetPort(window);
    classic();
    FSClose(out);
    return 0;
}
#else
int main(int argc, char **argv) {
    setvbuf(stdout, NULL, _IONBF, 0);
    Rect r; SetRect(&r, 40, 60, 300, 200);
    WindowRef window = NULL;
    CreateNewWindow(kDocumentWindowClass, kWindowStandardDocumentAttributes, &r, &window);
    if (window) SetPortWindowPort(window);
    const char *which = argc > 1 ? argv[1] : "qc";
    if (strchr(which, 'q')) classic();
    if (strchr(which, 'c')) carbon();
    return 0;
}
#endif
