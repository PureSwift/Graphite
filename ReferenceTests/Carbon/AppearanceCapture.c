// Prints what the Appearance Manager and HITheme answer: metrics, fonts,
// colors, text's sizes, and the shapes of buttons, tabs, tracks, menus and
// windows. Of what they draw it prints only where, not the pixels, which are
// the theme's own artwork.

#include <Carbon/Carbon.h>
#include <stdio.h>
#include <string.h>

#define P(...) do { printf(__VA_ARGS__); fflush(stdout); } while (0)
#define COUNT(a) (sizeof (a) / sizeof (a)[0])

static UInt32 be32(const void *p) { return EndianU32_BtoN(*(const UInt32 *)p); }

static void rect(const Rect *r) { P(" %d %d %d %d", r->top, r->left, r->bottom, r->right); }
static void hirect(const HIRect *r) { P(" %g %g %g %g", r->origin.x, r->origin.y, r->size.width, r->size.height); }

// A region: its bounds and, where a row differs from the one above, the
// row's spans.
static void region(RgnHandle rgn) {
    Rect b; GetRegionBounds(rgn, &b);
    rect(&b);
    if (EmptyRgn(rgn)) { P(" empty\n"); return; }
    if (IsRegionRectangular(rgn)) { P(" rect\n"); return; }
    char last[512] = "";
    for (int y = b.top; y < b.bottom; y++) {
        char line[512]; int n = 0; Boolean in = false;
        for (int x = b.left; x <= b.right && n < 480; x++) {
            Point at = {y, x}; Boolean now = x < b.right && PtInRgn(at, rgn);
            if (now != in) { n += snprintf(line + n, sizeof line - n, now ? " %d" : "-%d", x); in = now; }
        }
        line[n] = 0;
        if (strcmp(line, last)) { P(" |%d:%s", y, line); strcpy(last, line); }
    }
    P("\n");
}

static void shape(HIShapeRef s) {
    if (!s) { P(" nil\n"); return; }
    HIRect b; HIShapeGetBounds(s, &b); hirect(&b);
    RgnHandle rgn = NewRgn(); HIShapeGetAsQDRgn(s, rgn); P(" qd"); region(rgn); DisposeRgn(rgn); CFRelease(s);
}

// ---- A white GWorld, and where something drew in it

static GWorldPtr world;
enum { W = 320, H = 240 };

static void clear(void) {
    SetGWorld(world, NULL);
    NormalizeThemeDrawingState();
    RGBColor white = {0xFFFF, 0xFFFF, 0xFFFF}, black = {0, 0, 0};
    RGBForeColor(&black); RGBBackColor(&white);
    Rect r = {0, 0, H, W}; EraseRect(&r);
}

static void drawn(const char *label, OSStatus err) {
    PixMapHandle pm = GetGWorldPixMap(world);
    QDFlushPortBuffer(world, NULL);
    unsigned char *base = (unsigned char *)GetPixBaseAddr(pm); long row = GetPixRowBytes(pm);
    int l = W, t = H, r = -1, b = -1, n = 0;
    for (int y = 0; y < H; y++) for (int x = 0; x < W; x++)
        if ((be32(base + y * row + x * 4) & 0xFFFFFF) != 0xFFFFFF) { n++; if (x < l) l = x; if (x > r) r = x; if (y < t) t = y; if (y > b) b = y; }
    P("draw %s err %ld", label, (long)err);
    if (n) P(" in %d %d %d %d pixels %d\n", t, l, b + 1, r + 1, n); else P(" nothing\n");
}

// ---- Numbers

