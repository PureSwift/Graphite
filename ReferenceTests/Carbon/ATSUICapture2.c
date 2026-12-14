// A Mac program: lays text out with ATSUI and prints what it measures, where
// the cursor goes, where lines break, what the fonts are called, and how
// styles flatten.
#include <Carbon/Carbon.h>
#include <stdio.h>
#include <string.h>
#define P printf
#define F(x) ((double)(x) / 65536.0)

static ATSUFontID helvetica, times;
static ATSUStyle plain, big;
// "Cafe\u0301 au lait\tmon ami, encore une fois." : a combining accent at 4,
// a tab at 12.
static UniChar text[] = {'C','a','f','e',0x0301,' ','a','u',' ','l','a','i','t','\t','m','o','n',' ','a','m','i',',',' ',
                         'e','n','c','o','r','e',' ','u','n','e',' ','f','o','i','s','.'};
#define LENGTH (sizeof text / sizeof text[0])

static ATSUFontID font_named(const char *name) {
    ATSUFontID font = 77;
    OSStatus s = ATSUFindFontFromName(name, strlen(name), kFontFamilyName, kFontNoPlatformCode, kFontNoScriptCode, kFontNoLanguageCode, &font);
    P("find %s err %d nonzero %d\n", name, (int)s, font != 0 && font != 77);
    return font;
}

static ATSUStyle style(ATSUFontID font, int points, Boolean bold) {
    ATSUStyle style; ATSUCreateStyle(&style);
    Fixed size = Long2Fix(points);
    ATSUAttributeTag tags[3] = {kATSUFontTag, kATSUSizeTag, kATSUQDBoldfaceTag};
    ByteCount sizes[3] = {sizeof font, sizeof size, sizeof bold};
    ATSUAttributeValuePtr values[3] = {&font, &size, &bold};
    OSStatus s = ATSUSetAttributes(style, 3, tags, sizes, values);
    if (s) P("style err %d\n", (int)s);
    return style;
}

static ATSUTextLayout make(ATSUStyle first, ATSUStyle second) {
    ATSUTextLayout layout = NULL;
    UniCharCount lengths[2] = {13, LENGTH - 13}; ATSUStyle styles[2] = {first, second};
    OSStatus s = ATSUCreateTextLayoutWithTextPtr(text, 0, LENGTH, LENGTH, second ? 2 : 1, second ? lengths : (UniCharCount[]){LENGTH}, styles, &layout);
    if (s) P("layout err %d\n", (int)s);
    return layout;
}

static void measure(const char *label, ATSUTextLayout layout, UniCharArrayOffset start, UniCharCount length) {
    ATSUTextMeasurement before = 77, after = 77, ascent = 77, descent = 77;
    OSStatus s = ATSUGetUnjustifiedBounds(layout, start, length, &before, &after, &ascent, &descent);
    P("%s bounds %lu+%lu err %d before %.3f after %.3f ascent %.3f descent %.3f\n", label, (unsigned long)start, (unsigned long)length, (int)s, F(before), F(after), F(ascent), F(descent));
}

