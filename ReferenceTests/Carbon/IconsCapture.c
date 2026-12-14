// A Mac program: builds icon suites and families from known bitmaps, plots
// them into a 32-bit GWorld with each alignment and transform, hit-tests them,
// converts suites and families both ways, and registers, plots and composites
// IconRefs; prints what each call returns and the pixels each plot leaves.
#include <Carbon/Carbon.h>
#include <stdio.h>
#include <string.h>
#define P printf

static char *type_name(OSType type) {
    static char names[4][5]; static int next;
    char *name = names[next++ & 3];
    name[0] = type >> 24; name[1] = type >> 16; name[2] = type >> 8; name[3] = type; name[4] = 0;
    return name;
}

// A GWorld's 32-bit pixels and an icon family are big-endian on an Intel Mac
// too.
static UInt32 be32(const void *p) { return EndianU32_BtoN(*(const UInt32 *)p); }

// ---- Bitmaps

// A large mask: rows 2 to 29, columns 2 to 29, less a notch at the top right
// (rows 2 to 9, columns 22 to 29). The image: the mask's edge and a diagonal.
static int large_mask(int x, int y) { return x >= 2 && x <= 29 && y >= 2 && y <= 29 && !(y <= 9 && x >= 22); }
static int large_bit(int x, int y) {
    if (!large_mask(x, y)) return 0;
    return x == 2 || y == 29 || x == 29 || y == 2 || (y == 10 && x >= 22) || (x == 21 && y <= 9) || x == y;
}
// A small mask: all 16 by 16 but a 4 by 4 notch at the bottom left; the image a
// frame and a cross.
static int small_mask(int x, int y) { return !(y >= 12 && x <= 3); }
static int small_bit(int x, int y) {
    if (!small_mask(x, y)) return 0;
    return x == 15 || y == 0 || x == 8 || y == 8 || (x == 0 && y < 12) || (y == 15 && x > 3);
}

static Handle bits(int size, int (*bit)(int, int), int (*mask)(int, int)) {
    int row = size / 8;
    Handle h = NewHandleClear(size * row * 2);
    unsigned char *p = (unsigned char *)*h;
    for (int y = 0; y < size; y++) for (int x = 0; x < size; x++) {
        if (bit(x, y)) p[y * row + x / 8] |= 0x80 >> (x % 8);
        if (mask(x, y)) p[size * row + y * row + x / 8] |= 0x80 >> (x % 8);
    }
    return h;
}

// Indexed images: three bands of color inside the mask, black on the image's
// bits, white elsewhere.
static int band8(int size, int x, int y, int (*bit)(int, int), int (*mask)(int, int)) {
    if (!mask(x, y)) return 0;
    if (bit(x, y)) return 0xFF;
    return y < size / 3 ? 0x23 : y < 2 * size / 3 ? 0xD8 : 0x05;
}
static int band4(int size, int x, int y, int (*bit)(int, int), int (*mask)(int, int)) {
    if (!mask(x, y)) return 0;
    if (bit(x, y)) return 0xF;
    return y < size / 3 ? 3 : y < 2 * size / 3 ? 8 : 1;
}
static Handle indexed(int size, int depth, int (*bit)(int, int), int (*mask)(int, int)) {
    Handle h = NewHandleClear(size * size * depth / 8);
    unsigned char *p = (unsigned char *)*h;
    for (int y = 0; y < size; y++) for (int x = 0; x < size; x++) {
        int i = y * size + x;
        if (depth == 8) p[i] = band8(size, x, y, bit, mask);
        else p[i / 2] |= band4(size, x, y, bit, mask) << (i % 2 ? 0 : 4);
    }
    return h;
}

static unsigned long sum(const void *bytes, long count) {
    const unsigned char *p = bytes; unsigned long s = 0;
    for (long i = 0; i < count; i++) s = s * 31 + p[i];
    return s;
}

static void hex(const char *label, const void *bytes, long count) {
    const unsigned char *p = bytes;
    P("%s", label);
    for (long i = 0; i < count; i++) P("%02x", p[i]);
    P("\n");
}

// ---- Drawing

static GWorldPtr world;
static Rect world_rect = {0, 0, 48, 48};

static void clear(void) {
    SetGWorld(world, NULL);
    RGBColor white = {0xFFFF, 0xFFFF, 0xFFFF}, black = {0, 0, 0};
    RGBForeColor(&black); RGBBackColor(&white);
    EraseRect(&world_rect);
}

// The GWorld's pixels as letters, one for each color in the order it first
// appears; the colors are listed first.
static void dump(const char *label) {
    PixMapHandle pm = GetGWorldPixMap(world);
    unsigned char *base = (unsigned char *)GetPixBaseAddr(pm);
    long row = GetPixRowBytes(pm);
    UInt32 colors[52]; int count = 0;
    char lines[48][49];
    for (int y = 0; y < 48; y++) {
        for (int x = 0; x < 48; x++) {
            UInt32 v = be32(base + y * row + x * 4) & 0xFFFFFF;
            int i = 0;
            while (i < count && colors[i] != v) i++;
            if (i == count && count < 52) colors[count++] = v;
            lines[y][x] = i < 26 ? 'a' + i : i < 52 ? 'A' + i - 26 : '?';
        }
        lines[y][48] = 0;
    }
    P("plot %s colors", label);
    for (int i = 0; i < count; i++) P(" %c=%06lx", i < 26 ? 'a' + i : 'A' + i - 26, (unsigned long)colors[i]);
    P("\n");
    int last = 47;
    while (last > 0 && strspn(lines[last], "a") == 48) last--;
    for (int y = 0; y <= last; y++) P("  %s\n", lines[y]);
}

static void region(const char *label, RgnHandle rgn) {
    Rect b; GetRegionBounds(rgn, &b);
    P("%s bounds %d %d %d %d\n", label, b.top, b.left, b.bottom, b.right);
    for (int y = b.top; y < b.bottom; y++) {
        char line[64]; int n = 0;
        for (int x = b.left; x < b.right && n < 63; x++) { Point pt = {y, x}; line[n++] = PtInRgn(pt, rgn) ? '#' : '.'; }
        line[n] = 0;
        P("  %s\n", line);
    }
}

// ---- Suites

static IconSuiteRef suite, large_only, small_only;
static int visits;
static pascal OSErr visit(ResType type, Handle *icon, void *data) {
    P(" %s:%ld", type_name(type), *icon ? (long)GetHandleSize(*icon) : -1L);
    if (data && ++visits == 2) return -99;
    return noErr;
}