static void constants(void) {
    P("== Metrics\n");
    for (UInt32 i = 0; i <= 142; i++) { SInt32 v = -77; OSStatus e = GetThemeMetric(i, &v); P("metric %lu err %ld %ld\n", (unsigned long)i, (long)e, (long)v); }
    P("== Settings\n");
    CFStringRef name = NULL; OSStatus e = CopyThemeIdentifier(&name); char text[256] = ""; if (name) CFStringGetCString(name, text, sizeof text, kCFStringEncodingUTF8);
    P("identifier err %ld %s\n", (long)e, text);
    { ThemeScrollBarThumbStyle s = 77; e = GetThemeScrollBarThumbStyle(&s); P("thumb style err %ld %d\n", (long)e, s); }
    { ThemeScrollBarArrowStyle s = 77; e = GetThemeScrollBarArrowStyle(&s); P("arrow style err %ld %d\n", (long)e, s); }
    { ThemeCheckBoxStyle s = 77; e = GetThemeCheckBoxStyle(&s); P("check box style err %ld %d\n", (long)e, s); }
    { SInt16 depths[] = {1, 2, 4, 8, 16, 32}; for (int i = 0; i < 6; i++) P("in color %d: %d %d\n", depths[i], IsThemeInColor(depths[i], true), IsThemeInColor(depths[i], false)); }
    { CTabHandle t = (CTabHandle)-1; e = GetThemeAccentColors(&t); P("accents err %ld nil %d\n", (long)e, t == NULL); }
    { OSType types[] = {'thme', 'pltn', 'scen', 'tsnd', 'abcd'}; for (int i = 0; i < 5; i++) P("file type %d: %d\n", i, IsValidAppearanceFileType(types[i])); }
    { ProcessSerialNumber me = {0, kCurrentProcess}; P("client %d\n", IsAppearanceClient(&me)); e = RegisterAppearanceClient(); P("register err %ld\n", (long)e); e = RegisterAppearanceClient(); P("register again err %ld client %d\n", (long)e, IsAppearanceClient(&me));
      e = UnregisterAppearanceClient(); P("unregister err %ld client %d\n", (long)e, IsAppearanceClient(&me)); e = UnregisterAppearanceClient(); P("unregister again err %ld\n", (long)e); }
    { SInt16 h = -77, w = -77; e = GetThemeMenuBarHeight(&h); P("menu bar height err %ld %d\n", (long)e, h); h = -77; e = GetThemeMenuSeparatorHeight(&h); P("separator height err %ld %d\n", (long)e, h);
      ThemeMenuItemType types[] = {0, 1, 2, 3, 0x100, 0x200, 0x300, 0x400, 0x800, 0x8000, 0x8001, 0x4000, 0x2000, 9};
      for (unsigned i = 0; i < COUNT(types); i++) { h = w = -77; e = GetThemeMenuItemExtra(types[i], &h, &w); P("item extra %04x err %ld h %d w %d\n", types[i], (long)e, h, w); }
      for (int i = 0; i < 2; i++) { w = -77; e = GetThemeMenuTitleExtra(&w, i); P("title extra squished %d err %ld %d\n", i, (long)e, w); } }
    P("== Colors\n");
    for (int i = -7; i <= 62; i++) {
        RGBColor c = {7, 7, 7}; e = GetThemeBrushAsColor(i, 32, true, &c); P("brush %d err %ld %04x %04x %04x", i, (long)e, c.red, c.green, c.blue);
        CGColorRef cg = NULL; e = HIThemeBrushCreateCGColor(i, &cg); P(" cg err %ld", (long)e);
        if (cg) { size_t n = CGColorGetNumberOfComponents(cg); const CGFloat *v = CGColorGetComponents(cg); for (size_t k = 0; k < n; k++) P(" %.4f", v[k]); if (CGColorGetPattern(cg)) P(" pattern"); CGColorRelease(cg); }
        for (int a = 0; a < 2; a++) { ThemeTextColor t = 77; e = HIThemeGetTextColorForThemeBrush(i, a, &t); P(" text err %ld %d", (long)e, t); }
        P("\n");
    }
    for (int i = -4; i <= 52; i++) { RGBColor c = {7, 7, 7}; e = GetThemeTextColor(i, 32, true, &c); P("text %d err %ld %04x %04x %04x\n", i, (long)e, c.red, c.green, c.blue); }
    for (int d = 1; d <= 8; d *= 2) { RGBColor c = {7, 7, 7}; e = GetThemeBrushAsColor(2, d, d > 4, &c); P("brush 2 depth %d err %ld %04x %04x %04x\n", d, (long)e, c.red, c.green, c.blue); e = GetThemeTextColor(2, d, d > 4, &c); P("text 2 depth %d err %ld %04x %04x %04x\n", d, (long)e, c.red, c.green, c.blue); }
    P("== Cursors\n");
    for (UInt32 i = 0; i <= 24; i++) { e = SetThemeCursor(i); P("cursor %lu err %ld", (unsigned long)i, (long)e); e = SetAnimatedThemeCursor(i, 1); P(" animated err %ld\n", (long)e); }
    InitCursor();
}

// ---- Fonts and text

static const ThemeFontID fonts[] = {0, 1, 2, 3, 4, 5, 6, 7, 8, 100, 101, 102, 103, 104, 105, 106, 107, 108, 109};