static void fonts(void) {
    P("== Fonts\n");
    ItemCount count = 0; OSStatus s = ATSUFontCount(&count); P("count err %d nonzero %d\n", (int)s, count > 0);
    { ATSUFontID ids[4]; ItemCount got = 77; s = ATSUGetFontIDs(ids, 4, &got); P("ids small err %d count same %d\n", (int)s, got == count); }
    helvetica = font_named("Helvetica"); times = font_named("Times"); font_named("No Such Font");
    { ATSUFontID f = 77; s = ATSUFindFontFromName("Helvetica Bold", 14, kFontFullName, kFontNoPlatformCode, kFontNoScriptCode, kFontNoLanguageCode, &f); P("find full Helvetica Bold err %d other %d\n", (int)s, f != helvetica);
      short fond = 77; Style st = 77; s = ATSUFontIDtoFOND(f, &fond, &st); P("bold to FOND err %d family %d style %d\n", (int)s, fond, st); }
    { short fond = 77; Style st = 77; s = ATSUFontIDtoFOND(helvetica, &fond, &st); P("to FOND err %d family %d style %d\n", (int)s, fond, st);
      ATSUFontID back = 77; s = ATSUFONDtoFontID(fond, 0, &back); P("from FOND err %d same %d\n", (int)s, back == helvetica);
      back = 77; s = ATSUFONDtoFontID(fond, bold, &back); P("from FOND bold err %d same %d\n", (int)s, back == helvetica);
      back = 77; s = ATSUFONDtoFontID(20, 0, &back); P("from FOND 20 err %d times %d\n", (int)s, back == times);
      back = 77; s = ATSUFONDtoFontID(12345, 0, &back); P("from FOND 12345 err %d %lu\n", (int)s, (unsigned long)back);
      s = ATSUFontIDtoFOND(0, &fond, &st); P("to FOND 0 err %d\n", (int)s); s = ATSUFontIDtoFOND(0x7FFFFF, &fond, &st); P("to FOND bad err %d\n", (int)s); }
    { ItemCount names = 77, i; s = ATSUCountFontNames(helvetica, &names); P("names err %d count %lu\n", (int)s, (unsigned long)names);
      for (i = 0; i < names && i < 40; i++) {
          char name[256]; ByteCount length = 0; FontNameCode code = 77; FontPlatformCode platform = 77; FontScriptCode script = 77; FontLanguageCode language = 77;
          s = ATSUGetIndFontName(helvetica, i, sizeof name - 1, name, &length, &code, &platform, &script, &language);
          P("  name %lu err %d code %lu platform %lu script %lu language %lu length %lu", (unsigned long)i, (int)s, (unsigned long)code, (unsigned long)platform, (unsigned long)script, (unsigned long)language, (unsigned long)length);
          if (platform == kFontMacintoshPlatform && length < sizeof name) { name[length] = 0; P(" \"%s\"", name); }
          P("\n");
      }
      char name[256]; ByteCount length = 77; ItemCount index = 77;
      s = ATSUFindFontName(helvetica, kFontFullName, kFontMacintoshPlatform, kFontNoScriptCode, kFontNoLanguageCode, sizeof name - 1, name, &length, &index);
      if (!s && length < sizeof name) name[length] = 0; else name[0] = 0;
      P("find full name err %d length %lu index %lu \"%s\"\n", (int)s, (unsigned long)length, (unsigned long)index, name);
      length = 77; s = ATSUFindFontName(helvetica, kFontFamilyName, kFontNoPlatformCode, kFontNoScriptCode, kFontNoLanguageCode, 0, NULL, &length, &index); P("find family length only err %d length %lu index %lu\n", (int)s, (unsigned long)length, (unsigned long)index);
      length = 77; s = ATSUFindFontName(helvetica, 9999, kFontNoPlatformCode, kFontNoScriptCode, kFontNoLanguageCode, sizeof name, name, &length, &index); P("find name 9999 err %d\n", (int)s);
      length = 77; s = ATSUGetIndFontName(helvetica, 9999, sizeof name, name, &length, NULL, NULL, NULL, NULL); P("ind name 9999 err %d\n", (int)s);
      s = ATSUCountFontNames(0, &names); P("names font 0 err %d\n", (int)s); }
    { ItemCount n = 77; s = ATSUCountFontFeatureTypes(helvetica, &n); P("feature types err %d count %lu\n", (int)s, (unsigned long)n);
      ATSUFontFeatureType types[64]; ItemCount got = 77, i; s = ATSUGetFontFeatureTypes(helvetica, 64, types, &got); P("feature types list err %d count %lu:", (int)s, (unsigned long)got); for (i = 0; i < got && i < 64; i++) P(" %d", types[i]); P("\n");
      for (i = 0; i < got && i < 64; i++) { ItemCount sel = 77; s = ATSUCountFontFeatureSelectors(helvetica, types[i], &sel); FontNameCode code = 77; OSStatus t = ATSUGetFontFeatureNameCode(helvetica, types[i], kATSUNoSelector, &code); P("  type %d selectors err %d %lu name err %d code %lu\n", types[i], (int)s, (unsigned long)sel, (int)t, (unsigned long)code); }
      s = ATSUCountFontTracking(helvetica, kATSUStronglyHorizontal, &n); P("tracking err %d count %lu\n", (int)s, (unsigned long)n);
      { Fixed v = 77; FontNameCode code = 77; s = ATSUGetIndFontTracking(helvetica, kATSUStronglyHorizontal, 0, &v, &code); P("tracking 0 err %d\n", (int)s); }
      s = ATSUCountFontVariations(helvetica, &n); P("variations err %d count %lu\n", (int)s, (unsigned long)n);
      { ATSUFontVariationAxis axis = 77; ATSUFontVariationValue lo, hi, def; s = ATSUGetIndFontVariation(helvetica, 0, &axis, &lo, &hi, &def); P("variation 0 err %d\n", (int)s);
        FontNameCode code = 77; s = ATSUGetFontVariationNameCode(helvetica, 'wght', &code); P("variation name err %d\n", (int)s); }
      s = ATSUCountFontInstances(helvetica, &n); P("instances err %d count %lu\n", (int)s, (unsigned long)n);
      { ItemCount got2 = 77; s = ATSUGetFontInstance(helvetica, 0, 0, NULL, NULL, &got2); P("instance 0 err %d\n", (int)s); FontNameCode code = 77; s = ATSUGetFontInstanceNameCode(helvetica, 0, &code); P("instance name err %d\n", (int)s); }
      s = ATSUCountFontFeatureTypes(0, &n); P("feature types font 0 err %d\n", (int)s); }
}