static void suites(void) {
    P("== Suites\n");
    OSErr e = NewIconSuite(&suite); P("new err %d empty %d\n", e, suite ? (int)GetHandleSize(suite) : -1);
    e = AddIconToSuite(bits(32, large_bit, large_mask), suite, 'ICN#'); P("add ICN# err %d\n", e);
    e = AddIconToSuite(indexed(32, 8, large_bit, large_mask), suite, 'icl8'); P("add icl8 err %d\n", e);
    e = AddIconToSuite(indexed(32, 4, large_bit, large_mask), suite, 'icl4'); P("add icl4 err %d\n", e);
    e = AddIconToSuite(bits(16, small_bit, small_mask), suite, 'ics#'); P("add ics# err %d\n", e);
    e = AddIconToSuite(indexed(16, 8, small_bit, small_mask), suite, 'ics8'); P("add ics8 err %d\n", e);
    e = AddIconToSuite(NewHandle(4), suite, 'abcd'); P("add abcd err %d\n", e);
    e = AddIconToSuite(NULL, suite, 'icm#'); P("add nil icm# err %d\n", e);
    { Handle h = (Handle)77; e = GetIconFromSuite(&h, suite, 'ICN#'); P("get ICN# err %d size %ld\n", e, h && h != (Handle)77 ? (long)GetHandleSize(h) : -1L); }
    { Handle h = (Handle)77; e = GetIconFromSuite(&h, suite, 'ics4'); P("get ics4 err %d nil %d untouched %d\n", e, h == NULL, h == (Handle)77); }
    { Handle h = (Handle)77; e = GetIconFromSuite(&h, suite, 'icm#'); P("get icm# err %d nil %d\n", e, h == NULL); }
    { Handle h = (Handle)77; e = GetIconFromSuite(&h, suite, 'abcd'); P("get abcd err %d nil %d\n", e, h == NULL); }
    P("each all:"); e = ForEachIconDo(suite, kSelectorAllAvailableData, NewIconActionUPP(visit), NULL); P(" err %d\n", e);
    P("each large:"); e = ForEachIconDo(suite, kSelectorAllLargeData, NewIconActionUPP(visit), NULL); P(" err %d\n", e);
    P("each 8-bit:"); e = ForEachIconDo(suite, kSelectorAll8BitData, NewIconActionUPP(visit), NULL); P(" err %d\n", e);
    P("each stop:"); visits = 0; e = ForEachIconDo(suite, kSelectorAllAvailableData, NewIconActionUPP(visit), (void *)1); P(" err %d\n", e);
    P("label %d\n", GetSuiteLabel(suite));
    e = SetSuiteLabel(suite, 3); P("set label 3 err %d label %d\n", e, GetSuiteLabel(suite));
    e = SetSuiteLabel(suite, 8); P("set label 8 err %d label %d\n", e, GetSuiteLabel(suite));
    SetSuiteLabel(suite, 0);
    for (int n = 0; n <= 8; n++) {
        RGBColor c = {77, 77, 77}; Str255 s; s[0] = 0;
        e = GetLabel(n, &c, s);
        P("label %d err %d color %04x %04x %04x name %.*s\n", n, e, c.red, c.green, c.blue, s[0], s + 1);
    }
    NewIconSuite(&large_only); AddIconToSuite(bits(32, large_bit, large_mask), large_only, 'ICN#');
    NewIconSuite(&small_only); AddIconToSuite(bits(16, small_bit, small_mask), small_only, 'ics#');
    { IconSuiteRef s = NULL; NewIconSuite(&s); Handle h = NewHandle(256); AddIconToSuite(h, s, 'ICN#');
      e = DisposeIconSuite(s, false); P("dispose keep err %d handle size %ld\n", e, (long)GetHandleSize(h));
      NewIconSuite(&s); AddIconToSuite(h, s, 'ICN#'); e = DisposeIconSuite(s, true); P("dispose data err %d handle err %d\n", e, (int)MemError()); }
}

// ---- Plotting