static void text(void) {
    P("== Fonts\n");
    for (int i = 0; i <= 112; i++) {
        if (i == 12) i = 99;
        Str255 name = ""; SInt16 size = -77; Style style = 77; OSStatus e = GetThemeFont(i, smSystemScript, name, &size, &style);
        P("font %d err %ld \"%.*s\" %d %d ui %ld", i, (long)e, name[0], name + 1, size, style, (long)HIThemeGetUIFontType(i));
        clear(); e = UseThemeFont(i, smSystemScript); Str255 used = ""; GetFontName(GetPortTextFont(world), used);
        P(" use err %ld \"%.*s\" %d %d\n", (long)e, used[0], used + 1, GetPortTextSize(world), GetPortTextFace(world));
    }
    P("font 200 err %ld 201 err %ld\n", (long)UseThemeFont(200, 0), (long)UseThemeFont(201, 0));
    P("== Text\n");
    CFStringRef words[] = {CFSTR("Hello"), CFSTR("The quick brown fox jumps over the lazy dog"), CFSTR(""), CFSTR("One\rTwo\nThree"), CFSTR("Ag ")};
    for (unsigned f = 0; f < COUNT(fonts); f++) for (unsigned s = 0; s < COUNT(words); s++) {
        Point b = {-77, -77}; SInt16 base = -77; OSStatus e = GetThemeTextDimensions(words[s], fonts[f], kThemeStateActive, false, &b, &base);
        P("dimensions font %d string %d err %ld v %d h %d base %d", fonts[f], s, (long)e, b.v, b.h, base);
        b.v = 0; b.h = 100; base = -77; e = GetThemeTextDimensions(words[s], fonts[f], kThemeStateActive, true, &b, &base); P(" wrapped err %ld v %d h %d base %d\n", (long)e, b.v, b.h, base);
        HIThemeTextInfo info; memset(&info, 0, sizeof info); info.state = kThemeStateActive; info.fontID = fonts[f];
        CGFloat w = -77, h = -77, bl = -77; e = HIThemeGetTextDimensions(words[s], 0, &info, &w, &h, &bl); P("hi dimensions font %d string %d err %ld w %g h %g base %g", fonts[f], s, (long)e, w, h, bl);
        w = h = bl = -77; e = HIThemeGetTextDimensions(words[s], 100, &info, &w, &h, &bl); P(" in 100 err %ld w %g h %g base %g", (long)e, w, h, bl);
        info.truncationPosition = kHIThemeTextTruncationEnd; info.truncationMaxLines = 1; w = h = bl = -77; e = HIThemeGetTextDimensions(words[s], 100, &info, &w, &h, &bl); P(" truncated err %ld w %g h %g base %g happened %d\n", (long)e, w, h, bl, info.truncationHappened);
    }
    TruncCode where[] = {truncEnd, truncMiddle}; SInt16 widths[] = {0, 5, 20, 50, 100, 200, 400};
    for (int w = 0; w < 2; w++) for (unsigned i = 0; i < COUNT(widths); i++) {
        CFMutableStringRef m = CFStringCreateMutableCopy(NULL, 0, words[1]); Boolean cut = 77; OSStatus e = TruncateThemeText(m, kThemeSystemFont, kThemeStateActive, widths[i], where[w], &cut);
        char out[256] = ""; CFStringGetCString(m, out, sizeof out, kCFStringEncodingUTF8); P("truncate %d to %d err %ld cut %d \"%s\"\n", w, widths[i], (long)e, cut, out); CFRelease(m); }
    { Rect o; ThemeFontID f[] = {0, 1, 104, 106}; for (int i = 0; i < 4; i++) for (int s = 0; s < 3; s++) { memset(&o, 77, sizeof o); OSStatus e = GetThemeTextShadowOutset(f[i], s, &o); P("shadow outset %d state %d err %ld", f[i], s, (long)e); rect(&o); P("\n"); } }
    SInt16 just[] = {teFlushLeft, teCenter, teFlushRight};
    for (int j = 0; j < 3; j++) { clear(); Rect r = {20, 20, 60, 220}; OSStatus e = DrawThemeTextBox(words[0], kThemeSystemFont, kThemeStateActive, true, &r, just[j], NULL); char l[40]; sprintf(l, "text box just %d", just[j]); drawn(l, e); }
    { clear(); Rect r = {20, 20, 60, 120}; OSStatus e = DrawThemeTextBox(words[1], kThemeSystemFont, kThemeStateActive, false, &r, teFlushLeft, NULL); drawn("text box no wrap", e);
      clear(); e = DrawThemeTextBox(words[1], kThemeSystemFont, kThemeStateActive, true, &r, teFlushLeft, NULL); drawn("text box wrap", e); }
}

// ---- Buttons