static void glyphs(void) {
    P("== Glyphs\n");
    ATSCurveType type = 77; OSStatus s = ATSUGetNativeCurveType(plain, &type); P("curve type err %d %d\n", (int)s, (int)type);
    ATSUTextLayout layout = make(plain, NULL);
    ByteCount size = 0; s = ATSUGetGlyphInfo(layout, 0, LENGTH, &size, NULL); P("glyph info size err %d %lu\n", (int)s, (unsigned long)size);
    static char buffer[8192]; ATSUGlyphInfoArray *info = (ATSUGlyphInfoArray *)buffer; size = sizeof buffer;
    s = ATSUGetGlyphInfo(layout, 0, LENGTH, &size, info); P("glyph info err %d size %lu same layout %d glyphs %lu\n", (int)s, (unsigned long)size, info->layout == layout, (unsigned long)info->numGlyphs);
    { ItemCount i; for (i = 0; i < info->numGlyphs && i < 60; i++) { ATSUGlyphInfo *g = &info->glyphs[i];
        P("  %lu char %lu flags %08lx style %s deltaY %.2f idealX %.3f screenX %d caretX %d glyph %s\n", (unsigned long)i, (unsigned long)g->charIndex, (unsigned long)g->layoutFlags, g->style == plain ? "plain" : g->style ? "other" : "null", g->deltaY, g->idealX, g->screenX, g->caretX, g->glyphID == 0xFFFF ? "deleted" : g->glyphID ? "some" : "0"); } }
    size = 20; s = ATSUGetGlyphInfo(layout, 0, LENGTH, &size, info); P("glyph info small err %d size %lu\n", (int)s, (unsigned long)size);
    { GlyphID ids[2] = {info->glyphs[0].glyphID, info->glyphs[1].glyphID}; ATSGlyphIdealMetrics m[2];
      size = sizeof buffer; ATSUGetGlyphInfo(layout, 0, LENGTH, &size, info); ids[0] = info->glyphs[0].glyphID; ids[1] = info->glyphs[1].glyphID;
      s = ATSUGlyphGetIdealMetrics(plain, 2, ids, sizeof(GlyphID), m); P("ideal err %d", (int)s);
      int i; for (i = 0; i < 2; i++) P(" | advance %.3f,%.3f side %.3f,%.3f other %.3f,%.3f", m[i].advance.x, m[i].advance.y, m[i].sideBearing.x, m[i].sideBearing.y, m[i].otherSideBearing.x, m[i].otherSideBearing.y); P("\n");
      ATSGlyphScreenMetrics sm; s = ATSUGlyphGetScreenMetrics(plain, 1, ids, sizeof(GlyphID), true, true, &sm);
      P("screen err %d advance %.3f,%.3f width %lu height %lu topLeft %.3f,%.3f side %.3f,%.3f other %.3f,%.3f\n", (int)s, sm.deviceAdvance.x, sm.deviceAdvance.y, (unsigned long)sm.width, (unsigned long)sm.height, sm.topLeft.x, sm.topLeft.y, sm.sideBearing.x, sm.sideBearing.y, sm.otherSideBearing.x, sm.otherSideBearing.y);
      ByteCount pathSize = 0; s = ATSUGlyphGetCurvePaths(plain, ids[0], &pathSize, NULL); P("curve paths size err %d %lu\n", (int)s, (unsigned long)pathSize);
      static char paths[16384]; pathSize = sizeof paths; s = ATSUGlyphGetCurvePaths(plain, ids[0], &pathSize, (ATSUCurvePaths *)paths); P("curve paths err %d size %lu contours %lu", (int)s, (unsigned long)pathSize, (unsigned long)((ATSUCurvePaths *)paths)->contours);
      if (!s) { ATSUCurvePath *c = ((ATSUCurvePaths *)paths)->contour; P(" first vectors %lu bits %08lx", (unsigned long)c->vectors, (unsigned long)c->controlBits[0]); } P("\n"); }
    ATSUDisposeTextLayout(layout);
}

