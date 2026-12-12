// A Mac program: exercises ATSUI's styles and text layouts and prints what they answer.
#include <Carbon/Carbon.h>
#include <stdio.h>
#include <string.h>
#define P printf

static void hex(const void *bytes, long count) {
    const unsigned char *b = bytes; long i;
    for (i = 0; i < count && i < 40; i++) printf("%02x", b[i]);
}

// A tag's value in a style: the error, the size, and the bytes.
static void attribute(ATSUStyle style, ATSUAttributeTag tag) {
    unsigned char value[64]; ByteCount actual = 77; memset(value, 0xEE, sizeof value);
    OSStatus s = ATSUGetAttribute(style, tag, sizeof value, value, &actual);
    P("  tag %lu err %d size %ld ", (unsigned long)tag, (int)s, (long)actual);
    if (actual <= sizeof value && tag != kATSUFontTag) hex(value, actual); else if (tag == kATSUFontTag) P("font nonzero %d", *(ATSUFontID *)value != 0);
    P("\n");
}

static void control(ATSUTextLayout layout, ATSUAttributeTag tag) {
    unsigned char value[64]; ByteCount actual = 77; memset(value, 0xEE, sizeof value);
    OSStatus s = ATSUGetLayoutControl(layout, tag, sizeof value, value, &actual);
    P("  control %lu err %d size %ld ", (unsigned long)tag, (int)s, (long)actual);
    if (actual <= sizeof value && tag != kATSULineFontFallbacksTag && tag != kATSULineTextLocatorTag) hex(value, actual);
    P("\n");
}

static void all(const char *label, ATSUStyle style) {
    ATSUAttributeInfo info[80]; ItemCount count = 77, i;
    OSStatus s = ATSUGetAllAttributes(style, info, 80, &count);
    P("%s all err %d count %lu:", label, (int)s, (unsigned long)count);
    for (i = 0; i < count && i < 80; i++) P(" %lu/%lu", (unsigned long)info[i].fTag, (unsigned long)info[i].fValueSize);
    P("\n");
}

static void set(ATSUStyle style, ATSUAttributeTag tag, ByteCount size, const void *value, const char *label) {
    ATSUAttributeValuePtr pointer = (ATSUAttributeValuePtr)value;
    OSStatus s = ATSUSetAttributes(style, 1, &tag, &size, &pointer);
    P("set %s err %d\n", label, (int)s);
}

static void compare(const char *label, ATSUStyle a, ATSUStyle b) {
    ATSUStyleComparison c = 77; OSStatus s = ATSUCompareStyles(a, b, &c);
    P("compare %s err %d %d\n", label, (int)s, (int)c);
}