static void buttons(void) {
    P("== Buttons\n");
    Rect sizes[] = {{20, 30, 40, 110}, {20, 30, 70, 130}, {20, 30, 30, 45}};
    for (int k = 0; k <= 36; k++) for (unsigned s = 0; s < COUNT(sizes); s++) {
        ThemeButtonDrawInfo i = {kThemeStateActive, kThemeButtonOff, kThemeAdornmentNone}; Rect o; RgnHandle rgn = NewRgn();
        P("button %d size %u", k, s);
        memset(&o, 0, sizeof o); OSStatus e = GetThemeButtonContentBounds(&sizes[s], k, &i, &o); P(" content err %ld", (long)e); rect(&o);
        memset(&o, 0, sizeof o); e = GetThemeButtonBackgroundBounds(&sizes[s], k, &i, &o); P(" back err %ld", (long)e); rect(&o);
        i.adornment = kThemeAdornmentFocus; memset(&o, 0, sizeof o); e = GetThemeButtonBackgroundBounds(&sizes[s], k, &i, &o); P(" focus back err %ld", (long)e); rect(&o);
        i.adornment = kThemeAdornmentDefault; memset(&o, 0, sizeof o); e = GetThemeButtonBackgroundBounds(&sizes[s], k, &i, &o); P(" default back err %ld", (long)e); rect(&o);
        i.adornment = kThemeAdornmentNone; e = GetThemeButtonRegion(&sizes[s], k, &i, rgn); P(" region err %ld", (long)e); region(rgn); DisposeRgn(rgn);
        HIRect b = {{30, 20}, {sizes[s].right - 30, sizes[s].bottom - 20}}, out = {{0, 0}, {0, 0}}; HIThemeButtonDrawInfo h; memset(&h, 0, sizeof h); h.state = kThemeStateActive; h.kind = k;
        e = HIThemeGetButtonContentBounds(&b, &h, &out); P("hi button %d size %u content err %ld", k, s, (long)e); hirect(&out);
        out = (HIRect){{0, 0}, {0, 0}}; e = HIThemeGetButtonBackgroundBounds(&b, &h, &out); P(" back err %ld", (long)e); hirect(&out);
        HIShapeRef sh = NULL; e = HIThemeGetButtonShape(&b, &h, &sh); P(" shape err %ld", (long)e); shape(sh);
        clear(); e = DrawThemeButton(&sizes[s], k, &i, NULL, NULL, NULL, 0); char l[40]; sprintf(l, "button %d size %u", k, s); drawn(l, e);
    }
    for (int a = 0; a <= 12; a++) { Rect o; ThemeButtonDrawInfo i = {kThemeStateActive, kThemeButtonOn, 1 << a}; int kinds[] = {kThemePushButton, kThemeListHeaderButton, kThemeBevelButton, kThemeCheckBox};
        for (int k = 0; k < 4; k++) { OSStatus e = GetThemeButtonContentBounds(&sizes[0], kinds[k], &i, &o); P("adornment %04x kind %d content err %ld", 1 << a, kinds[k], (long)e); rect(&o); e = GetThemeButtonBackgroundBounds(&sizes[0], kinds[k], &i, &o); P(" back err %ld", (long)e); rect(&o); P("\n"); } }
}

// ---- Tabs, panes and menus

static void tabs(void) {
    P("== Tabs\n");
    Rect r = {30, 40, 51, 130}; HIRect h = {{40, 30}, {90, 21}}, pane = {{20, 20}, {200, 120}};
    for (int d = 0; d < 4; d++) for (int s = 0; s < 7; s++) { RgnHandle rgn = NewRgn(); OSStatus e = GetThemeTabRegion(&r, s, d, rgn); P("tab style %d direction %d err %ld", s, d, (long)e); region(rgn); DisposeRgn(rgn); }
    for (int d = 0; d < 4; d++) { clear(); OSStatus e = DrawThemeTab(&r, kThemeTabFront, d, NULL, 0); char l[40]; sprintf(l, "tab direction %d", d); drawn(l, e); }
    for (int d = 0; d < 4; d++) for (int z = 0; z < 4; z++) {
        for (int p = 0; p < 4; p++) { HIThemeTabDrawInfo i; memset(&i, 0, sizeof i); i.version = 1; i.style = kThemeTabFront; i.direction = d; i.size = z; i.position = p;
            HIShapeRef a = NULL, b = NULL; OSStatus e = HIThemeGetTabShape(&h, &i, &a); P("hi tab d %d size %d pos %d shape err %ld", d, z, p, (long)e); shape(a); e = HIThemeGetTabDrawShape(&h, &i, &b); P("hi tab d %d size %d pos %d draw err %ld", d, z, p, (long)e); shape(b); }
        HIShapeRef a = NULL, b = NULL; OSStatus e = HIThemeGetTabPaneContentShape(&pane, d, z, &a); P("pane d %d size %d content err %ld", d, z, (long)e); shape(a); e = HIThemeGetTabPaneDrawShape(&pane, d, z, &b); P("pane d %d size %d draw err %ld", d, z, (long)e); shape(b);
    }
    P("== Menus\n");
    Rect m = {30, 40, 130, 160}; ThemeMenuType types[] = {0, 1, 2, 0x100, 0x101, 3};
    for (int t = 0; t < 6; t++) { RgnHandle rgn = NewRgn(); OSStatus e = GetThemeMenuBackgroundRegion(&m, types[t], rgn); P("menu %04x err %ld", types[t], (long)e); region(rgn); DisposeRgn(rgn);
        HIRect b = {{40, 30}, {120, 100}}; HIThemeMenuDrawInfo i; memset(&i, 0, sizeof i); i.menuType = types[t]; HIShapeRef s = NULL; e = HIThemeGetMenuBackgroundShape(&b, &i, &s); P("hi menu %04x err %ld", types[t], (long)e); shape(s); }
}