static void layouts(void) {
    P("== Measuring\n");
    ATSUTextLayout layout = make(plain, NULL), two = make(plain, big);
    measure("plain", layout, 0, LENGTH); measure("plain", layout, kATSUFromTextBeginning, kATSUToTextEnd); measure("plain", layout, 0, 4); measure("plain", layout, 0, 5); measure("plain", layout, 4, 1); measure("plain", layout, 13, 1); measure("plain", layout, 12, 2); measure("plain", layout, 0, 0); measure("plain", layout, 30, 20);
    measure("two", two, 0, LENGTH); measure("two", two, 0, 13); measure("two", two, 13, LENGTH - 13);
    { ATSUTextMeasurement before = 77, after = 77, ascent = 77, descent = 77; OSStatus s = ATSUMeasureText(layout, 0, LENGTH, &before, &after, &ascent, &descent); P("measure text err %d before %.3f after %.3f ascent %.3f descent %.3f\n", (int)s, F(before), F(after), F(ascent), F(descent)); }
    { Rect r; OSStatus s = ATSUMeasureTextImage(layout, 0, LENGTH, 0, 0, &r); P("image err %d %d %d %d %d\n", (int)s, r.top, r.left, r.bottom, r.right); }
    { ATSTrapezoid t[8]; ItemCount n = 77; OSStatus s; int type;
      for (type = 0; type <= 2; type++) { s = ATSUGetGlyphBounds(layout, 0, 0, 0, 5, type, 8, t, &n); P("glyph bounds type %d err %d count %lu", type, (int)s, (unsigned long)n);
        if (!s && n) P(" ul %.3f,%.3f ur %.3f,%.3f lr %.3f,%.3f ll %.3f,%.3f", F(t[0].upperLeft.x), F(t[0].upperLeft.y), F(t[0].upperRight.x), F(t[0].upperRight.y), F(t[0].lowerRight.x), F(t[0].lowerRight.y), F(t[0].lowerLeft.x), F(t[0].lowerLeft.y)); P("\n"); }
      s = ATSUGetGlyphBounds(layout, Long2Fix(10), Long2Fix(20), 0, 5, kATSUseFractionalOrigins, 8, t, &n); P("glyph bounds at 10,20 err %d count %lu ul %.3f,%.3f lr %.3f,%.3f\n", (int)s, (unsigned long)n, F(t[0].upperLeft.x), F(t[0].upperLeft.y), F(t[0].lowerRight.x), F(t[0].lowerRight.y));
      s = ATSUGetGlyphBounds(two, 0, 0, 10, 6, kATSUseFractionalOrigins, 8, t, &n); P("glyph bounds across runs err %d count %lu\n", (int)s, (unsigned long)n);
      s = ATSUGetGlyphBounds(layout, 0, 0, 0, LENGTH, kATSUseFractionalOrigins, 0, NULL, &n); P("glyph bounds count only err %d count %lu\n", (int)s, (unsigned long)n); }

    P("== Positions\n");
    { UniCharArrayOffset o; for (o = 0; o <= LENGTH; o++) { ATSUCaret main, second; Boolean split = 77;
        OSStatus s = ATSUOffsetToPosition(layout, o, true, &main, &second, &split);
        P("  offset %lu err %d x %.3f y %.3f dx %.3f dy %.3f split %d", (unsigned long)o, (int)s, F(main.fX), F(main.fY), F(main.fDeltaX), F(main.fDeltaY), split);
        s = ATSUOffsetToPosition(layout, o, false, &main, &second, &split); P(" | trailing err %d x %.3f\n", (int)s, F(main.fX)); }
      ATSUCaret main, second; Boolean split; OSStatus s = ATSUOffsetToPosition(layout, LENGTH + 1, true, &main, &second, &split); P("offset past end err %d\n", (int)s);
      s = ATSUOffsetToCursorPosition(layout, 4, true, kATSUByCharacter, &main, &second, &split); P("cursor position at accent by character err %d x %.3f\n", (int)s, F(main.fX));
      s = ATSUOffsetToCursorPosition(layout, 4, true, kATSUByCluster, &main, &second, &split); P("cursor position at accent by cluster err %d x %.3f\n", (int)s, F(main.fX));
      s = ATSUOffsetToPosition(two, 13, true, &main, &second, &split); P("two at 13 err %d x %.3f y %.3f dy %.3f\n", (int)s, F(main.fX), F(main.fY), F(main.fDeltaY)); }
    { int x; for (x = -10; x <= 260; x += 7) { UniCharArrayOffset primary = 0, secondary = 77; Boolean leading = 77;
        OSStatus s = ATSUPositionToOffset(layout, Long2Fix(x), 0, &primary, &leading, &secondary);
        P("  x %d err %d offset %lu leading %d secondary %lu\n", x, (int)s, (unsigned long)primary, leading, (unsigned long)secondary); }
      UniCharArrayOffset primary = 0, secondary; Boolean leading; OSStatus s = ATSUPositionToOffset(layout, Long2Fix(30), Long2Fix(100), &primary, &leading, &secondary); P("x 30 y 100 err %d offset %lu\n", (int)s, (unsigned long)primary);
      primary = 0; s = ATSUPositionToCursorOffset(layout, Long2Fix(30), 0, kATSUByWord, &primary, &leading, &secondary); P("x 30 by word err %d offset %lu leading %d\n", (int)s, (unsigned long)primary, leading); }

    P("== Cursor\n");
    { ATSUCursorMovementType types[4] = {kATSUByCharacter, kATSUByTypographicCluster, kATSUByWord, kATSUByCharacterCluster}; int t;
      for (t = 0; t < 4; t++) { UniCharArrayOffset o, n; OSStatus s;
        P("type %d next:", types[t]); for (o = 0; o <= LENGTH; o++) { n = 77; s = ATSUNextCursorPosition(layout, o, types[t], &n); if (s) P(" %lu:err%d", (unsigned long)o, (int)s); else P(" %lu", (unsigned long)n); } P("\n");
        P("type %d previous:", types[t]); for (o = 0; o <= LENGTH; o++) { n = 77; s = ATSUPreviousCursorPosition(layout, o, types[t], &n); if (s) P(" %lu:err%d", (unsigned long)o, (int)s); else P(" %lu", (unsigned long)n); } P("\n");
        P("type %d right:", types[t]); for (o = 0; o <= LENGTH; o += 3) { n = 77; s = ATSURightwardCursorPosition(layout, o, types[t], &n); if (s) P(" %lu:err%d", (unsigned long)o, (int)s); else P(" %lu", (unsigned long)n); } P("\n");
        P("type %d left:", types[t]); for (o = 0; o <= LENGTH; o += 3) { n = 77; s = ATSULeftwardCursorPosition(layout, o, types[t], &n); if (s) P(" %lu:err%d", (unsigned long)o, (int)s); else P(" %lu", (unsigned long)n); } P("\n"); }
      UniCharArrayOffset n = 77; OSStatus s = ATSUNextCursorPosition(layout, LENGTH + 5, kATSUByCharacter, &n); P("next past end err %d %lu\n", (int)s, (unsigned long)n);
      s = ATSUNextCursorPosition(layout, 0, 9, &n); P("next bad type err %d %lu\n", (int)s, (unsigned long)n); }

    P("== Lines\n");
    { int width; for (width = 20; width <= 200; width += 30) { UniCharArrayOffset br = 77; OSStatus s = ATSUBreakLine(layout, 0, Long2Fix(width), false, &br); P("break at width %d err %d offset %lu\n", width, (int)s, (unsigned long)br); }
      UniCharArrayOffset br = 77; OSStatus s = ATSUBreakLine(layout, 0, Long2Fix(3), false, &br); P("break at width 3 err %d offset %lu\n", (int)s, (unsigned long)br);
      s = ATSUBreakLine(layout, 0, kATSUUseLineControlWidth, false, &br); P("break at line control width (none) err %d offset %lu\n", (int)s, (unsigned long)br);
      s = ATSUBreakLine(layout, 14, Long2Fix(50), false, &br); P("break from 14 width 50 err %d offset %lu\n", (int)s, (unsigned long)br);
      ItemCount count = 77; UniCharArrayOffset breaks[16]; ItemCount i;
      s = ATSUGetSoftLineBreaks(layout, kATSUFromTextBeginning, kATSUToTextEnd, 16, breaks, &count); P("soft breaks none err %d count %lu\n", (int)s, (unsigned long)count);
      s = ATSUBreakLine(layout, 0, Long2Fix(80), true, &br); P("break and keep err %d offset %lu\n", (int)s, (unsigned long)br);
      s = ATSUGetSoftLineBreaks(layout, kATSUFromTextBeginning, kATSUToTextEnd, 16, breaks, &count); P("soft breaks err %d count %lu:", (int)s, (unsigned long)count); for (i = 0; i < count && i < 16; i++) P(" %lu", (unsigned long)breaks[i]); P("\n");
      s = ATSUBatchBreakLines(layout, kATSUFromTextBeginning, kATSUToTextEnd, Long2Fix(80), &count); P("batch 80 err %d count %lu\n", (int)s, (unsigned long)count);
      s = ATSUGetSoftLineBreaks(layout, kATSUFromTextBeginning, kATSUToTextEnd, 16, breaks, &count); P("soft breaks err %d count %lu:", (int)s, (unsigned long)count); for (i = 0; i < count && i < 16; i++) P(" %lu", (unsigned long)breaks[i]); P("\n");
      measure("line 0", layout, 0, breaks[0]);
      { ATSUCaret main, second; Boolean split; s = ATSUOffsetToPosition(layout, breaks[0] + 1, true, &main, &second, &split); P("after break offset %lu err %d x %.3f y %.3f\n", (unsigned long)breaks[0] + 1, (int)s, F(main.fX), F(main.fY)); }
      { UniCharArrayOffset primary = 0, secondary; Boolean leading; s = ATSUPositionToOffset(layout, Long2Fix(5), Long2Fix(20), &primary, &leading, &secondary); P("x 5 y 20 after batch err %d offset %lu\n", (int)s, (unsigned long)primary); }
      s = ATSUGetSoftLineBreaks(layout, kATSUFromTextBeginning, kATSUToTextEnd, 1, breaks, &count); P("soft breaks small err %d count %lu\n", (int)s, (unsigned long)count);
      s = ATSUGetSoftLineBreaks(layout, 0, 10, 16, breaks, &count); P("soft breaks in 0+10 err %d count %lu\n", (int)s, (unsigned long)count);
      s = ATSUBatchBreakLines(layout, kATSUFromTextBeginning, kATSUToTextEnd, Long2Fix(140), &count); P("batch 140 err %d count %lu\n", (int)s, (unsigned long)count);
      s = ATSUGetSoftLineBreaks(layout, kATSUFromTextBeginning, kATSUToTextEnd, 16, breaks, &count); P("soft breaks err %d count %lu:", (int)s, (unsigned long)count); for (i = 0; i < count && i < 16; i++) P(" %lu", (unsigned long)breaks[i]); P("\n");
      s = ATSUClearSoftLineBreaks(layout, kATSUFromTextBeginning, kATSUToTextEnd); P("clear breaks err %d\n", (int)s);
      s = ATSUGetSoftLineBreaks(layout, kATSUFromTextBeginning, kATSUToTextEnd, 16, breaks, &count); P("soft breaks err %d count %lu\n", (int)s, (unsigned long)count);
      s = ATSUSetSoftLineBreak(layout, 10); P("set break 10 err %d\n", (int)s); s = ATSUSetSoftLineBreak(layout, 25); P("set break 25 err %d\n", (int)s); s = ATSUSetSoftLineBreak(layout, 10); P("set break 10 again err %d\n", (int)s);
      s = ATSUSetSoftLineBreak(layout, 0); P("set break 0 err %d\n", (int)s); s = ATSUSetSoftLineBreak(layout, LENGTH); P("set break at end err %d\n", (int)s); s = ATSUSetSoftLineBreak(layout, LENGTH + 3); P("set break past end err %d\n", (int)s);
      s = ATSUGetSoftLineBreaks(layout, kATSUFromTextBeginning, kATSUToTextEnd, 16, breaks, &count); P("soft breaks err %d count %lu:", (int)s, (unsigned long)count); for (i = 0; i < count && i < 16; i++) P(" %lu", (unsigned long)breaks[i]); P("\n");
      s = ATSUClearSoftLineBreaks(layout, 5, 10); P("clear 5+10 err %d\n", (int)s); s = ATSUGetSoftLineBreaks(layout, kATSUFromTextBeginning, kATSUToTextEnd, 16, breaks, &count); P("soft breaks count %lu:", (unsigned long)count); for (i = 0; i < count && i < 16; i++) P(" %lu", (unsigned long)breaks[i]); P("\n");
      s = ATSUTextInserted(layout, 2, 0); P("inserted nothing err %d\n", (int)s); s = ATSUGetSoftLineBreaks(layout, kATSUFromTextBeginning, kATSUToTextEnd, 16, breaks, &count); P("soft breaks after inserting count %lu\n", (unsigned long)count);
      s = ATSUSetTextPointerLocation(layout, text, 0, LENGTH, LENGTH); s = ATSUGetSoftLineBreaks(layout, kATSUFromTextBeginning, kATSUToTextEnd, 16, breaks, &count); P("soft breaks after setting text count %lu\n", (unsigned long)count); }

    P("== Highlight\n");
    { RgnHandle region = NewRgn(); OSStatus s = ATSUGetTextHighlight(layout, 0, Long2Fix(20), 0, 5, region); Rect r; GetRegionBounds(region, &r); P("highlight 0+5 at 0,20 err %d %d %d %d %d\n", (int)s, r.top, r.left, r.bottom, r.right);
      s = ATSUGetTextHighlight(layout, Long2Fix(10), Long2Fix(20), 5, 8, region); GetRegionBounds(region, &r); P("highlight 5+8 at 10,20 err %d %d %d %d %d\n", (int)s, r.top, r.left, r.bottom, r.right);
      s = ATSUGetTextHighlight(two, 0, Long2Fix(20), 0, LENGTH, region); GetRegionBounds(region, &r); P("highlight two err %d %d %d %d %d\n", (int)s, r.top, r.left, r.bottom, r.right);
      s = ATSUGetTextHighlight(layout, 0, 0, 3, 0, region); GetRegionBounds(region, &r); P("highlight empty err %d %d %d %d %d empty %d\n", (int)s, r.top, r.left, r.bottom, r.right, EmptyRgn(region));
      ATSUUnhighlightData data; memset(&data, 0, sizeof data); data.dataType = kATSUBackgroundColor; s = ATSUSetHighlightingMethod(layout, kRedrawHighlighting, &data); P("highlighting method redraw err %d\n", (int)s);
      s = ATSUSetHighlightingMethod(layout, kInvertHighlighting, NULL); P("highlighting method invert err %d\n", (int)s);
      DisposeRgn(region); }
    ATSUDisposeTextLayout(layout); ATSUDisposeTextLayout(two);
}