static void plots(void) {
    P("== Plotting\n");
    struct { const char *label; Rect r; IconAlignmentType a; IconTransformType t; IconSuiteRef *s; } cases[] = {
        {"32", {0, 0, 32, 32}, kAlignNone, kTransformNone, &suite},
        {"16", {0, 0, 16, 16}, kAlignNone, kTransformNone, &suite},
        {"48", {0, 0, 48, 48}, kAlignNone, kTransformNone, &suite},
        {"24", {0, 0, 24, 24}, kAlignNone, kTransformNone, &suite},
        {"40x20 none", {4, 4, 24, 44}, kAlignNone, kTransformNone, &suite},
        {"48x40 center", {0, 0, 40, 48}, kAlignAbsoluteCenter, kTransformNone, &suite},
        {"48x40 topleft", {0, 0, 40, 48}, kAlignTopLeft, kTransformNone, &suite},
        {"48x40 bottomright", {0, 0, 40, 48}, kAlignBottomRight, kTransformNone, &suite},
        {"20x16 center", {2, 2, 18, 22}, kAlignAbsoluteCenter, kTransformNone, &suite},
        {"48x40 vcenter", {0, 0, 40, 48}, kAlignVerticalCenter, kTransformNone, &suite},
        {"40x48 left", {0, 0, 48, 40}, kAlignLeft, kTransformNone, &suite},
        {"37x35 center", {1, 2, 36, 39}, kAlignAbsoluteCenter, kTransformNone, &suite},
        {"offline offset", {3, 5, 35, 37}, kAlignNone, kTransformOffline, &suite},
        {"open offset", {3, 5, 35, 37}, kAlignNone, kTransformOpen, &suite},
        {"disabled", {0, 0, 32, 32}, kAlignNone, kTransformDisabled, &suite},
        {"offline", {0, 0, 32, 32}, kAlignNone, kTransformOffline, &suite},
        {"open", {0, 0, 32, 32}, kAlignNone, kTransformOpen, &suite},
        {"selected", {0, 0, 32, 32}, kAlignNone, kTransformSelected, &suite},
        {"label3", {0, 0, 32, 32}, kAlignNone, kTransformLabel3, &suite},
        {"selected open", {0, 0, 32, 32}, kAlignNone, kTransformSelectedOpen, &suite},
        {"1-bit 32", {0, 0, 32, 32}, kAlignNone, kTransformNone, &large_only},
        {"1-bit 16", {0, 0, 16, 16}, kAlignNone, kTransformNone, &large_only},
        {"1-bit selected", {0, 0, 32, 32}, kAlignNone, kTransformSelected, &large_only},
        {"1-bit disabled", {0, 0, 32, 32}, kAlignNone, kTransformDisabled, &large_only},
        {"small-only 32", {0, 0, 32, 32}, kAlignNone, kTransformNone, &small_only},
    };
    for (unsigned i = 0; i < sizeof cases / sizeof cases[0]; i++) {
        clear();
        OSErr e = PlotIconSuite(&cases[i].r, cases[i].a, cases[i].t, *cases[i].s);
        char label[64]; snprintf(label, sizeof label, "suite %s err %d", cases[i].label, e);
        dump(label);
    }
    // 'ICON' and 'SICN' handles, and the plain QuickDraw PlotIcon.
    Handle icon = NewHandleClear(128), sicn = NewHandleClear(64);
    for (int y = 0; y < 32; y++) for (int x = 0; x < 32; x++) if (large_bit(x, y)) (*icon)[y * 4 + x / 8] |= 0x80 >> (x % 8);
    for (int y = 0; y < 16; y++) for (int x = 0; x < 16; x++) if (small_bit(x, y)) (*sicn)[y * 2 + x / 8] |= 0x80 >> (x % 8);
    { clear(); Rect r = {0, 0, 32, 32}; PlotIcon(&r, icon); dump("PlotIcon 32"); }
    { clear(); Rect r = {0, 0, 24, 48}; PlotIcon(&r, icon); dump("PlotIcon 48x24"); }
    { clear(); Rect r = {0, 0, 32, 32}; OSErr e = PlotIconHandle(&r, kAlignNone, kTransformNone, icon); char l[64]; snprintf(l, 64, "PlotIconHandle 32 err %d", e); dump(l); }
    { clear(); Rect r = {0, 0, 40, 48}; OSErr e = PlotIconHandle(&r, kAlignAbsoluteCenter, kTransformSelected, icon); char l[64]; snprintf(l, 64, "PlotIconHandle center selected err %d", e); dump(l); }
    { clear(); Rect r = {0, 0, 16, 16}; OSErr e = PlotSICNHandle(&r, kAlignNone, kTransformNone, sicn); char l[64]; snprintf(l, 64, "PlotSICNHandle 16 err %d", e); dump(l); }
    { clear(); Rect r = {0, 0, 32, 32}; OSErr e = PlotSICNHandle(&r, kAlignNone, kTransformNone, sicn); char l[64]; snprintf(l, 64, "PlotSICNHandle 32 err %d", e); dump(l); }
    { clear(); Rect r = {0, 0, 32, 32}; OSErr e = PlotIconHandle(&r, kAlignNone, kTransformNone, NewHandle(10)); P("PlotIconHandle short err %d\n", e); }
}

// ---- Labels: eight stripes of color, each label's transform of them.

static void labels(void) {
    P("== Labels\n");
    static const unsigned char stripes[8] = {0x00, 0xFF, 0x23, 0x05, 0xD8, 0xE3, 0xF8, 0x2A};
    IconSuiteRef s = NULL; NewIconSuite(&s);
    Handle bw = NewHandle(256); memset(*bw, 0, 128); memset(*bw + 128, 0xFF, 128); AddIconToSuite(bw, s, 'ICN#');
    Handle c8 = NewHandle(1024); for (int i = 0; i < 1024; i++) (*c8)[i] = stripes[(i % 32) / 4]; AddIconToSuite(c8, s, 'icl8');
    IconTransformType ts[] = {kTransformNone, kTransformLabel1, kTransformLabel2, kTransformLabel3, kTransformLabel4, kTransformLabel5, kTransformLabel6, kTransformLabel7,
                              kTransformSelected | kTransformLabel2, kTransformDisabled | kTransformLabel6, kTransformOffline | kTransformLabel4, kTransformOpen | kTransformLabel1};
    Rect r = {0, 0, 32, 32};
    PixMapHandle pm = GetGWorldPixMap(world);
    for (unsigned i = 0; i < sizeof ts / sizeof ts[0]; i++) {
        clear();
        OSErr e = PlotIconSuite(&r, kAlignNone, ts[i], s);
        unsigned char *base = (unsigned char *)GetPixBaseAddr(pm);
        P("label transform %04x err %d:", ts[i], e);
        for (int k = 0; k < 8; k++) P(" %06lx", (unsigned long)(be32(base + GetPixRowBytes(pm) + (k * 4 + 1) * 4) & 0xFFFFFF));
        P("\n");
    }
    SetSuiteLabel(s, 2);
    clear(); PlotIconSuite(&r, kAlignNone, kTransformNone, s);
    { unsigned char *base = (unsigned char *)GetPixBaseAddr(pm); P("suite label 2:"); for (int k = 0; k < 8; k++) P(" %06lx", (unsigned long)(be32(base + GetPixRowBytes(pm) + (k * 4 + 1) * 4) & 0xFFFFFF)); P("\n"); }
    clear(); PlotIconSuite(&r, kAlignNone, kTransformLabel5, s);
    { unsigned char *base = (unsigned char *)GetPixBaseAddr(pm); P("suite label 2 with label 5:"); for (int k = 0; k < 8; k++) P(" %06lx", (unsigned long)(be32(base + GetPixRowBytes(pm) + (k * 4 + 1) * 4) & 0xFFFFFF)); P("\n"); }
    DisposeIconSuite(s, true);
}

// ---- Hit testing