// ---- Tracks

static void tracks(void) {
    P("== Tracks\n");
    struct { int kind; Rect bounds; int attributes; SInt32 min, max, value, view; } cases[] = {
        {0, {20, 30, 220, 45}, 4, 0, 100, 0, 0}, {0, {20, 30, 220, 45}, 4, 0, 100, 50, 0}, {0, {20, 30, 220, 45}, 4, 0, 100, 100, 0}, {0, {20, 30, 220, 45}, 4, 0, 100, 25, 50}, {0, {20, 30, 220, 45}, 4, 0, 1000, 10, 1},
        {0, {20, 30, 35, 230}, 5, 0, 100, 50, 30}, {0, {20, 30, 35, 230}, 7, 0, 100, 25, 30}, {0, {20, 30, 220, 45}, 20, 0, 100, 50, 30}, {0, {20, 30, 220, 45}, 0, 0, 100, 50, 30}, {0, {20, 30, 60, 45}, 4, 0, 100, 50, 30},
        {1, {20, 30, 220, 41}, 4, 0, 100, 50, 30}, {1, {20, 30, 31, 230}, 5, 0, 100, 50, 0}, {9, {20, 30, 220, 41}, 4, 0, 100, 50, 30},
        {2, {20, 30, 40, 230}, 5, 0, 100, 0, 0}, {2, {20, 30, 40, 230}, 5, 0, 100, 50, 0}, {2, {20, 30, 40, 230}, 5, 0, 100, 100, 0}, {2, {20, 30, 40, 230}, 7, 0, 100, 25, 0}, {2, {20, 30, 220, 50}, 4, 0, 100, 25, 0}, {2, {20, 30, 220, 50}, 6, 0, 100, 25, 0},
        {6, {20, 30, 35, 230}, 5, 0, 100, 50, 0}, {6, {20, 30, 220, 45}, 4, 0, 100, 25, 0}, {10, {20, 30, 32, 230}, 5, 0, 100, 50, 0},
        {3, {20, 30, 32, 230}, 1, 0, 100, 50, 0}, {7, {20, 30, 36, 230}, 1, 0, 100, 50, 0}, {4, {20, 30, 32, 230}, 1, 0, 100, 50, 0}, {5, {20, 30, 32, 230}, 1, 0, 100, 50, 0}, {11, {20, 30, 32, 230}, 1, 0, 100, 50, 0}, {13, {20, 30, 32, 230}, 5, 0, 100, 50, 0},
    };
    for (unsigned c = 0; c < COUNT(cases); c++) for (int direction = 0; direction < ((cases[c].kind == 2 || cases[c].kind == 6 || cases[c].kind == 10) ? 3 : 1); direction++) {
        ThemeTrackDrawInfo i; memset(&i, 0, sizeof i); i.kind = cases[c].kind; i.bounds = cases[c].bounds; i.attributes = cases[c].attributes; i.min = cases[c].min; i.max = cases[c].max; i.value = cases[c].value;
        Boolean slider = i.kind == 2 || i.kind == 6 || i.kind == 10; if (slider) i.trackInfo.slider.thumbDir = direction; else if (i.kind < 2 || i.kind == 9) i.trackInfo.scrollbar.viewsize = cases[c].view;
        Boolean h = i.attributes & 1; Rect o;
        P("track %u kind %d attributes %d value %ld view %ld thumb %d\n", c, i.kind, i.attributes, (long)i.value, (long)cases[c].view, direction);
        memset(&o, 0, sizeof o); OSStatus e = GetThemeTrackBounds(&i, &o); P(" bounds err %ld", (long)e); rect(&o);
        memset(&o, 0, sizeof o); e = GetThemeTrackDragRect(&i, &o); P(" drag err %ld", (long)e); rect(&o); P("\n");
        RgnHandle thumb = NewRgn(); e = GetThemeTrackThumbRgn(&i, thumb); P(" thumb err %ld", (long)e); region(thumb);
        if (!EmptyRgn(thumb)) { int by[] = {-500, -20, -1, 0, 1, 7, 20, 500}; for (int k = 0; k < 8; k++) { Point off = {h ? 3 : by[k], h ? by[k] : 3}; SInt32 at = -77, v = -77; e = GetThemeTrackThumbPositionFromOffset(&i, off, &at); P(" offset %d err %ld pos %ld", by[k], (long)e, (long)at); e = GetThemeTrackLiveValue(&i, at, &v); P(" live err %ld %ld;", (long)e, (long)v); } P("\n");
            SInt32 at = -77; e = GetThemeTrackThumbPositionFromRegion(&i, thumb, &at); P(" from region err %ld %ld\n", (long)e, (long)at); }
        DisposeRgn(thumb);
        P(" hits"); Point p = {(i.bounds.top + i.bounds.bottom) / 2, (i.bounds.left + i.bounds.right) / 2}; int last = -1;
        for (int at = (h ? i.bounds.left : i.bounds.top) - 2; at < (h ? i.bounds.right : i.bounds.bottom) + 2; at++) { if (h) p.h = at; else p.v = at; AppearancePartCode part = 0; Boolean hit = HitTestThemeTrack(&i, p, &part); int now = hit ? part : -part - 1000; if (now != last) { P(" %d:%d", at, now); last = now; } } P("\n");
        clear(); e = DrawThemeTrack(&i, NULL, NULL, 0); char l[40]; sprintf(l, "track %u", c); drawn(l, e);
        if (slider) { clear(); e = DrawThemeTrackTickMarks(&i, 5, NULL, 0); sprintf(l, "ticks %u", c); drawn(l, e); }
        HIThemeTrackDrawInfo hi; memset(&hi, 0, sizeof hi); hi.kind = i.kind; hi.bounds = CGRectMake(i.bounds.left, i.bounds.top, i.bounds.right - i.bounds.left, i.bounds.bottom - i.bounds.top); hi.min = i.min; hi.max = i.max; hi.value = i.value; hi.attributes = i.attributes; hi.trackInfo.scrollbar = i.trackInfo.scrollbar;
        UInt32 n = 0; ControlPartCode parts[16]; e = HIThemeGetTrackParts(&hi, &n, 16, parts); P(" parts err %ld %lu:", (long)e, (unsigned long)n);
        for (UInt32 k = 0; k < n && k < 16; k++) { HIRect pb = {{0, 0}, {0, 0}}; OSStatus pe = HIThemeGetTrackPartBounds(&hi, parts[k], &pb); P(" %d err %ld", parts[k], (long)pe); hirect(&pb); P(";"); } P("\n");
        HIRect b = {{0, 0}, {0, 0}}; e = HIThemeGetTrackBounds(&hi, &b); P(" hi bounds err %ld", (long)e); hirect(&b); b = (HIRect){{0, 0}, {0, 0}}; e = HIThemeGetTrackDragRect(&hi, &b); P(" drag err %ld", (long)e); hirect(&b); HIShapeRef s = NULL; e = HIThemeGetTrackThumbShape(&hi, &s); P(" thumb err %ld", (long)e); shape(s);
        { HIPoint off = {h ? 7 : 3, h ? 3 : 7}; CGFloat at = -77; SInt32 v = -77; e = HIThemeGetTrackThumbPositionFromOffset(&hi, &off, &at); P(" hi offset 7 err %ld %g", (long)e, at); e = HIThemeGetTrackLiveValue(&hi, at, &v); P(" live err %ld %ld\n", (long)e, (long)v); }
    }
    Rect bars[] = {{20, 30, 220, 45}, {20, 30, 35, 230}, {20, 30, 220, 41}, {20, 30, 50, 45}};
    for (unsigned b = 0; b < 4; b++) for (int s = 0; s < 4; s++) { Rect o = {0, 0, 0, 0}; Boolean h = b == 1; OSStatus e = GetThemeScrollBarTrackRect(&bars[b], s, 0, h, &o); P("arrows %u state %d track err %ld", b, s, (long)e); rect(&o);
        Point p = {(bars[b].top + bars[b].bottom) / 2, (bars[b].left + bars[b].right) / 2}; int last = -1; P(" hits");
        for (int at = h ? bars[b].left : bars[b].top; at < (h ? bars[b].right : bars[b].bottom); at++) { if (h) p.h = at; else p.v = at; AppearancePartCode part = 0; Boolean hit = HitTestThemeScrollBarArrows(&bars[b], s, 0, h, p, &o, &part); int now = hit ? part : -part - 1000; if (now != last) { P(" %d:%d", at, now); last = now; } } P("\n"); }
}