static void styles(void) {
    P("== Styles\n");
    ATSUStyle style = NULL, other = NULL, copy = NULL; OSStatus s; Boolean flag; ATSUAttributeTag tag;
    s = ATSUCreateStyle(&style); P("create err %d nonnull %d\n", (int)s, style != NULL);
    s = ATSUStyleIsEmpty(style, &flag); P("new empty err %d %d\n", (int)s, flag);
    all("new", style);
    P("defaults\n");
    for (tag = 256; tag <= 299; tag++) attribute(style, tag);
    attribute(style, 1); attribute(style, 255); attribute(style, 300); attribute(style, 40000);
    { ByteCount actual = 77; s = ATSUGetAttribute(style, kATSUSizeTag, 0, NULL, &actual); P("size query null err %d size %ld\n", (int)s, (long)actual);
      Fixed f = 0; actual = 77; s = ATSUGetAttribute(style, kATSUSizeTag, 2, &f, &actual); P("size query short err %d size %ld\n", (int)s, (long)actual); }

    Fixed size = Long2Fix(24); set(style, kATSUSizeTag, sizeof size, &size, "size 24");
    Boolean yes = true; set(style, kATSUQDBoldfaceTag, sizeof yes, &yes, "bold");
    RGBColor red = {0xFFFF, 0x1111, 0x2222}; set(style, kATSUColorTag, sizeof red, &red, "color");
    attribute(style, kATSUSizeTag); attribute(style, kATSUQDBoldfaceTag); attribute(style, kATSUColorTag); attribute(style, kATSURGBAlphaColorTag);
    all("after three", style);
    s = ATSUStyleIsEmpty(style, &flag); P("set empty err %d %d\n", (int)s, flag);
    { short wrong = 5; set(style, kATSUSizeTag, sizeof wrong, &wrong, "size wrong size"); attribute(style, kATSUSizeTag); }
    { long v = 1; set(style, 40000, sizeof v, &v, "app tag 40000"); attribute(style, 40000); set(style, 300, sizeof v, &v, "tag 300"); set(style, 1, sizeof v, &v, "line tag 1 on style"); set(style, 0, sizeof v, &v, "tag 0"); }
    { char big[12] = "hello world"; set(style, 50000, sizeof big, big, "app tag 12 bytes"); attribute(style, 50000); set(style, 50000, 3, big, "app tag again 3 bytes"); attribute(style, 50000); }
    all("with app tags", style);
    { ATSUAttributeTag tags[2] = {kATSUSizeTag, kATSUQDItalicTag}; ByteCount sizes[2] = {sizeof(Fixed), sizeof(Boolean)}; Fixed nine = Long2Fix(9); ATSUAttributeValuePtr values[2] = {&nine, &yes};
      s = ATSUSetAttributes(style, 2, tags, sizes, values); P("set two err %d\n", (int)s); attribute(style, kATSUSizeTag); attribute(style, kATSUQDItalicTag);
      s = ATSUSetAttributes(style, 0, NULL, NULL, NULL); P("set none err %d\n", (int)s);
      s = ATSUSetAttributes(NULL, 2, tags, sizes, values); P("set null style err %d\n", (int)s);
      values[1] = NULL; s = ATSUSetAttributes(style, 2, tags, sizes, values); P("set null value err %d\n", (int)s); }
    { ATSUAttributeInfo info[2]; ItemCount count = 77; s = ATSUGetAllAttributes(style, info, 2, &count); P("all small buffer err %d count %lu\n", (int)s, (unsigned long)count);
      count = 77; s = ATSUGetAllAttributes(style, NULL, 0, &count); P("all null buffer err %d count %lu\n", (int)s, (unsigned long)count); }

    s = ATSUCreateAndCopyStyle(style, &copy); P("copy err %d nonnull %d other %d\n", (int)s, copy != NULL, copy != style);
    all("copy", copy);
    compare("copy", style, copy);
    s = ATSUCreateStyle(&other); compare("set vs new", style, other); compare("new vs set", other, style);
    { ATSUStyle another = NULL; ATSUCreateStyle(&another); compare("new vs new", other, another);
      Fixed twelve = Long2Fix(12); set(another, kATSUSizeTag, sizeof twelve, &twelve, "size 12 (the default?)"); compare("new vs explicit default", other, another);
      s = ATSUStyleIsEmpty(another, &flag); P("explicit default empty %d\n", flag); all("explicit default", another);
      Fixed ten = Long2Fix(10); set(another, kATSUSizeTag, sizeof ten, &ten, "size 10"); set(other, kATSUQDItalicTag, sizeof yes, &yes, "italic on other"); compare("disjoint", other, another);
      ATSUDisposeStyle(another); }
    compare("null", style, NULL);

    // Copy, overwrite, underwrite.
    { ATSUStyle a = NULL, b = NULL; ATSUCreateStyle(&a); ATSUCreateStyle(&b);
      Fixed s10 = Long2Fix(10), s20 = Long2Fix(20);
      set(a, kATSUSizeTag, sizeof s10, &s10, "a size 10"); set(a, kATSUQDBoldfaceTag, sizeof yes, &yes, "a bold");
      set(b, kATSUSizeTag, sizeof s20, &s20, "b size 20"); set(b, kATSUQDItalicTag, sizeof yes, &yes, "b italic");
      ATSUSetStyleRefCon(a, 111); ATSUSetStyleRefCon(b, 222);
      s = ATSUOverwriteAttributes(a, b); P("overwrite err %d\n", (int)s); all("b overwritten", b); attribute(b, kATSUSizeTag);
      { URefCon r = 0; ATSUGetStyleRefCon(b, &r); P("b refcon after overwrite %lu\n", (unsigned long)r); }
      set(b, kATSUSizeTag, sizeof s20, &s20, "b size 20"); { ATSUAttributeTag clear = kATSUQDBoldfaceTag; s = ATSUClearAttributes(b, 1, &clear); P("clear bold err %d\n", (int)s); all("b cleared bold", b); s = ATSUClearAttributes(b, 1, &clear); P("clear bold again err %d\n", (int)s); clear = 40001; s = ATSUClearAttributes(b, 1, &clear); P("clear unset app tag err %d\n", (int)s); }
      s = ATSUUnderwriteAttributes(a, b); P("underwrite err %d\n", (int)s); all("b underwritten", b); attribute(b, kATSUSizeTag);
      s = ATSUCopyAttributes(a, b); P("copy attributes err %d\n", (int)s); all("b copied", b); attribute(b, kATSUSizeTag);
      { URefCon r = 0; ATSUGetStyleRefCon(b, &r); P("b refcon after copy %lu\n", (unsigned long)r); }
      s = ATSUClearAttributes(b, kATSUClearAll, NULL); P("clear all err %d\n", (int)s); all("b clear all", b);
      set(b, kATSUSizeTag, sizeof s20, &s20, "b size 20"); ATSUFontFeatureType type = 1; ATSUFontFeatureSelector selector = 2; s = ATSUSetFontFeatures(b, 1, &type, &selector); P("set feature err %d\n", (int)s);
      s = ATSUStyleIsEmpty(b, &flag); P("with feature empty %d\n", flag);
      s = ATSUClearStyle(b); P("clear style err %d\n", (int)s); all("b clear style", b); s = ATSUStyleIsEmpty(b, &flag); P("cleared empty %d\n", flag);
      { URefCon r = 0; ATSUGetStyleRefCon(b, &r); P("b refcon after clear style %lu\n", (unsigned long)r); }
      ATSUDisposeStyle(a); ATSUDisposeStyle(b); }
    { URefCon r = 77; ATSUStyle fresh = NULL; ATSUCreateStyle(&fresh); s = ATSUGetStyleRefCon(fresh, &r); P("new refcon err %d %lu\n", (int)s, (unsigned long)r);
      ATSUSetStyleRefCon(fresh, 5); ATSUStyle c2 = NULL; ATSUCreateAndCopyStyle(fresh, &c2); ATSUGetStyleRefCon(c2, &r); P("copied refcon %lu\n", (unsigned long)r); compare("refcon only differs", fresh, c2); ATSUDisposeStyle(c2); ATSUDisposeStyle(fresh); }

    // Features and variations.
    { ATSUStyle f = NULL; ATSUCreateStyle(&f); ATSUFontFeatureType types[3] = {1, 3, 1}; ATSUFontFeatureSelector selectors[3] = {2, 4, 6};
      ATSUFontFeatureType gotTypes[8]; ATSUFontFeatureSelector gotSelectors[8]; ItemCount count = 77, i;
      s = ATSUGetAllFontFeatures(f, 8, gotTypes, gotSelectors, &count); P("features none err %d count %lu\n", (int)s, (unsigned long)count);
      s = ATSUSetFontFeatures(f, 3, types, selectors); P("set features err %d\n", (int)s);
      count = 77; s = ATSUGetAllFontFeatures(f, 8, gotTypes, gotSelectors, &count); P("features err %d count %lu:", (int)s, (unsigned long)count); for (i = 0; i < count && i < 8; i++) P(" %d/%d", gotTypes[i], gotSelectors[i]); P("\n");
      s = ATSUSetFontFeatures(f, 1, types, selectors); count = 77; ATSUGetAllFontFeatures(f, 8, gotTypes, gotSelectors, &count); P("features set same again count %lu\n", (unsigned long)count);
      { ATSUFontFeatureSelector sel = 77; Boolean isDefault = 77; s = ATSUGetFontFeature(f, 1, &sel, &isDefault); P("get feature 1 err %d selector %d\n", (int)s, sel); sel = 77; s = ATSUGetFontFeature(f, 9, &sel, &isDefault); P("get feature 9 err %d selector %d\n", (int)s, sel); }
      count = 77; s = ATSUGetAllFontFeatures(f, 1, gotTypes, gotSelectors, &count); P("features small err %d count %lu\n", (int)s, (unsigned long)count);
      count = 77; s = ATSUGetAllFontFeatures(f, 0, NULL, NULL, &count); P("features null err %d count %lu\n", (int)s, (unsigned long)count);
      all("with features", f); s = ATSUStyleIsEmpty(f, &flag); P("features only empty %d\n", flag);
      { ATSUFontFeatureType t = 3; ATSUFontFeatureSelector se = 4; s = ATSUClearFontFeatures(f, 1, &t, &se); P("clear feature err %d\n", (int)s); count = 77; ATSUGetAllFontFeatures(f, 8, gotTypes, gotSelectors, &count); P("  left %lu\n", (unsigned long)count);
        s = ATSUClearFontFeatures(f, 1, &t, &se); P("clear feature again err %d\n", (int)s);
        s = ATSUClearFontFeatures(f, kATSUClearAll, NULL, NULL); P("clear all features err %d\n", (int)s); count = 77; ATSUGetAllFontFeatures(f, 8, gotTypes, gotSelectors, &count); P("  left %lu\n", (unsigned long)count); }
      ATSUFontVariationAxis axes[2] = {'wght', 'wdth'}; ATSUFontVariationValue values[2] = {Long2Fix(2), Long2Fix(1)}; ATSUFontVariationAxis gotAxes[4]; ATSUFontVariationValue gotValues[4];
      count = 77; s = ATSUGetAllFontVariations(f, 4, gotAxes, gotValues, &count); P("variations none err %d count %lu\n", (int)s, (unsigned long)count);
      s = ATSUSetVariations(f, 2, axes, values); P("set variations err %d\n", (int)s);
      count = 77; s = ATSUGetAllFontVariations(f, 4, gotAxes, gotValues, &count); P("variations err %d count %lu", (int)s, (unsigned long)count); for (i = 0; i < count && i < 4; i++) P(" %08lx=%08lx", (unsigned long)gotAxes[i], (unsigned long)gotValues[i]); P("\n");
      { ATSUFontVariationValue v = 77; s = ATSUGetFontVariationValue(f, 'wght', &v); P("get variation err %d %08lx\n", (int)s, (unsigned long)v); v = 77; s = ATSUGetFontVariationValue(f, 'slnt', &v); P("get variation unset err %d %08lx\n", (int)s, (unsigned long)v); }
      s = ATSUStyleIsEmpty(f, &flag); P("variations only empty %d\n", flag);
      { ATSUStyle g = NULL; ATSUCreateAndCopyStyle(f, &g); count = 77; ATSUGetAllFontVariations(g, 4, gotAxes, gotValues, &count); P("copied variations %lu\n", (unsigned long)count); compare("with variations", f, g); ATSUDisposeStyle(g); }
      { ATSUFontVariationAxis ax = 'wght'; s = ATSUClearFontVariations(f, 1, &ax); P("clear variation err %d\n", (int)s); s = ATSUClearFontVariations(f, 1, &ax); P("clear variation again err %d\n", (int)s); s = ATSUClearFontVariations(f, kATSUClearAll, NULL); P("clear all variations err %d\n", (int)s); }
      ATSUDisposeStyle(f); }
    s = ATSUDisposeStyle(NULL); P("dispose null err %d\n", (int)s);
    { Boolean b2; s = ATSUStyleIsEmpty(NULL, &b2); P("empty null err %d\n", (int)s); s = ATSUCreateStyle(NULL); P("create null err %d\n", (int)s); s = ATSUClearStyle(NULL); P("clear null err %d\n", (int)s); s = ATSUCreateAndCopyStyle(NULL, &copy); P("copy null err %d\n", (int)s); }
    ATSUDisposeStyle(style); ATSUDisposeStyle(other);
}