static void hits(void) {
    P("== Hit testing\n");
    Rect r32 = {0, 0, 32, 32}, r16 = {0, 0, 16, 16}, r48 = {0, 0, 40, 48};
    Point pts[] = {{5, 5}, {5, 25}, {10, 25}, {1, 1}, {2, 2}, {29, 29}, {30, 30}, {13, 2}, {14, 1}, {-1, 5}};
    for (unsigned i = 0; i < sizeof pts / sizeof pts[0]; i++)
        P("pt %d,%d in 32 %d in 16 %d in 48x40 center %d\n", pts[i].v, pts[i].h,
          PtInIconSuite(pts[i], &r32, kAlignNone, suite), PtInIconSuite(pts[i], &r16, kAlignNone, suite),
          PtInIconSuite(pts[i], &r48, kAlignAbsoluteCenter, suite));
    Rect tests[] = {{0, 0, 2, 2}, {0, 22, 9, 32}, {0, 21, 3, 23}, {30, 30, 40, 40}, {10, 10, 11, 11}, {14, 0, 16, 4}};
    for (unsigned i = 0; i < sizeof tests / sizeof tests[0]; i++)
        P("rect %d %d %d %d in 32 %d in 16 %d\n", tests[i].top, tests[i].left, tests[i].bottom, tests[i].right,
          RectInIconSuite(&tests[i], &r32, kAlignNone, suite), RectInIconSuite(&tests[i], &r16, kAlignNone, suite));
    RgnHandle rgn = NewRgn();
    OSErr e = IconSuiteToRgn(rgn, &r32, kAlignNone, suite); P("rgn 32 err %d\n", e); region("rgn 32", rgn);
    e = IconSuiteToRgn(rgn, &r16, kAlignNone, suite); P("rgn 16 err %d\n", e); region("rgn 16", rgn);
    e = IconSuiteToRgn(rgn, &r48, kAlignAbsoluteCenter, suite); P("rgn 48x40 center err %d\n", e); region("rgn 48x40 center", rgn);
    { Rect r = {0, 0, 24, 24}; e = IconSuiteToRgn(rgn, &r, kAlignNone, suite); P("rgn 24 err %d\n", e); region("rgn 24", rgn); }
    e = IconSuiteToRgn(rgn, &r32, kAlignNone, small_only); P("rgn small-only 32 err %d\n", e); region("rgn small-only 32", rgn);
    DisposeRgn(rgn);
}

// ---- Resources: GetIconSuite, PlotIconID, the ID calls

static FSRef res_ref; static FSSpec res_spec; static short res_file = -1;

static void resources(void) {
    P("== Resources\n");
    FSRef tmp; OSStatus s = FSPathMakeRef((const UInt8 *)"/private/tmp", &tmp, NULL); P("tmp err %d\n", (int)s);
    FSRef old; if (FSPathMakeRef((const UInt8 *)"/private/tmp/IconsCapture.rsrc", &old, NULL) == noErr) FSDeleteObject(&old);
    UniChar name[] = {'I','c','o','n','s','C','a','p','t','u','r','e','.','r','s','r','c'};
    HFSUniStr255 fork; FSGetResourceForkName(&fork);
    s = FSCreateResourceFile(&tmp, 17, name, kFSCatInfoNone, NULL, fork.length, fork.unicode, &res_ref, &res_spec); P("create err %d\n", (int)s);
    s = FSOpenResourceFile(&res_ref, fork.length, fork.unicode, fsRdWrPerm, &res_file); P("open err %d\n", (int)s);
    UseResFile(res_file);
    AddResource(bits(32, large_bit, large_mask), 'ICN#', 128, "");
    AddResource(indexed(32, 8, large_bit, large_mask), 'icl8', 128, "");
    AddResource(bits(16, small_bit, small_mask), 'ics#', 128, "");
    AddResource(bits(32, large_bit, large_mask), 'ICN#', 129, "");
    { Handle icon = NewHandleClear(128); for (int y = 0; y < 32; y++) for (int x = 0; x < 32; x++) if (large_bit(x, y)) (*icon)[y * 4 + x / 8] |= 0x80 >> (x % 8);
      AddResource(icon, 'ICON', 130, ""); }
    UpdateResFile(res_file); P("add err %d\n", ResError());
    IconSuiteRef s1 = NULL; OSErr e = GetIconSuite(&s1, 128, kSelectorAllAvailableData);
    P("GetIconSuite 128 err %d:", e); if (s1) ForEachIconDo(s1, kSelectorAllAvailableData, NewIconActionUPP(visit), NULL); P("\n");
    IconSuiteRef s2 = NULL; e = GetIconSuite(&s2, 128, kSelectorAllLargeData); P("GetIconSuite 128 large err %d:", e); if (s2) ForEachIconDo(s2, kSelectorAllAvailableData, NewIconActionUPP(visit), NULL); P("\n");
    IconSuiteRef s3 = (IconSuiteRef)77; e = GetIconSuite(&s3, 999, kSelectorAllAvailableData); P("GetIconSuite 999 err %d nil %d\n", e, s3 == NULL);
    if (s3 && s3 != (IconSuiteRef)77) { P("GetIconSuite 999:"); ForEachIconDo(s3, kSelectorAllAvailableData, NewIconActionUPP(visit), NULL); P("\n"); }
    { Handle h = GetIcon(130); P("GetIcon 130 size %ld\n", h ? (long)GetHandleSize(h) : -1L); h = GetIcon(131); P("GetIcon 131 nil %d\n", h == NULL); }
    { clear(); Rect r = {0, 0, 32, 32}; e = PlotIconID(&r, kAlignNone, kTransformNone, 128); char l[64]; snprintf(l, 64, "PlotIconID 128 err %d", e); dump(l); }
    { clear(); Rect r = {0, 0, 32, 32}; e = PlotIconID(&r, kAlignNone, kTransformNone, 999); P("PlotIconID 999 err %d\n", e); }
    { Rect r = {0, 0, 32, 32}; Point a = {5, 5}, b = {5, 25}; P("PtInIconID %d %d\n", PtInIconID(a, &r, kAlignNone, 128), PtInIconID(b, &r, kAlignNone, 128));
      Rect t = {0, 22, 9, 32}; P("RectInIconID %d\n", RectInIconID(&t, &r, kAlignNone, 128));
      RgnHandle rgn = NewRgn(); e = IconIDToRgn(rgn, &r, kAlignNone, 129); P("IconIDToRgn 129 err %d\n", e); region("IconIDToRgn 129", rgn);
      e = IconIDToRgn(rgn, &r, kAlignNone, 999); P("IconIDToRgn 999 err %d empty %d\n", e, EmptyRgn(rgn)); DisposeRgn(rgn); }
}

// ---- Methods and caches

static int getter_calls;
static pascal Handle getter(ResType type, void *data) {
    getter_calls++;
    Handle h = NULL;
    GetIconFromSuite(&h, (IconSuiteRef)data, type);
    P(" get %s%s", type_name(type), h ? "" : "-");
    return h;
}