// ---- Windows

static void windows(void) {
    P("== Windows\n");
    Rect c = {60, 40, 200, 260}; ThemeWindowMetrics m = {sizeof m, 16, 80, 0, 60, 0}; int regions[] = {0, 1, 2, 3, 5, 6, 7, 8, 32, 33, 41};
    ThemeWindowAttributes all = kThemeWindowHasGrow | kThemeWindowHasFullZoom | kThemeWindowHasCloseBox | kThemeWindowHasCollapseBox | kThemeWindowHasTitleText, sets[] = {all, kThemeWindowHasTitleText, all | kThemeWindowHasToolbarButton, all | kThemeWindowIsCollapsed, 0};
    for (int t = 0; t <= 12; t++) for (unsigned a = 0; a < COUNT(sets); a++) {
        for (unsigned r = 0; r < COUNT(regions); r++) { RgnHandle rgn = NewRgn(); OSStatus e = GetThemeWindowRegion(t, &c, kThemeStateActive, &m, sets[a], regions[r], rgn); P("window %d attributes %u region %d err %ld", t, a, regions[r], (long)e); region(rgn); DisposeRgn(rgn); }
        P("window %d attributes %u hits", t, a); int last = -1; for (int x = 34; x < 268; x++) { Point p = {50, x}; AppearanceRegionCode code = 77; Boolean hit = GetThemeWindowRegionHit(t, &c, kThemeStateActive, &m, sets[a], p, &code); int now = hit ? code : -1 - code; if (now != last) { P(" %d:%d", x, now); last = now; } } P("\n");
        if (a == 0) { clear(); OSStatus e = DrawThemeWindowFrame(t, &c, kThemeStateActive, &m, sets[a], NULL, 0); char l[40]; sprintf(l, "window %d", t); drawn(l, e); }
    }
    HIRect hc = {{40, 60}, {220, 140}}; int some[] = {0, 2, 8, 10};
    for (int t = 0; t < 4; t++) for (unsigned r = 0; r < COUNT(regions); r++) { HIThemeWindowDrawInfo i; memset(&i, 0, sizeof i); i.state = kThemeStateActive; i.windowType = some[t]; i.attributes = all; i.titleHeight = 16; i.titleWidth = 80; HIShapeRef s = NULL; OSStatus e = HIThemeGetWindowShape(&hc, &i, regions[r], &s); P("hi window %d region %d err %ld", some[t], regions[r], (long)e); shape(s); }
    for (int d = 0; d < 16; d++) for (int s = 0; s < 2; s++) { Point o = {100, 100}; Rect b = {0, 0, 0, 0}; OSStatus e = GetThemeStandaloneGrowBoxBounds(o, d, s, &b); P("grow direction %d small %d err %ld", d, s, (long)e); rect(&b);
        HIPoint hp = {100, 100}; HIThemeGrowBoxDrawInfo i = {0, kThemeStateActive, kHIThemeGrowBoxKindNormal, d, s}; HIRect hb = {{0, 0}, {0, 0}}; e = HIThemeGetGrowBoxBounds(&hp, &i, &hb); P(" hi err %ld", (long)e); hirect(&hb); P("\n");
        if (d == 5 || d == 10) { clear(); e = DrawThemeStandaloneGrowBox(o, d, s, kThemeStateActive); drawn("grow", e); } }
}