static void run(ATSUTextLayout layout, UniCharArrayOffset offset, ATSUStyle a, ATSUStyle b, ATSUStyle c) {
    ATSUStyle style = NULL; UniCharArrayOffset start = 77; UniCharCount length = 77;
    OSStatus s = ATSUGetRunStyle(layout, offset, &style, &start, &length);
    P("  run at %lu err %d style %s start %lu length %lu\n", (unsigned long)offset, (int)s, style == a ? "a" : style == b ? "b" : style == c ? "c" : style ? "other" : "null", (unsigned long)start, (unsigned long)length);
}

static void location(const char *label, ATSUTextLayout layout, const UniChar *text) {
    void *got = (void *)1; Boolean handle = 77; UniCharArrayOffset offset = 77; UniCharCount length = 77, total = 77;
    OSStatus s = ATSUGetTextLocation(layout, &got, &handle, &offset, &length, &total);
    P("%s location err %d text %s handle %d offset %lu length %lu total %lu\n", label, (int)s, got == text ? "same" : got ? "other" : "null", handle, (unsigned long)offset, (unsigned long)length, (unsigned long)total);
}

static void allControls(const char *label, ATSUTextLayout layout) {
    ATSUAttributeInfo info[40]; ItemCount count = 77, i;
    OSStatus s = ATSUGetAllLayoutControls(layout, info, 40, &count);
    P("%s controls err %d count %lu:", label, (int)s, (unsigned long)count);
    for (i = 0; i < count && i < 40; i++) P(" %lu/%lu", (unsigned long)info[i].fTag, (unsigned long)info[i].fValueSize);
    P("\n");
}