static void methods(void) {
    P("== Methods and caches\n");
    Rect r = {0, 0, 32, 32};
    IconGetterUPP g = NewIconGetterUPP(getter);
    clear(); P("method plot:"); OSErr e = PlotIconMethod(&r, kAlignNone, kTransformNone, g, suite); P(" err %d\n", e); dump("method 32");
    P("method 16:"); clear(); { Rect r16 = {0, 0, 16, 16}; e = PlotIconMethod(&r16, kAlignNone, kTransformNone, g, suite); } P(" err %d\n", e);
    { Point a = {5, 5}, b = {5, 25}; P("method pt:"); Boolean in = PtInIconMethod(a, &r, kAlignNone, g, suite); P(" -> %d", in); in = PtInIconMethod(b, &r, kAlignNone, g, suite); P(" -> %d\n", in); }
    { Rect t = {0, 22, 9, 32}; P("method rect:"); Boolean in = RectInIconMethod(&t, &r, kAlignNone, g, suite); P(" -> %d\n", in); }
    { RgnHandle rgn = NewRgn(); P("method rgn:"); e = IconMethodToRgn(rgn, &r, kAlignNone, g, suite); P(" err %d\n", e); Rect b; GetRegionBounds(rgn, &b); P("method rgn bounds %d %d %d %d\n", b.top, b.left, b.bottom, b.right); DisposeRgn(rgn); }
    IconCacheRef cache = NULL;
    e = MakeIconCache(&cache, g, suite); P("make cache err %d\n", e);
    if (cache) {
        P("cache each:"); ForEachIconDo(cache, kSelectorAllAvailableData, NewIconActionUPP(visit), NULL); P("\n");
        void *data = NULL; e = GetIconCacheData(cache, &data); P("cache data err %d same %d\n", e, data == (void *)suite);
        IconGetterUPP proc = NULL; e = GetIconCacheProc(cache, &proc); P("cache proc err %d same %d\n", e, proc == g);
        P("load:"); e = LoadIconCache(&r, kAlignNone, kTransformNone, cache); P(" err %d\n", e);
        P("cache each after load:"); ForEachIconDo(cache, kSelectorAllAvailableData, NewIconActionUPP(visit), NULL); P("\n");
        clear(); P("cache plot:"); e = PlotIconSuite(&r, kAlignNone, kTransformNone, cache); P(" err %d\n", e); dump("cache 32");
        e = SetIconCacheData(cache, large_only); P("set cache data err %d\n", e);
        e = SetIconCacheProc(cache, g); P("set cache proc err %d\n", e);
        { Handle h = (Handle)77; P("cache get ics#:"); e = GetIconFromSuite(&h, cache, 'ics#'); P(" err %d nil %d\n", e, h == NULL); }
        e = DisposeIconSuite(cache, false); P("dispose cache err %d\n", e);
    }
    { Handle h = (Handle)77; e = GetIconCacheData(suite, (void **)&h); P("suite cache data err %d\n", e); }
}

// ---- Families

static IconFamilyHandle family;

static void elements(const char *label, IconFamilyHandle f) {
    long size = GetHandleSize((Handle)f);
    unsigned char *p = (unsigned char *)*f;
    P("%s size %ld header %s %lu:", label, size, type_name(be32(p)), (unsigned long)be32(p + 4));
    for (long at = 8; at + 8 <= size; ) {
        UInt32 length = be32(p + at + 4);
        P(" %s %lu", type_name(be32(p + at)), (unsigned long)length);
        if (length < 8) break;
        at += length;
    }
    P("\n");
}

static void families(void) {
    P("== Families\n");
    OSErr e = IconSuiteToIconFamily(suite, kSelectorAllAvailableData, &family); P("suite to family err %d\n", e);
    if (family) elements("family", family);
    { IconFamilyHandle f = NULL; e = IconSuiteToIconFamily(suite, kSelectorAllLargeData, &f); P("suite to family large err %d\n", e); if (f) { elements("family large", f); DisposeHandle((Handle)f); } }
    { IconFamilyHandle f = NULL; e = IconSuiteToIconFamily(suite, kSelectorSmall8Bit, &f); P("suite to family small 8 err %d\n", e); if (f) { elements("family small 8", f); DisposeHandle((Handle)f); } }
    { IconSuiteRef back = NULL; e = IconFamilyToIconSuite(family, kSelectorAllAvailableData, &back); P("family to suite err %d:", e); if (back) ForEachIconDo(back, kSelectorAllAvailableData, NewIconActionUPP(visit), NULL); P("\n");
      Handle a = NULL, b = NULL; GetIconFromSuite(&a, suite, 'icl8'); GetIconFromSuite(&b, back, 'icl8');
      P("icl8 round trip same %d\n", a && b && GetHandleSize(a) == GetHandleSize(b) && !memcmp(*a, *b, GetHandleSize(a))); }
    { IconSuiteRef back = NULL; e = IconFamilyToIconSuite(family, kSelectorAllSmallData, &back); P("family to suite small err %d:", e); if (back) ForEachIconDo(back, kSelectorAllAvailableData, NewIconActionUPP(visit), NULL); P("\n"); }
    OSType kinds[] = {'ICN#', 'icl8', 'icl4', 'ics#', 'ics8', 'il32', 'l8mk', 'is32', 'it32', 'ICON', 'PICT', 'abcd'};
    for (unsigned i = 0; i < sizeof kinds / sizeof kinds[0]; i++) {
        Handle h = NewHandle(3);
        e = GetIconFamilyData(family, kinds[i], h);
        P("get %s err %d size %ld sum %lu\n", type_name(kinds[i]), e, (long)GetHandleSize(h), GetHandleSize(h) > 0 ? sum(*h, GetHandleSize(h)) : 0UL);
        DisposeHandle(h);
    }
    // 32-bit color: a gradient in red, a constant green, blue in stripes;
    // the 8-bit mask a ramp.
    Handle rgb = NewHandle(32 * 32 * 4), mask = NewHandle(32 * 32);
    for (int y = 0; y < 32; y++) for (int x = 0; x < 32; x++) {
        unsigned char *p = (unsigned char *)*rgb + (y * 32 + x) * 4;
        p[0] = 0xFF; p[1] = x * 8; p[2] = 0x40; p[3] = (y / 4) % 2 ? 0xC0 : 0x10;
        ((unsigned char *)*mask)[y * 32 + x] = large_mask(x, y) ? 0x80 + x * 4 : 0;
    }
    e = SetIconFamilyData(family, 'il32', rgb); P("set il32 err %d\n", e);
    e = SetIconFamilyData(family, 'l8mk', mask); P("set l8mk err %d\n", e);
    elements("family with il32", family);
    { long size = GetHandleSize((Handle)family); unsigned char *p = (unsigned char *)*family;
      for (long at = 8; at + 8 <= size; ) { UInt32 length = be32(p + at + 4); if (be32(p + at) == 'il32') hex("il32 packed ", p + at + 8, length - 8); if (length < 8) break; at += length; } }
    { Handle h = NewHandle(0); e = GetIconFamilyData(family, 'il32', h); P("get il32 err %d size %ld same %d\n", e, (long)GetHandleSize(h), GetHandleSize(h) == 4096 && !memcmp(*h, *rgb, 4096));
      if (GetHandleSize(h) == 4096 && memcmp(*h, *rgb, 4096)) hex("il32 back row 0 ", *h, 128); DisposeHandle(h); }
    { Handle h = NewHandle(0); e = GetIconFamilyData(family, 'l8mk', h); P("get l8mk err %d size %ld same %d\n", e, (long)GetHandleSize(h), GetHandleSize(h) == 1024 && !memcmp(*h, *mask, 1024)); DisposeHandle(h); }
    { Handle small = NewHandleClear(10); e = SetIconFamilyData(family, 'is32', small); P("set short is32 err %d\n", e); elements("family after short", family); }
    { Handle h = NewHandle(256); memset(*h, 0xAA, 256); e = SetIconFamilyData(family, 'ICN#', h); P("replace ICN# err %d\n", e); elements("family replaced", family);
      Handle back = NewHandle(0); GetIconFamilyData(family, 'ICN#', back); P("ICN# replaced %d\n", GetHandleSize(back) == 256 && ((unsigned char *)*back)[0] == 0xAA);
      SetIconFamilyData(family, 'ICN#', NULL); elements("family set nil", family);
      Handle e0 = NewHandle(0); e = SetIconFamilyData(family, 'ICN#', e0); P("set empty ICN# err %d\n", e); elements("family set empty", family); }
    { Handle big = NewHandle(32 * 32 * 4); memset(*big, 0x33, 32 * 32 * 4); IconFamilyHandle f = (IconFamilyHandle)NewHandle(8); (*f)->resourceType = EndianU32_NtoB('icns'); (*f)->resourceSize = EndianU32_NtoB(8);
      e = SetIconFamilyData(f, 'il32', big); P("flat il32 err %d\n", e); elements("flat family", f);
      long size = GetHandleSize((Handle)f); if (size >= 16) hex("flat packed ", (unsigned char *)*f + 16, size - 16); }
    { Handle b = NewHandle(16 * 16 * 4); for (int i = 0; i < 256; i++) { unsigned char *p = (unsigned char *)*b + i * 4; p[0] = 0; p[1] = i; p[2] = i % 3 ? 0x55 : i; p[3] = 0x77; }
      IconFamilyHandle f = (IconFamilyHandle)NewHandle(8); (*f)->resourceType = EndianU32_NtoB('icns'); (*f)->resourceSize = EndianU32_NtoB(8);
      e = SetIconFamilyData(f, 'is32', b); P("mixed is32 err %d\n", e); elements("mixed family", f);
      long size = GetHandleSize((Handle)f); if (size >= 16) hex("mixed packed ", (unsigned char *)*f + 16, size - 16); }
}