// ---- Where the simple pieces draw

static void pieces(void) {
    P("== Pieces\n");
    Rect r = {40, 50, 100, 200}, flat = {40, 50, 42, 200}, tall = {40, 50, 100, 52};
#define D(label, call) do { clear(); OSStatus e = call; drawn(label, e); } while (0)
    D("window header", DrawThemeWindowHeader(&r, 1)); D("list header", DrawThemeWindowListViewHeader(&r, 1)); D("placard", DrawThemePlacard(&r, 1)); D("edit frame", DrawThemeEditTextFrame(&r, 1)); D("edit frame inactive", DrawThemeEditTextFrame(&r, 0)); D("list frame", DrawThemeListBoxFrame(&r, 1));
    D("focus rect", DrawThemeFocusRect(&r, true)); D("focus rect off", DrawThemeFocusRect(&r, false)); D("primary group", DrawThemePrimaryGroup(&r, 1)); D("secondary group", DrawThemeSecondaryGroup(&r, 1)); D("separator", DrawThemeSeparator(&flat, 1)); D("separator tall", DrawThemeSeparator(&tall, 1)); D("separator thick", DrawThemeSeparator(&r, 1));
    D("modeless frame", DrawThemeModelessDialogFrame(&r, 1)); D("well", DrawThemeGenericWell(&r, 1, false)); D("well filled", DrawThemeGenericWell(&r, 1, true)); D("tab pane", DrawThemeTabPane(&r, 1)); D("tick", DrawThemeTickMark(&r, 1));
    for (int i = 0; i < 2; i++) D("chasing arrows", DrawThemeChasingArrows(&r, i, 1, NULL, 0));
    for (int o = 0; o < 4; o++) for (int s = 0; s < 4; s++) { char l[40]; sprintf(l, "popup arrow %d %d", o, s); D(l, DrawThemePopupArrow(&r, o, s, 1, NULL, 0)); }
    D("menu bar", DrawThemeMenuBarBackground(&r, 0, 0)); D("menu background", DrawThemeMenuBackground(&r, 0)); D("menu separator", DrawThemeMenuSeparator(&r));
    { Rect item = {60, 50, 78, 200}; D("menu item", DrawThemeMenuItem(&r, &item, 40, 100, kThemeMenuActive, kThemeMenuItemPlain, NULL, 0)); D("menu item selected", DrawThemeMenuItem(&r, &item, 40, 100, kThemeMenuSelected, kThemeMenuItemPlain, NULL, 0)); D("menu title selected", DrawThemeMenuTitle(&r, &item, kThemeMenuSelected, 0, NULL, 0)); }
    { RgnHandle rgn = NewRgn(); RectRgn(rgn, &r); D("focus region", DrawThemeFocusRegion(rgn, true)); DisposeRgn(rgn); }
    for (int k = 0; k <= 7; k++) { clear(); OSStatus e = ApplyThemeBackground(k, &r, 1, 32, true); P("apply background %d err %ld\n", k, (long)e); }
    D("bad state", DrawThemePlacard(&r, 99)); D("nil rect", DrawThemePlacard(NULL, 1));
    P("== State\n");
    clear(); RGBColor red = {0xFFFF, 0, 0}, blue = {0, 0, 0xFFFF}, out; RGBForeColor(&red); RGBBackColor(&blue); PenSize(3, 4); PenMode(srcXor); TextSize(33);
    ThemeDrawingState state = NULL; OSStatus e = GetThemeDrawingState(&state); P("get state err %ld nonnil %d\n", (long)e, state != NULL); PenState pen;
#define SHOW(label) do { GetPenState(&pen); GetForeColor(&out); P("%s fore %04x %04x %04x", label, out.red, out.green, out.blue); GetBackColor(&out); P(" back %04x %04x %04x pen %d %d mode %d size %d text mode %d\n", out.red, out.green, out.blue, pen.pnSize.v, pen.pnSize.h, pen.pnMode, GetPortTextSize(world), GetPortTextMode(world)); } while (0)
    SHOW("before"); e = NormalizeThemeDrawingState(); P("normalize err %ld\n", (long)e); SHOW("normalized"); e = SetThemeDrawingState(state, true); P("set state err %ld\n", (long)e); SHOW("restored");
    e = SetThemePen(kThemeBrushFocusHighlight, 32, true); P("pen err %ld\n", (long)e); SHOW("pen"); e = SetThemeBackground(kThemeBrushDialogBackgroundActive, 32, true); P("background err %ld\n", (long)e); SHOW("background"); e = SetThemeTextColor(kThemeTextColorDialogInactive, 32, true); P("text color err %ld\n", (long)e); SHOW("text color");
    P("bad pen err %ld bad background err %ld bad text err %ld\n", (long)SetThemePen(99, 32, true), (long)SetThemeBackground(99, 32, true), (long)SetThemeTextColor(99, 32, true));
    P("sound none err %ld bad err %ld drag err %ld end err %ld\n", (long)PlayThemeSound(0), (long)PlayThemeSound('xxxx'), (long)BeginThemeDragSound(0), (long)EndThemeDragSound());
    { Collection col = NewCollection(); e = GetTheme(col); P("get theme err %ld items %ld\n", (long)e, (long)CountCollectionItems(col)); for (SInt32 i = 1; i <= CountCollectionItems(col); i++) { CollectionTag tag; SInt32 id, size, at; GetIndexedCollectionItemInfo(col, i, &tag, &id, &size, &at); UInt32 t = EndianU32_NtoB(tag); P(" '%.4s' id %ld size %ld\n", (char *)&t, (long)id, (long)size); } DisposeCollection(col); }
}

int main(void) {
    Rect r = {0, 0, H, W}; QDErr e = NewGWorld(&world, 32, &r, NULL, NULL, 0);
    P("gworld err %d\n", e); LockPixels(GetGWorldPixMap(world)); SetGWorld(world, NULL);
    constants(); text(); buttons(); tabs(); tracks(); windows(); pieces();
    P("== End\n");
    return 0;
}