static void layouts(void) {
    P("== Layouts\n");
    static UniChar text[] = {'H','e','l','l','o',' ','w','o','r','l','d',' ','a','g','a','i','n','.','.','.'};
    ATSUTextLayout layout = NULL; OSStatus s; ATSUAttributeTag tag; Boolean flag;
    ATSUStyle a = NULL, b = NULL, c = NULL; ATSUCreateStyle(&a); ATSUCreateStyle(&b); ATSUCreateStyle(&c);
    s = ATSUCreateTextLayout(&layout); P("create err %d nonnull %d\n", (int)s, layout != NULL);
    location("new", layout, text);
    allControls("new", layout);
    P("defaults\n");
    for (tag = 1; tag <= 18; tag++) control(layout, tag);
    control(layout, kATSUCGContextTag); control(layout, 0); control(layout, 256); control(layout, 40000);
    run(layout, 0, a, b, c);
    { URefCon r = 77; s = ATSUGetTextLayoutRefCon(layout, &r); P("new refcon err %d %lu\n", (int)s, (unsigned long)r); s = ATSUSetTextLayoutRefCon(layout, 99); r = 0; ATSUGetTextLayoutRefCon(layout, &r); P("refcon err %d %lu\n", (int)s, (unsigned long)r); }
    flag = 77; s = ATSUGetTransientFontMatching(layout, &flag); P("transient default err %d %d\n", (int)s, flag);
    ATSUSetTransientFontMatching(layout, true); flag = 77; ATSUGetTransientFontMatching(layout, &flag); P("transient set %d\n", flag);
    s = ATSUSetRunStyle(layout, a, 0, 5); P("run style without text err %d\n", (int)s);

    s = ATSUSetTextPointerLocation(layout, text, 2, 16, 20); P("set text err %d\n", (int)s);
    location("set", layout, text);
    run(layout, 2, a, b, c);
    s = ATSUSetRunStyle(layout, a, kATSUFromTextBeginning, kATSUToTextEnd); P("run a all err %d\n", (int)s);
    run(layout, 2, a, b, c); run(layout, 10, a, b, c); run(layout, 17, a, b, c); run(layout, 18, a, b, c); run(layout, 0, a, b, c); run(layout, 1, a, b, c); run(layout, 19, a, b, c);
    s = ATSUSetRunStyle(layout, b, 6, 4); P("run b 6+4 err %d\n", (int)s);
    run(layout, 2, a, b, c); run(layout, 5, a, b, c); run(layout, 6, a, b, c); run(layout, 9, a, b, c); run(layout, 10, a, b, c);
    s = ATSUSetRunStyle(layout, c, 8, 4); P("run c 8+4 err %d\n", (int)s);
    run(layout, 6, a, b, c); run(layout, 8, a, b, c); run(layout, 12, a, b, c);
    s = ATSUSetRunStyle(layout, a, 4, 2); P("run a 4+2 (joins a) err %d\n", (int)s); run(layout, 2, a, b, c);
    s = ATSUSetRunStyle(layout, a, 0, 3); P("run before text err %d\n", (int)s);
    s = ATSUSetRunStyle(layout, a, 16, 4); P("run past text err %d\n", (int)s);
    s = ATSUSetRunStyle(layout, NULL, 2, 4); P("run null style err %d\n", (int)s);
    s = ATSUSetRunStyle(layout, a, 5, 0); P("run empty err %d\n", (int)s);
    { ATSUStyle n = NULL; s = ATSUGetRunStyle(layout, 6, &n, NULL, NULL); P("run style nulls err %d\n", (int)s); }

    // Editing notifications.
    s = ATSUTextInserted(layout, 7, 3); P("inserted 3 at 7 err %d\n", (int)s); location("inserted", layout, text);
    run(layout, 2, a, b, c); run(layout, 6, a, b, c); run(layout, 9, a, b, c); run(layout, 11, a, b, c); run(layout, 15, a, b, c);
    s = ATSUTextDeleted(layout, 5, 4); P("deleted 4 at 5 err %d\n", (int)s); location("deleted", layout, text);
    run(layout, 2, a, b, c); run(layout, 5, a, b, c); run(layout, 6, a, b, c); run(layout, 7, a, b, c); run(layout, 11, a, b, c);
    s = ATSUTextInserted(layout, 2, 1); P("inserted 1 at start err %d\n", (int)s); location("inserted at start", layout, text); run(layout, 2, a, b, c);
    s = ATSUTextInserted(layout, 40, 1); P("inserted past end err %d\n", (int)s);
    s = ATSUTextDeleted(layout, 0, 1); P("deleted before text err %d\n", (int)s); location("deleted before", layout, text);
    s = ATSUTextDeleted(layout, 10, 100); P("deleted too many err %d\n", (int)s); location("deleted too many", layout, text);
    { static UniChar moved[32]; s = ATSUTextMoved(layout, moved); P("moved err %d\n", (int)s); location("moved", layout, text); void *got = NULL; ATSUGetTextLocation(layout, &got, NULL, NULL, NULL, NULL); P("  moved to new %d\n", got == moved); ATSUTextMoved(layout, text); }

    // Continuous attributes.
    { ATSUStyle out = NULL; ATSUCreateStyle(&out); Fixed s24 = Long2Fix(24), s10 = Long2Fix(10); Boolean yes = true;
      ATSUTextLayout l2 = NULL; ATSUCreateTextLayoutWithTextPtr(text, 0, 20, 20, 1, (UniCharCount[]){20}, &a, &l2);
      set(a, kATSUSizeTag, sizeof s24, &s24, "a 24"); set(a, kATSUQDBoldfaceTag, sizeof yes, &yes, "a bold");
      set(b, kATSUSizeTag, sizeof s24, &s24, "b 24"); set(b, kATSUQDItalicTag, sizeof yes, &yes, "b italic");
      set(c, kATSUSizeTag, sizeof s10, &s10, "c 10"); set(c, kATSUQDBoldfaceTag, sizeof yes, &yes, "c bold");
      ATSUSetRunStyle(l2, b, 5, 5); ATSUSetRunStyle(l2, c, 10, 5);
      s = ATSUGetContinuousAttributes(l2, 0, 10, out); P("continuous a+b err %d\n", (int)s); all("  a+b", out);
      s = ATSUGetContinuousAttributes(l2, 0, 5, out); P("continuous a err %d\n", (int)s); all("  a", out);
      s = ATSUGetContinuousAttributes(l2, 0, 15, out); P("continuous a+b+c err %d\n", (int)s); all("  a+b+c", out);
      s = ATSUGetContinuousAttributes(l2, 0, 0, out); P("continuous empty err %d\n", (int)s); all("  empty", out);
      s = ATSUGetContinuousAttributes(l2, 18, 10, out); P("continuous past end err %d\n", (int)s);
      ATSUDisposeTextLayout(l2); ATSUDisposeStyle(out); }

    // Layout controls.
    { Fixed width = Long2Fix(200); ATSUAttributeTag t = kATSULineWidthTag; ByteCount size = sizeof width; ATSUAttributeValuePtr v = &width;
      s = ATSUSetLayoutControls(layout, 1, &t, &size, &v); P("set width err %d\n", (int)s); control(layout, kATSULineWidthTag); allControls("with width", layout);
      Fract flush = kATSUCenterAlignment; t = kATSULineFlushFactorTag; size = sizeof flush; v = &flush; s = ATSUSetLayoutControls(layout, 1, &t, &size, &v); P("set flush err %d\n", (int)s); control(layout, kATSULineFlushFactorTag);
      short wrong = 3; t = kATSULineWidthTag; size = sizeof wrong; v = &wrong; s = ATSUSetLayoutControls(layout, 1, &t, &size, &v); P("set width wrong size err %d\n", (int)s);
      long app = 7; t = 40000; size = sizeof app; v = &app; s = ATSUSetLayoutControls(layout, 1, &t, &size, &v); P("set app control err %d\n", (int)s); control(layout, 40000);
      t = kATSUSizeTag; size = sizeof width; v = &width; s = ATSUSetLayoutControls(layout, 1, &t, &size, &v); P("set style tag on layout err %d\n", (int)s);
      allControls("three", layout);
      // Line controls.
      ATSUAttributeInfo info[20]; ItemCount count = 77; s = ATSUGetAllLineControls(layout, 2, info, 20, &count); P("line controls none err %d count %lu\n", (int)s, (unsigned long)count);
      Fixed lw = Long2Fix(100); t = kATSULineWidthTag; size = sizeof lw; v = &lw; s = ATSUSetLineControls(layout, 2, 1, &t, &size, &v); P("set line width err %d\n", (int)s);
      { Fixed got = 0; ByteCount actual = 77; s = ATSUGetLineControl(layout, 2, kATSULineWidthTag, sizeof got, &got, &actual); P("line width err %d size %ld %08lx\n", (int)s, (long)actual, (unsigned long)got);
        got = 0; actual = 77; s = ATSUGetLineControl(layout, 2, kATSULineFlushFactorTag, sizeof got, &got, &actual); P("line flush (layout's set) err %d size %ld %08lx\n", (int)s, (long)actual, (unsigned long)got);
        got = 0; actual = 77; s = ATSUGetLineControl(layout, 9, kATSULineWidthTag, sizeof got, &got, &actual); P("other line width err %d size %ld %08lx\n", (int)s, (long)actual, (unsigned long)got);
        got = 0; actual = 77; s = ATSUGetLineControl(layout, 2, kATSULineRotationTag, sizeof got, &got, &actual); P("line rotation unset err %d size %ld %08lx\n", (int)s, (long)actual, (unsigned long)got); }
      control(layout, kATSULineWidthTag);
      count = 77; s = ATSUGetAllLineControls(layout, 2, info, 20, &count); P("line controls err %d count %lu\n", (int)s, (unsigned long)count);
      s = ATSUSetLineControls(layout, 50, 1, &t, &size, &v); P("set line control past text err %d\n", (int)s);
      { ATSUTextLayout l3 = NULL; ATSUCreateTextLayoutWithTextPtr(text, 0, 20, 20, 1, (UniCharCount[]){20}, &a, &l3);
        s = ATSUCopyLayoutControls(layout, l3); P("copy layout controls err %d\n", (int)s); allControls("copied", l3);
        s = ATSUCopyLineControls(layout, 2, l3, 4); P("copy line controls err %d\n", (int)s); count = 77; ATSUGetAllLineControls(l3, 4, info, 20, &count); P("  copied line controls %lu\n", (unsigned long)count);
        ATSUDisposeTextLayout(l3); }
      t = kATSULineWidthTag; s = ATSUClearLineControls(layout, 2, 1, &t); P("clear line width err %d\n", (int)s); s = ATSUClearLineControls(layout, 2, 1, &t); P("clear line width again err %d\n", (int)s);
      s = ATSUClearLineControls(layout, 2, kATSUClearAll, NULL); P("clear all line controls err %d\n", (int)s);
      t = kATSULineFlushFactorTag; s = ATSUClearLayoutControls(layout, 1, &t); P("clear flush err %d\n", (int)s); allControls("cleared flush", layout); s = ATSUClearLayoutControls(layout, 1, &t); P("clear flush again err %d\n", (int)s);
      s = ATSUClearLayoutControls(layout, kATSUClearAll, NULL); P("clear all controls err %d\n", (int)s); allControls("cleared all", layout); }

    // Tabs.
    { ATSUTab tabs[3] = {{Long2Fix(50), kATSULeftTab}, {Long2Fix(120), kATSURightTab}, {Long2Fix(80), kATSUCenterTab}}; ATSUTab got[4]; ItemCount count = 77, i;
      s = ATSUGetTabArray(layout, 4, got, &count); P("tabs none err %d count %lu\n", (int)s, (unsigned long)count);
      s = ATSUSetTabArray(layout, tabs, 3); P("set tabs err %d\n", (int)s);
      count = 77; s = ATSUGetTabArray(layout, 4, got, &count); P("tabs err %d count %lu:", (int)s, (unsigned long)count); for (i = 0; i < count && i < 4; i++) P(" %ld/%d", (long)(got[i].tabPosition >> 16), got[i].tabType); P("\n");
      count = 77; s = ATSUGetTabArray(layout, 1, got, &count); P("tabs small err %d count %lu\n", (int)s, (unsigned long)count);
      count = 77; s = ATSUGetTabArray(layout, 0, NULL, &count); P("tabs null err %d count %lu\n", (int)s, (unsigned long)count);
      s = ATSUSetTabArray(layout, NULL, 0); count = 77; ATSUGetTabArray(layout, 4, got, &count); P("tabs cleared err %d count %lu\n", (int)s, (unsigned long)count); }

    // Copies.
    { ATSUTextLayout copy = NULL; Fixed width = Long2Fix(150); ATSUAttributeTag t = kATSULineWidthTag; ByteCount size = sizeof width; ATSUAttributeValuePtr v = &width; ATSUSetLayoutControls(layout, 1, &t, &size, &v);
      ATSUSetTextLayoutRefCon(layout, 31);
      s = ATSUCreateAndCopyTextLayout(layout, &copy); P("copy layout err %d nonnull %d\n", (int)s, copy != NULL);
      if (copy) { location("copy", copy, text); allControls("copy", copy); run(copy, 2, a, b, c); run(copy, 7, a, b, c); URefCon r = 0; ATSUGetTextLayoutRefCon(copy, &r); P("  copy refcon %lu\n", (unsigned long)r); flag = 77; ATSUGetTransientFontMatching(copy, &flag); P("  copy transient %d\n", flag); ATSUDisposeTextLayout(copy); } }
    s = ATSUClearLayoutCache(layout, kATSUFromTextBeginning); P("clear cache err %d\n", (int)s);
    s = ATSUIdle(layout); P("idle err %d\n", (int)s);

    // Created with runs.
    { ATSUTextLayout l4 = NULL; ATSUStyle runStyles[3] = {a, b, c}; UniCharCount lengths[3] = {4, 6, 10};
      s = ATSUCreateTextLayoutWithTextPtr(text, 0, 20, 20, 3, lengths, runStyles, &l4); P("with runs err %d\n", (int)s); run(l4, 0, a, b, c); run(l4, 4, a, b, c); run(l4, 10, a, b, c); ATSUDisposeTextLayout(l4);
      lengths[2] = 4; l4 = NULL; s = ATSUCreateTextLayoutWithTextPtr(text, 0, 20, 20, 3, lengths, runStyles, &l4); P("runs short err %d nonnull %d\n", (int)s, l4 != NULL); if (l4) { run(l4, 10, a, b, c); run(l4, 14, a, b, c); run(l4, 19, a, b, c); ATSUDisposeTextLayout(l4); }
      lengths[2] = 30; l4 = NULL; s = ATSUCreateTextLayoutWithTextPtr(text, 0, 20, 20, 3, lengths, runStyles, &l4); P("runs long err %d nonnull %d\n", (int)s, l4 != NULL); if (l4) { run(l4, 19, a, b, c); ATSUDisposeTextLayout(l4); }
      lengths[2] = kATSUToTextEnd; l4 = NULL; s = ATSUCreateTextLayoutWithTextPtr(text, 0, 20, 20, 3, lengths, runStyles, &l4); P("runs to end err %d nonnull %d\n", (int)s, l4 != NULL); if (l4) { run(l4, 19, a, b, c); ATSUDisposeTextLayout(l4); }
      l4 = NULL; s = ATSUCreateTextLayoutWithTextPtr(text, 0, 20, 20, 0, NULL, NULL, &l4); P("no runs err %d nonnull %d\n", (int)s, l4 != NULL); if (l4) { run(l4, 0, a, b, c); ATSUDisposeTextLayout(l4); }
      l4 = NULL; s = ATSUCreateTextLayoutWithTextPtr(text, 5, 30, 20, 1, lengths, runStyles, &l4); P("range past total err %d nonnull %d\n", (int)s, l4 != NULL); if (l4) ATSUDisposeTextLayout(l4);
      l4 = NULL; s = ATSUCreateTextLayoutWithTextPtr(text, kATSUFromTextBeginning, kATSUToTextEnd, 20, 1, lengths, runStyles, &l4); P("from beginning to end err %d\n", (int)s); if (l4) { location("  whole", l4, text); ATSUDisposeTextLayout(l4); }
      l4 = NULL; s = ATSUCreateTextLayoutWithTextPtr(NULL, 0, 20, 20, 1, lengths, runStyles, &l4); P("null text err %d nonnull %d\n", (int)s, l4 != NULL); if (l4) ATSUDisposeTextLayout(l4); }
    // A handle's text.
    { Handle h = NewHandle(sizeof text); BlockMoveData(text, *h, sizeof text); ATSUTextLayout l5 = NULL; UniCharCount len = 20;
      s = ATSUCreateTextLayoutWithTextHandle((UniCharArrayHandle)h, 0, 20, 20, 1, &len, &a, &l5); P("with handle err %d nonnull %d\n", (int)s, l5 != NULL);
      if (l5) { void *got = NULL; Boolean isHandle = 77; ATSUGetTextLocation(l5, &got, &isHandle, NULL, NULL, NULL); P("  handle location same %d is handle %d\n", got == (void *)h, isHandle);
        s = ATSUSetTextPointerLocation(l5, text, 0, 20, 20); isHandle = 77; ATSUGetTextLocation(l5, &got, &isHandle, NULL, NULL, NULL); P("  then pointer err %d is handle %d\n", (int)s, isHandle); run(l5, 0, a, b, c);
        s = ATSUSetTextHandleLocation(l5, (UniCharArrayHandle)h, 1, 10, 20); P("  set handle err %d\n", (int)s); location("  handle", l5, text); ATSUDisposeTextLayout(l5); }
      DisposeHandle(h); }

    // Font fallbacks.
    { ATSUFontFallbacks fallbacks = NULL; ATSUFontID ids[4]; ATSUFontFallbackMethod method = 77; ItemCount count = 77;
      s = ATSUCreateFontFallbacks(&fallbacks); P("create fallbacks err %d nonnull %d\n", (int)s, fallbacks != NULL);
      s = ATSUGetObjFontFallbacks(fallbacks, 4, ids, &method, &count); P("new fallbacks err %d method %d count %lu\n", (int)s, (int)method, (unsigned long)count);
      ATSUFontID two[2] = {1234, 5678}; s = ATSUSetObjFontFallbacks(fallbacks, 2, two, kATSUSequentialFallbacksPreferred); P("set fallbacks err %d\n", (int)s);
      method = 77; count = 77; s = ATSUGetObjFontFallbacks(fallbacks, 4, ids, &method, &count); P("fallbacks err %d method %d count %lu first %lu\n", (int)s, (int)method, (unsigned long)count, (unsigned long)ids[0]);
      count = 77; s = ATSUGetObjFontFallbacks(fallbacks, 1, ids, &method, &count); P("fallbacks small err %d count %lu\n", (int)s, (unsigned long)count);
      { ATSUAttributeTag t = kATSULineFontFallbacksTag; ByteCount size = sizeof fallbacks; ATSUAttributeValuePtr v = &fallbacks; s = ATSUSetLayoutControls(layout, 1, &t, &size, &v); P("set fallbacks control err %d\n", (int)s);
        ATSUFontFallbacks got = NULL; ByteCount actual = 77; s = ATSUGetLayoutControl(layout, kATSULineFontFallbacksTag, sizeof got, &got, &actual); P("fallbacks control err %d size %ld same %d\n", (int)s, (long)actual, got == fallbacks); }
      s = ATSUDisposeFontFallbacks(fallbacks); P("dispose fallbacks err %d\n", (int)s);
      method = 77; count = 77; s = ATSUGetFontFallbacks(4, ids, &method, &count); P("global fallbacks err %d method %d count %lu\n", (int)s, (int)method, (unsigned long)count);
      s = ATSUSetFontFallbacks(2, two, kATSUSequentialFallbacksExclusive); P("set global fallbacks err %d\n", (int)s);
      method = 77; count = 77; s = ATSUGetFontFallbacks(4, ids, &method, &count); P("global fallbacks err %d method %d count %lu\n", (int)s, (int)method, (unsigned long)count);
      ATSUSetFontFallbacks(0, NULL, kATSUDefaultFontFallbacks); }
    s = ATSUDisposeTextLayout(NULL); P("dispose null err %d\n", (int)s);
    s = ATSUCreateTextLayout(NULL); P("create null err %d\n", (int)s);
    { URefCon r; s = ATSUGetTextLayoutRefCon(NULL, &r); P("refcon null err %d\n", (int)s); s = ATSUSetRunStyle(NULL, a, 0, 1); P("run null layout err %d\n", (int)s); }
    ATSUDisposeTextLayout(layout); ATSUDisposeStyle(a); ATSUDisposeStyle(b); ATSUDisposeStyle(c);
}

int main(int argc, char **argv) {
    setvbuf(stdout, NULL, _IONBF, 0);
    const char *which = argc > 1 ? argv[1] : "sl";
    if (strchr(which, 's')) styles();
    if (strchr(which, 'l')) layouts();
    return 0;
}
