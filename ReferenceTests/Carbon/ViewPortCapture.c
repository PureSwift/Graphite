// Prints what QuickDraw's port is like while a view draws itself in a window
// that composites: its origin, clip and visible region, next to the CGContext's
// transform and clip, and where what it paints comes out.

#include <Carbon/Carbon.h>
#include <stdio.h>
#include <stdlib.h>
#define P(...) do { printf(__VA_ARGS__); fflush(stdout); } while (0)
static WindowRef window; static HIViewRef outer, inner; static int painted;
static void rect(const char *n, const Rect *r) { P(" %s=%d,%d,%d,%d", n, r->left, r->top, r->right, r->bottom); }
static void state(const char *when) {
    CGrafPtr port; GDHandle device; GetGWorld(&port, &device); Rect r; RgnHandle g = NewRgn(); Point pen;
    P("  %s port=%s", when, port == GetWindowPort(window) ? "window" : "other");
    GetPortBounds(port, &r); rect("bounds", &r); GetPixBounds(GetPortPixMap(port), &r); rect("pixels", &r);
    GetPortVisibleRegion(port, g); GetRegionBounds(g, &r); rect("vis", &r); P("%s", IsRegionRectangular(g) ? "" : "*");
    GetPortClipRegion(port, g); GetRegionBounds(g, &r); rect("clip", &r);
    Point z = {0, 0}; LocalToGlobal(&z); P(" 0,0->%d,%d", z.h, z.v); GetPen(&pen); P(" pen=%d,%d\n", pen.h, pen.v); DisposeRgn(g);
}
static pascal OSStatus handler(EventHandlerCallRef next, EventRef e, void *ref) {
    UInt32 k = GetEventKind(e), c = GetEventClass(e);
    if (c == kEventClassHIObject && k == kEventHIObjectConstruct) { void *p = calloc(1, 4); return SetEventParameter(e, 'hioi', typeVoidPtr, 4, &p); }
    if (c == kEventClassHIObject && k == kEventHIObjectInitialize) return CallNextEventHandler(next, e);
    if (c == kEventClassHIObject) return noErr;
    if (c == kEventClassControl && k == kEventControlInitialize) { UInt32 f = 0; CallNextEventHandler(next, e); GetEventParameter(e, 'cftr', typeUInt32, NULL, 4, NULL, &f); f |= kControlSupportsEmbedding; SetEventParameter(e, 'cftr', typeUInt32, 4, &f); return noErr; }
    if (c == kEventClassControl && k == kEventControlDraw) {
        ControlRef v; GetEventParameter(e, '----', typeControlRef, NULL, 4, NULL, &v); CGContextRef cg = NULL; GetEventParameter(e, 'cntx', typeCGContextRef, NULL, 4, NULL, &cg);
        P(" draw %s\n", v == outer ? "outer" : v == inner ? "inner" : "?"); state("port");
        RgnHandle g = NULL; Rect r; if (GetEventParameter(e, 'rgnh', typeQDRgnHandle, NULL, 4, NULL, &g) == noErr) { GetRegionBounds(g, &r); P("  "); rect("region", &r); P("\n"); }
        CGAffineTransform m = CGContextGetCTM(cg); P("  ctm=%g,%g,%g,%g,%g,%g\n", m.a, m.b, m.c, m.d, m.tx, m.ty); CGRect b = CGContextGetClipBoundingBox(cg); P("  cgclip=%g,%g,%g,%g\n", b.origin.x, b.origin.y, b.size.width, b.size.height);
        RGBColor red = {0xffff, 0, 0}, green = {0, 0xffff, 0}; Rect p = {-5, -5, 10, 10}; RGBForeColor(v == outer ? &red : &green); PaintRect(&p); ForeColor(blackColor);
        MoveTo(3, 4); SetOrigin(7, 8); painted++; return noErr;
    }
    return eventNotHandledErr;
}
static void find(const char *label) {
    GWorldPtr old; GDHandle d; GetGWorld(&old, &d); SetPortWindowPort(window); SetOrigin(0, 0); P(" %s", label);
    for (int color = 0; color < 2; color++) { int l = 999, t = 999, r = -1, b = -1; for (int y = 0; y < 200; y++) for (int x = 0; x < 300; x++) { RGBColor c; GetCPixel(x, y, &c); Boolean hit = color ? c.green > 0xe000 && c.red < 0x2000 && c.blue < 0x2000 : c.red > 0xe000 && c.green < 0x2000 && c.blue < 0x2000; if (hit) { if (x < l) l = x; if (x > r) r = x; if (y < t) t = y; if (y > b) b = y; } } P(" %s at %d,%d..%d,%d", color ? "green" : "red", l, t, r, b); }
    P("\n"); SetGWorld(old, d);
}
int main(int argc, char **argv) {
    ProcessSerialNumber me = {0, kCurrentProcess}; TransformProcessType(&me, kProcessTransformToForegroundApplication); SetFrontProcess(&me);
    EventTypeSpec t[] = {{kEventClassHIObject, 1}, {kEventClassHIObject, 2}, {kEventClassHIObject, 3}, {kEventClassControl, kEventControlInitialize}, {kEventClassControl, kEventControlDraw}};
    CFStringRef name = CFSTR("org.graphite.probe.port"); HIViewRef content = NULL; HIObjectRegisterSubclass(name, CFSTR("com.apple.hiview"), 0, handler, 5, t, NULL, NULL);
    Rect r = {100, 100, 300, 400}; CreateNewWindow(kDocumentWindowClass, kWindowStandardDocumentAttributes | kWindowCompositingAttribute | kWindowStandardHandlerAttribute, &r, &window);
    HIViewFindByID(HIViewGetRoot(window), kHIViewWindowContentID, &content); HIObjectCreate(name, NULL, (HIObjectRef *)&outer); HIObjectCreate(name, NULL, (HIObjectRef *)&inner);
    HIRect f = {{40, 30}, {200, 140}}; HIViewSetFrame(outer, &f); f = (HIRect){{25, 35}, {100, 60}}; HIViewSetFrame(inner, &f); HIViewAddSubview(content, outer); HIViewAddSubview(outer, inner); HIViewSetVisible(outer, true); HIViewSetVisible(inner, true);
    SetPortWindowPort(window); state("before"); P("show\n"); ShowWindow(window); HIViewRender(outer); SetPortWindowPort(window); state("after"); find("pixels");
    P("part\n"); HIRect part = {{10, 12}, {20, 15}}; HIViewSetNeedsDisplayInRect(inner, &part, true); HIViewRender(inner); SetPortWindowPort(window); state("after");
    P("scrolled\n"); HIViewSetBoundsOrigin(outer, 5, 9); HIViewSetNeedsDisplay(outer, true); HIViewRender(outer); SetPortWindowPort(window); state("after"); find("pixels");
    P("image\n"); CGImageRef image = NULL; HIRect frame; OSStatus s = HIViewCreateOffscreenImage(inner, 0, &frame, &image); P(" = %ld frame %g,%g,%g,%g\n", (long)s, frame.origin.x, frame.origin.y, frame.size.width, frame.size.height); SetPortWindowPort(window); state("after");
    P("done %d\n", painted); return 0;
}