static void flattening(void) {
    P("== Flattening\n");
    ATSUStyleRunInfo runs[2] = {{13, 0}, {LENGTH - 13, 1}}; ATSUStyle styles[2] = {plain, big};
    ByteCount size = 77; OSStatus s = ATSUFlattenStyleRunsToStream(kATSUDataStreamUnicodeStyledText, kATSUFlattenOptionNoOptionsMask, 2, runs, 2, styles, 0, NULL, &size);
    P("flatten size err %d %lu\n", (int)s, (unsigned long)size);
    static unsigned char stream[4096]; ByteCount actual = 77;
    s = ATSUFlattenStyleRunsToStream(kATSUDataStreamUnicodeStyledText, kATSUFlattenOptionNoOptionsMask, 2, runs, 2, styles, sizeof stream, stream, &actual);
    P("flatten err %d %lu:", (int)s, (unsigned long)actual); { ByteCount i; for (i = 0; i < actual && i < 512; i++) { if (i % 32 == 0) P("\n  "); P("%02x", stream[i]); } } P("\n");
    { ATSUStyle empty; ATSUCreateStyle(&empty); ATSUStyleRunInfo one = {5, 0}; ByteCount n = 77; s = ATSUFlattenStyleRunsToStream(kATSUDataStreamUnicodeStyledText, 0, 1, &one, 1, &empty, sizeof stream, stream, &n);
      P("flatten empty style err %d %lu:", (int)s, (unsigned long)n); { ByteCount i; for (i = 0; i < n && i < 256; i++) { if (i % 32 == 0) P("\n  "); P("%02x", stream[i]); } } P("\n"); ATSUDisposeStyle(empty);
      s = ATSUFlattenStyleRunsToStream(kATSUDataStreamUnicodeStyledText, kATSUFlattenOptionNoOptionsMask, 2, runs, 2, styles, sizeof stream, stream, &actual); }
    { ItemCount runCount = 77, styleCount = 77; s = ATSUUnflattenStyleRunsFromStream(kATSUDataStreamUnicodeStyledText, kATSUUnFlattenOptionNoOptionsMask, actual, stream, 0, 0, NULL, NULL, &runCount, &styleCount);
      P("unflatten counts err %d runs %lu styles %lu\n", (int)s, (unsigned long)runCount, (unsigned long)styleCount);
      ATSUStyleRunInfo got[4]; ATSUStyle made[4] = {0}; ItemCount i;
      for (i = 0; i < 4; i++) ATSUCreateStyle(&made[i]);
      s = ATSUUnflattenStyleRunsFromStream(kATSUDataStreamUnicodeStyledText, kATSUUnFlattenOptionNoOptionsMask, actual, stream, 4, 4, got, made, &runCount, &styleCount);
      P("unflatten err %d runs %lu styles %lu:", (int)s, (unsigned long)runCount, (unsigned long)styleCount); for (i = 0; i < runCount && i < 4; i++) P(" %lu/%lu", (unsigned long)got[i].runLength, (unsigned long)got[i].styleObjectIndex); P("\n");
      for (i = 0; i < styleCount && i < 4; i++) { ATSUStyleComparison c = 77; ATSUCompareStyles(made[i], styles[i], &c); ItemCount n = 77; ATSUGetAllAttributes(made[i], NULL, 0, &n); P("  style %lu compare %d attributes %lu\n", (unsigned long)i, (int)c, (unsigned long)n); }
      s = ATSUUnflattenStyleRunsFromStream(kATSUDataStreamUnicodeStyledText, 0, 10, stream, 4, 4, got, made, &runCount, &styleCount); P("unflatten short err %d\n", (int)s);
      s = ATSUUnflattenStyleRunsFromStream('xxxx', 0, actual, stream, 4, 4, got, made, &runCount, &styleCount); P("unflatten other format err %d\n", (int)s);
      s = ATSUFlattenStyleRunsToStream('xxxx', 0, 2, runs, 2, styles, sizeof stream, stream, &actual); P("flatten other format err %d\n", (int)s);
      s = ATSUFlattenStyleRunsToStream(kATSUDataStreamUnicodeStyledText, 0, 2, runs, 2, styles, 10, stream, &actual); P("flatten small buffer err %d %lu\n", (int)s, (unsigned long)actual);
      for (i = 0; i < 4; i++) ATSUDisposeStyle(made[i]); }
    { Handle h = NewHandle(0); s = ATSUCopyToHandle(big, h); Size n = GetHandleSize(h); P("copy to handle err %d size %ld:", (int)s, (long)n);
      { long i; for (i = 0; i < n && i < 512; i++) { if (i % 32 == 0) P("\n  "); P("%02x", (unsigned char)(*h)[i]); } } P("\n");
      ATSUStyle pasted; ATSUCreateStyle(&pasted); s = ATSUPasteFromHandle(pasted, h); ATSUStyleComparison c = 77; ATSUCompareStyles(pasted, big, &c); P("paste err %d compare %d\n", (int)s, (int)c);
      { Fixed sz = 0; ByteCount a; ATSUGetAttribute(pasted, kATSUSizeTag, sizeof sz, &sz, &a); P("  pasted size %.1f\n", F(sz)); }
      SetHandleSize(h, 3); s = ATSUPasteFromHandle(pasted, h); P("paste short err %d\n", (int)s);
      Handle e = NewHandle(0); ATSUStyle empty; ATSUCreateStyle(&empty); s = ATSUCopyToHandle(empty, e); P("copy empty to handle err %d size %ld\n", (int)s, (long)GetHandleSize(e));
      s = ATSUCopyToHandle(big, NULL); P("copy to null err %d\n", (int)s);
      DisposeHandle(h); DisposeHandle(e); ATSUDisposeStyle(pasted); ATSUDisposeStyle(empty); }
}

int main(int argc, char **argv) {
    setvbuf(stdout, NULL, _IONBF, 0);
    const char *which = argc > 1 ? argv[1] : "fglx";
    fonts();
    plain = style(helvetica, 12, false); big = style(times, 18, true);
    if (strchr(which, 'g')) glyphs();
    if (strchr(which, 'l')) layouts();
    if (strchr(which, 'x')) flattening();
    return 0;
}