// ---- Icon Services

static IconRef ref;

static void plot_ref(const char *label, IconRef r, Rect rect, IconAlignmentType a, IconTransformType t) {
    clear();
    OSErr e = PlotIconRef(&rect, a, t, kIconServicesNormalUsageFlag, r);
    char l[96]; snprintf(l, sizeof l, "ref %s err %d", label, e);
    dump(l);
}

static void services(void) {
    P("== Icon Services\n");
    OSErr e = RegisterIconRefFromIconFamily('Prby', 'tst1', family, &ref); P("register err %d\n", e);
    UInt16 owners = 77; e = GetIconRefOwners(ref, &owners); P("owners err %d %u\n", e, owners);
    IconRef again = NULL; e = GetIconRef(kOnSystemDisk, 'Prby', 'tst1', &again); P("get err %d same %d\n", e, again == ref);
    GetIconRefOwners(ref, &owners); P("owners after get %u\n", owners);
    e = AcquireIconRef(ref); GetIconRefOwners(ref, &owners); P("acquire err %d owners %u\n", e, owners);
    e = ReleaseIconRef(ref); GetIconRefOwners(ref, &owners); P("release err %d owners %u\n", e, owners);
    ReleaseIconRef(again);
    { IconRef other = NULL; e = GetIconRef(kOnSystemDisk, 'Prby', 'none', &other); P("get unregistered err %d nil %d\n", e, other == NULL); if (other) ReleaseIconRef(other); }
    { IconRef r2 = NULL; e = RegisterIconRefFromIconFamily('Prby', 'tst1', family, &r2); UInt16 o = 0; GetIconRefOwners(ref, &o); P("register again err %d same %d owners %u\n", e, r2 == ref, o); if (r2) ReleaseIconRef(r2); }
    P("valid %d\n", IsValidIconRef(ref));
    { IconSelectorValue sizes = 77; e = GetIconSizesFromIconRef(kSelectorAllAvailableData, &sizes, kIconServicesNormalUsageFlag, ref); P("sizes err %d %08lx\n", e, (unsigned long)sizes);
      sizes = 77; e = GetIconSizesFromIconRef(kSelectorAllLargeData, &sizes, kIconServicesNormalUsageFlag, ref); P("sizes large err %d %08lx\n", e, (unsigned long)sizes); }
    { OSType kinds[] = {'ICN#', 'icl8', 'il32', 'ih32', 'it32', 'ics8', 'icns'};
      for (unsigned i = 0; i < 7; i++) P("available %s %d\n", type_name(kinds[i]), IsDataAvailableInIconRef(kinds[i], ref)); }
    P("mask empty %d\n", IsIconRefMaskEmpty(ref));
    { IconFamilyHandle f = NULL; e = IconRefToIconFamily(ref, kSelectorAllAvailableData, &f); P("to family err %d\n", e); if (f) { elements("ref family", f); DisposeHandle((Handle)f); }
      f = NULL; e = IconRefToIconFamily(ref, kSelectorSmall1Bit | kSelectorLarge1Bit, &f); P("to family 1-bit err %d\n", e); if (f) { elements("ref family 1-bit", f); DisposeHandle((Handle)f); } }
    plot_ref("32", ref, (Rect){0, 0, 32, 32}, kAlignNone, kTransformNone);
    plot_ref("16", ref, (Rect){0, 0, 16, 16}, kAlignNone, kTransformNone);
    plot_ref("48x40 center", ref, (Rect){0, 0, 40, 48}, kAlignAbsoluteCenter, kTransformNone);
    plot_ref("selected", ref, (Rect){0, 0, 32, 32}, kAlignNone, kTransformSelected);
    { Rect r = {0, 0, 32, 32}; Point a = {5, 5}, b = {5, 25}, c = {20, 20};
      P("ref pt %d %d %d\n", PtInIconRef(&a, &r, kAlignNone, kIconServicesNormalUsageFlag, ref), PtInIconRef(&b, &r, kAlignNone, kIconServicesNormalUsageFlag, ref), PtInIconRef(&c, &r, kAlignNone, kIconServicesNormalUsageFlag, ref));
      Rect t = {0, 22, 9, 32}, u = {0, 20, 9, 32}; P("ref rect %d %d\n", RectInIconRef(&t, &r, kAlignNone, kIconServicesNormalUsageFlag, ref), RectInIconRef(&u, &r, kAlignNone, kIconServicesNormalUsageFlag, ref));
      RgnHandle rgn = NewRgn(); e = IconRefToRgn(rgn, &r, kAlignNone, kIconServicesNormalUsageFlag, ref); P("ref rgn err %d\n", e); region("ref rgn 32", rgn); DisposeRgn(rgn);
      CGRect cr = CGRectMake(0, 0, 32, 32);
      CGPoint in = CGPointMake(5, 5), notch = CGPointMake(25, 5), low = CGPointMake(25, 28);
      P("cg pt %d %d %d\n", IconRefContainsCGPoint(&in, &cr, kAlignNone, kIconServicesNormalUsageFlag, ref), IconRefContainsCGPoint(&notch, &cr, kAlignNone, kIconServicesNormalUsageFlag, ref),
        IconRefContainsCGPoint(&low, &cr, kAlignNone, kIconServicesNormalUsageFlag, ref));
      CGRect cr2 = CGRectMake(22, 0, 10, 9); P("cg rect %d\n", IconRefIntersectsCGRect(&cr2, &cr, kAlignNone, kIconServicesNormalUsageFlag, ref));
      HIShapeRef shape = IconRefToHIShape(&cr, kAlignNone, kIconServicesNormalUsageFlag, ref);
      if (shape) { CGRect b; HIShapeGetBounds(shape, &b); P("shape bounds %g %g %g %g\n", b.origin.x, b.origin.y, b.size.width, b.size.height); CFRelease(shape); } else P("shape nil\n"); }
    { unsigned char pixels[32 * 32 * 4]; memset(pixels, 0, sizeof pixels);
      CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
      CGContextRef cg = CGBitmapContextCreate(pixels, 32, 32, 8, 128, space, kCGImageAlphaPremultipliedFirst);
      CGRect cr = CGRectMake(0, 0, 32, 32);
      OSStatus s = PlotIconRefInContext(cg, &cr, kAlignNone, kTransformNone, NULL, kPlotIconRefNormalFlags, ref);
      CGContextFlush(cg);
      P("in context err %d sum %lu\n", (int)s, sum(pixels, sizeof pixels));
      for (int y = 0; y < 32; y++) { P("  "); for (int x = 0; x < 32; x++) P("%02x", pixels[(y * 32 + x) * 4]); P("\n"); }
      CGContextRelease(cg); CGColorSpaceRelease(space); }
    // Variants, composites, overrides.
    { IconTransformType t = 77; IconRef v = GetIconRefVariant(ref, kTileIconVariant, &t); P("variant tile same %d transform %d\n", v == ref, t); if (v) ReleaseIconRef(v);
      t = 77; v = GetIconRefVariant(ref, kOpenIconVariant, &t); P("variant open same %d transform %d\n", v == ref, t); if (v) ReleaseIconRef(v);
      t = 77; v = GetIconRefVariant(ref, kDropIconVariant, &t); P("variant drop same %d transform %d\n", v == ref, t); if (v) ReleaseIconRef(v);
      t = 77; v = GetIconRefVariant(ref, 'abcd', &t); P("variant abcd same %d transform %d\n", v == ref, t); if (v) ReleaseIconRef(v); }
    IconRef small = NULL;
    { IconFamilyHandle f = NULL; IconSuiteToIconFamily(small_only, kSelectorAllAvailableData, &f); e = RegisterIconRefFromIconFamily('Prby', 'tst2', f, &small); P("register small err %d\n", e); DisposeHandle((Handle)f); }
    { IconRef comp = NULL; e = CompositeIconRef(ref, small, &comp); P("composite err %d new %d\n", e, comp && comp != ref && comp != small);
      UInt16 o = 0; GetIconRefOwners(ref, &o); P("owners after composite %u\n", o);
      IconRef bg = (IconRef)77, fg = (IconRef)77; e = IsIconRefComposite(comp, &bg, &fg); P("is composite err %d bg %d fg %d\n", e, bg == ref, fg == small);
      bg = (IconRef)77; fg = (IconRef)77; e = IsIconRefComposite(ref, &bg, &fg); P("plain composite err %d nil %d %d\n", e, bg == NULL, fg == NULL);
      if (comp) { plot_ref("composite", comp, (Rect){0, 0, 32, 32}, kAlignNone, kTransformNone); ReleaseIconRef(comp); } }
    { e = OverrideIconRef(ref, small); P("override err %d\n", e); plot_ref("overridden", ref, (Rect){0, 0, 32, 32}, kAlignNone, kTransformNone);
      IconSelectorValue sizes = 77; GetIconSizesFromIconRef(kSelectorAllAvailableData, &sizes, kIconServicesNormalUsageFlag, ref); P("overridden sizes %08lx\n", (unsigned long)sizes);
      e = RemoveIconRefOverride(ref); P("remove override err %d\n", e); GetIconSizesFromIconRef(kSelectorAllAvailableData, &sizes, kIconServicesNormalUsageFlag, ref); P("restored sizes %08lx\n", (unsigned long)sizes);
      e = RemoveIconRefOverride(ref); P("remove again err %d\n", e); }
    e = UpdateIconRef(ref); P("update err %d\n", e);
    // Files and resources.
    { FSRef tmp; FSPathMakeRef((const UInt8 *)"/private/tmp", &tmp, NULL);
      FSRef old; if (FSPathMakeRef((const UInt8 *)"/private/tmp/IconsCapture.icns", &old, NULL) == noErr) FSDeleteObject(&old);
      FSCatalogInfo info; FSGetCatalogInfo(&tmp, kFSCatInfoVolume | kFSCatInfoNodeID, &info, NULL, NULL, NULL);
      FSSpec spec; e = FSMakeFSSpec(info.volume, info.nodeID, "\021IconsCapture.icns", &spec); P("spec err %d\n", e);
      e = WriteIconFile(family, &spec); P("write err %d\n", e);
      if (e) { FSpCreate(&spec, 'ttxt', 'icns', smSystemScript); e = WriteIconFile(family, &spec); P("write after create err %d\n", e); }
      IconFamilyHandle back = NULL; e = ReadIconFile(&spec, &back); P("read err %d same %d\n", e, back && GetHandleSize((Handle)back) == GetHandleSize((Handle)family) && !memcmp(*back, *family, GetHandleSize((Handle)family)));
      FSRef file; FSpMakeFSRef(&spec, &file);
      IconFamilyHandle back2 = NULL; e = ReadIconFromFSRef(&file, &back2); P("read FSRef err %d same %d\n", e, back2 && GetHandleSize((Handle)back2) == GetHandleSize((Handle)family));
      IconRef fromFile = NULL; e = RegisterIconRefFromFSRef('Prby', 'tst3', &file, &fromFile); P("register FSRef err %d\n", e);
      if (fromFile) { IconSelectorValue sizes = 0; GetIconSizesFromIconRef(kSelectorAllAvailableData, &sizes, 0, fromFile); P("FSRef sizes %08lx\n", (unsigned long)sizes); }
      IconRef fromIconFile = NULL; e = RegisterIconRefFromIconFile('Prby', 'tst4', &spec, &fromIconFile); P("register icon file err %d same %d\n", e, fromIconFile == fromFile);
      { IconFamilyHandle none = NULL; FSSpec missing; FSMakeFSSpec(info.volume, info.nodeID, "\020NoSuchIcons.icns", &missing); e = ReadIconFile(&missing, &none); P("read missing err %d\n", e); }
      IconRef fromRes = NULL; e = RegisterIconRefFromResource('Prby', 'tst5', &res_spec, 128, &fromRes); P("register resource err %d\n", e);
      if (fromRes) { IconSelectorValue sizes = 0; GetIconSizesFromIconRef(kSelectorAllAvailableData, &sizes, 0, fromRes); P("resource sizes %08lx\n", (unsigned long)sizes);
        plot_ref("resource", fromRes, (Rect){0, 0, 32, 32}, kAlignNone, kTransformNone); }
      IconRef missingRes = NULL; e = RegisterIconRefFromResource('Prby', 'tst6', &res_spec, 999, &missingRes); P("register missing resource err %d\n", e);
      e = OverrideIconRefFromResource(ref, &res_spec, 129); P("override from resource err %d\n", e);
      { IconSelectorValue sizes = 0; GetIconSizesFromIconRef(kSelectorAllAvailableData, &sizes, 0, ref); P("override from resource sizes %08lx\n", (unsigned long)sizes); }
      RemoveIconRefOverride(ref);
      e = FlushIconRefs('Prby', 'tst5'); P("flush err %d\n", e);
      e = FlushIconRefs('****', '****'); P("flush all err %d\n", e);
      e = FlushIconRefsByVolume(kOnSystemDisk); P("flush volume err %d\n", e);
      { Boolean on = 77; e = GetCustomIconsEnabled(info.volume, &on); P("custom icons err %d %d\n", e, on);
        e = SetCustomIconsEnabled(info.volume, false); on = 77; GetCustomIconsEnabled(info.volume, &on); P("custom icons off err %d %d\n", e, on);
        SetCustomIconsEnabled(info.volume, true); on = 77; GetCustomIconsEnabled(info.volume, &on); P("custom icons on %d\n", on); }
      { IconRef folder = NULL; e = GetIconRefFromFolder(info.volume, 2, info.nodeID, 0, 0, &folder); P("folder err %d nonnil %d\n", e, folder != NULL); if (folder) ReleaseIconRef(folder); }
    }
    { IconRef t = NULL; OSStatus s = GetIconRefFromTypeInfo('Prby', 'tst1', NULL, NULL, kIconServicesNormalUsageFlag, &t); P("type info err %d same %d\n", (int)s, t == ref); if (t) ReleaseIconRef(t);
      t = NULL; s = GetIconRefFromTypeInfo('Prby', 'zzzz', NULL, NULL, kIconServicesNormalUsageFlag, &t); P("type info unknown err %d nonnil %d\n", (int)s, t != NULL); if (t) ReleaseIconRef(t); }
    { IconRef p = NULL; HLock((Handle)family); OSStatus s = GetIconRefFromIconFamilyPtr(*family, GetHandleSize((Handle)family), &p); HUnlock((Handle)family);
      P("family ptr err %d new %d\n", (int)s, p && p != ref); if (p) { UInt16 o = 0; GetIconRefOwners(p, &o); IconSelectorValue sizes = 0; GetIconSizesFromIconRef(kSelectorAllAvailableData, &sizes, 0, p); P("family ptr owners %u sizes %08lx\n", o, (unsigned long)sizes); ReleaseIconRef(p); }
      p = NULL; s = GetIconRefFromIconFamilyPtr((IconFamilyResource *)"xxxxxxxx", 8, &p); P("family ptr bad err %d\n", (int)s); }
    { IconRef sys = NULL; e = GetIconRef(kOnSystemDisk, kSystemIconsCreator, kGenericFolderIcon, &sys); P("system folder err %d\n", e); if (sys) ReleaseIconRef(sys); }
    // Unregistering.
    e = UnregisterIconRef('Prby', 'tst1'); P("unregister err %d\n", e);
    { UInt16 o = 77; e = GetIconRefOwners(ref, &o); P("owners after unregister err %d %u valid %d\n", e, o, IsValidIconRef(ref)); }
    { IconRef g = NULL; e = GetIconRef(kOnSystemDisk, 'Prby', 'tst1', &g); P("get after unregister err %d same %d\n", e, g == ref); if (g) ReleaseIconRef(g); }
    e = UnregisterIconRef('Prby', 'tst1'); P("unregister again err %d\n", e);
    e = ReleaseIconRef(ref); P("final release err %d valid %d\n", e, IsValidIconRef(ref));
    e = UnregisterIconRef('Prby', 'tst2'); P("unregister small err %d\n", e);
}

int main(int argc, char **argv) {
    Rect r = world_rect;
    QDErr q = NewGWorld(&world, 32, &r, NULL, NULL, 0); P("gworld err %d\n", q);
    LockPixels(GetGWorldPixMap(world));
    suites();
    plots();
    labels();
    hits();
    resources();
    methods();
    families();
    services();
    if (res_file > 0) CloseResFile(res_file);
    return 0;
}
