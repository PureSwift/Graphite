// Prints what HIObject, HIView and HIGeometry answer: registering classes and
// the events that make an object, the tree of views and its order, frames,
// bounds and conversions, visibility, shapes and hits, layout, focus, and the
// events each call sends to the views it concerns. The views are the
// program's own, named by a letter, and draw nothing.

#include <Carbon/Carbon.h>
#include <setjmp.h>
#include <signal.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

#define P(...) do { printf(__VA_ARGS__); fflush(stdout); } while (0)
#define COUNT(a) (sizeof (a) / sizeof (a)[0])
// What a call that crashes the program leaves, and where to go on from.
static sigjmp_buf mark; static void crashed(int s) { siglongjmp(mark, s); }
#define T(label, what) do { sigjmp_buf was_; memcpy(was_, mark, sizeof was_); int s_ = sigsetjmp(mark, 1); alarm(15); if (!s_) { what; } else { logging = false; events[0] = 0; P(" %s %s\n", label, s_ == SIGALRM ? "never returned" : "crashed"); } alarm(0); memcpy(mark, was_, sizeof was_); } while (0)
#define E(label, call) T(label, logging = true; OSStatus e_ = (call); logging = false; P("%s err %ld", label, (long)e_); flush(); P("\n"))

static void hirect(const HIRect *r) { P(" %g %g %g %g", r->origin.x, r->origin.y, r->size.width, r->size.height); }

// ---- The views' class: each has a name, and logs what it is sent

typedef struct { HIViewRef view; char name; Boolean focusable, opaque; SInt16 focus; } Data;

static const CFStringRef kClass = CFSTR("org.graphite.probe.view"), kSub = CFSTR("org.graphite.probe.sub"), kPlain = CFSTR("org.graphite.probe.plain");
static char events[8192]; static Boolean logging; static Data *all[128]; static int made;

static void note(const char *format, ...) {
    if (!logging) return;
    va_list list; va_start(list, format); size_t n = strlen(events);
    vsnprintf(events + n, sizeof events - n, format, list); va_end(list);
}
static void flush(void) { if (events[0]) P(" sent%s", events); events[0] = 0; }

static char nameOf(HIViewRef v) {
    if (!v) return '-';
    for (int i = 0; i < made; i++) if (all[i] && all[i]->view == v) return all[i]->name;
    return '?';
}

static void four(char *s, UInt32 c) { if (c < 0x20202020) { sprintf(s, "%lu", (unsigned long)c); return; } for (int i = 0; i < 4; i++) s[i] = c >> (24 - 8 * i); s[4] = 0; }

static OSStatus handler(EventHandlerCallRef next, EventRef event, void *ref) {
    Data *d = ref; UInt32 c = GetEventClass(event), k = GetEventKind(event);
    if (c == kEventClassHIObject) {
        if (k == kEventHIObjectConstruct) {
            note(" construct");
            Data *data = calloc(1, sizeof *data);
            GetEventParameter(event, kEventParamHIObjectInstance, typeHIObjectRef, NULL, sizeof data->view, NULL, &data->view);
            data->name = '*'; data->focusable = false; if (made < 128) all[made++] = data;
            return SetEventParameter(event, kEventParamHIObjectInstance, typeVoidPtr, sizeof data, &data);
        }
        if (k == kEventHIObjectInitialize) {
            OSStatus e = CallNextEventHandler(next, event); char name = 0;
            if (GetEventParameter(event, 'name', typeChar, NULL, 1, NULL, &name) == noErr) d->name = name;
            note(" initialize:%c next %ld", d->name, (long)e);
            return noErr;
        }
        if (k == kEventHIObjectDestruct) { note(" destruct:%c", d->name); for (int i = 0; i < made; i++) if (all[i] == d) all[i] = NULL; free(d); return noErr; }
        note(" object%lu:%c", (unsigned long)k, d->name);
        return eventNotHandledErr;
    }
    if (c == kEventClassControl) {
        switch (k) {
        case kEventControlInitialize: {
            OSStatus e = CallNextEventHandler(next, event); UInt32 features = 0;
            GetEventParameter(event, kEventParamControlFeatures, typeUInt32, NULL, 4, NULL, &features);
            note(" init:%c next %ld features %08lx", d->name, (long)e, (unsigned long)features);
            features |= kHIViewFeatureAllowsSubviews; SetEventParameter(event, kEventParamControlFeatures, typeUInt32, 4, &features);
            return noErr; }
        case kEventControlBoundsChanged: {
            UInt32 attributes = 0; Rect was = {0, 0, 0, 0}, now = {0, 0, 0, 0};
            GetEventParameter(event, kEventParamAttributes, typeUInt32, NULL, 4, NULL, &attributes);
            GetEventParameter(event, kEventParamOriginalBounds, typeQDRectangle, NULL, 8, NULL, &was); GetEventParameter(event, kEventParamCurrentBounds, typeQDRectangle, NULL, 8, NULL, &now);
            note(" bounds:%c/%lx(%d,%d,%d,%d>%d,%d,%d,%d)", d->name, (unsigned long)attributes, was.top, was.left, was.bottom, was.right, now.top, now.left, now.bottom, now.right);
            return eventNotHandledErr; }
        case kEventControlOwningWindowChanged: {
            WindowRef a = NULL, b = NULL; GetEventParameter(event, kEventParamControlOriginalOwningWindow, typeWindowRef, NULL, 4, NULL, &a); GetEventParameter(event, kEventParamControlCurrentOwningWindow, typeWindowRef, NULL, 4, NULL, &b);
            note(" window:%c(%d>%d)", d->name, a != NULL, b != NULL); return eventNotHandledErr; }
        case kEventControlAddedSubControl: case kEventControlRemovingSubControl: {
            ControlRef sub = NULL; GetEventParameter(event, kEventParamControlSubControl, typeControlRef, NULL, 4, NULL, &sub);
            note(k == kEventControlAddedSubControl ? " added:%c<%c" : " removing:%c<%c", d->name, nameOf(sub)); return eventNotHandledErr; }
        case kEventControlDraw: note(" draw:%c", d->name); return noErr;
        case kEventControlHitTest: {
            HIPoint at; HIRect b; GetEventParameter(event, kEventParamMouseLocation, typeHIPoint, NULL, sizeof at, NULL, &at); HIViewGetBounds(d->view, &b);
            ControlPartCode part = CGRectContainsPoint(b, at) ? 7 : 0; note(" hit:%c(%g,%g)", d->name, at.x, at.y);
            SetEventParameter(event, kEventParamControlPart, typeControlPartCode, sizeof part, &part); return noErr; }
        case kEventControlGetPartRegion: {
            ControlPartCode part = 0; GetEventParameter(event, kEventParamControlPart, typeControlPartCode, NULL, sizeof part, NULL, &part); note(" region:%c/%d", d->name, part); return eventNotHandledErr; }
        case kEventControlSetFocusPart: {
            ControlPartCode part = 0; GetEventParameter(event, kEventParamControlPart, typeControlPartCode, NULL, sizeof part, NULL, &part); note(" focus:%c/%d", d->name, part);
            if (!d->focusable) return eventNotHandledErr;
            if (part == kControlFocusNextPart || part == kControlFocusPrevPart) d->focus = d->focus ? 0 : 3; else d->focus = part;
            SetEventParameter(event, kEventParamControlPart, typeControlPartCode, sizeof d->focus, &d->focus); return noErr; }
        case kEventControlGetFocusPart: { note(" getfocus:%c", d->name); if (!d->focusable) return eventNotHandledErr; SetEventParameter(event, kEventParamControlPart, typeControlPartCode, sizeof d->focus, &d->focus); return noErr; }
        case kEventControlGetOptimalBounds: note(" optimal:%c", d->name); return eventNotHandledErr;
        case kEventControlGetSizeConstraints: note(" constraints:%c", d->name); return eventNotHandledErr;
        default: note(" control%lu:%c", (unsigned long)k, d->name); return eventNotHandledErr;
        }
    }
    return eventNotHandledErr;
}

static const EventTypeSpec kinds[] = {
    {kEventClassHIObject, kEventHIObjectConstruct}, {kEventClassHIObject, kEventHIObjectInitialize}, {kEventClassHIObject, kEventHIObjectDestruct}, {kEventClassHIObject, kEventHIObjectIsEqual}, {kEventClassHIObject, kEventHIObjectPrintDebugInfo},
    {kEventClassControl, kEventControlInitialize}, {kEventClassControl, kEventControlDispose}, {kEventClassControl, kEventControlHit}, {kEventClassControl, kEventControlHitTest}, {kEventClassControl, kEventControlDraw},
    {kEventClassControl, kEventControlApplyBackground}, {kEventClassControl, kEventControlSetFocusPart}, {kEventClassControl, kEventControlGetFocusPart}, {kEventClassControl, kEventControlActivate}, {kEventClassControl, kEventControlDeactivate},
    {kEventClassControl, kEventControlClick}, {kEventClassControl, kEventControlGetOptimalBounds}, {kEventClassControl, kEventControlBoundsChanged}, {kEventClassControl, kEventControlOwningWindowChanged}, {kEventClassControl, kEventControlAddedSubControl},
    {kEventClassControl, kEventControlRemovingSubControl}, {kEventClassControl, kEventControlGetPartRegion}, {kEventClassControl, kEventControlGetPartBounds}, {kEventClassControl, kEventControlValueFieldChanged}, {kEventClassControl, kEventControlTitleChanged},
    {kEventClassControl, kEventControlHiliteChanged}, {kEventClassControl, kEventControlEnabledStateChanged}, {kEventClassControl, kEventControlVisibilityChanged}, {kEventClassControl, kEventControlGetSizeConstraints}, {kEventClassControl, kEventControlGetNextFocusCandidate},
    {kEventClassControl, kEventControlLayoutInfoChanged}, {kEventClassControl, kEventControlInvalidateForSizeChange}, {kEventClassControl, kEventControlTrackingAreaEntered}, {kEventClassControl, kEventControlTrackingAreaExited},
};

static HIViewRef view(char name) {
    EventRef init; HIObjectRef o = NULL; CreateEvent(NULL, kEventClassHIObject, kEventHIObjectInitialize, 0, 0, &init); SetEventParameter(init, 'name', typeChar, 1, &name);
    HIObjectCreate(kClass, init, &o); ReleaseEvent(init);
    if (o) HIViewSetVisible((HIViewRef)o, true);
    return (HIViewRef)o;
}
static Data *data(HIViewRef v) { return HIObjectDynamicCast((HIObjectRef)v, kClass); }
static HIViewRef at(char name, HIViewRef parent, float x, float y, float w, float h) {
    HIViewRef v = view(name); HIRect f = {{x, y}, {w, h}}; HIViewSetFrame(v, &f);
    if (parent) HIViewAddSubview(parent, v); // It takes over the reference.
    return v;
}
static void order(const char *label, HIViewRef parent) {
    P("%s count %ld first %c last %c forward", label, (long)HIViewCountSubviews(parent), nameOf(HIViewGetFirstSubview(parent)), nameOf(HIViewGetLastSubview(parent)));
    for (HIViewRef v = HIViewGetFirstSubview(parent); v; v = HIViewGetNextView(v)) P(" %c", nameOf(v));
    P(" back"); for (HIViewRef v = HIViewGetLastSubview(parent); v; v = HIViewGetPreviousView(v)) P(" %c", nameOf(v));
    P(" indexed"); for (CFIndex i = 0; i <= HIViewCountSubviews(parent) + 1; i++) { HIViewRef v = NULL; OSStatus e = HIViewGetIndexedSubview(parent, i, &v); P(" %ld:%ld:%c", (long)i, (long)e, nameOf(v)); } P("\n");
}
static void places(const char *label, HIViewRef v) {
    HIRect f = {{-7, -7}, {-7, -7}}, b = f; Rect c = {-7, -7, -7, -7}; OSStatus e = HIViewGetFrame(v, &f), g = HIViewGetBounds(v, &b); GetControlBounds(v, &c);
    P("%s %c frame err %ld", label, nameOf(v), (long)e); hirect(&f); P(" bounds err %ld", (long)g); hirect(&b); P(" control %d %d %d %d\n", c.top, c.left, c.bottom, c.right);
}
static void shape(HIShapeRef s) {
    if (!s) { P(" nil"); return; }
    HIRect b; HIShapeGetBounds(s, &b); hirect(&b); P("%s%s", HIShapeIsEmpty(s) ? " empty" : "", HIShapeIsRectangular(s) ? " rect" : ""); CFRelease(s);
}
static WindowRef window(WindowAttributes more) {
    Rect r = {100, 100, 400, 500}; WindowRef w = NULL; OSStatus e = CreateNewWindow(kDocumentWindowClass, kWindowStandardHandlerAttribute | kWindowCloseBoxAttribute | more, &r, &w);
    P("window err %ld\n", (long)e); return w;
}
static HIViewRef content(WindowRef w) { HIViewRef v = NULL; HIViewFindByID(HIViewGetRoot(w), kHIViewWindowContentID, &v); return v; }

// ---- HIObject

static void objects(void) {
    P("== Objects\n");
    HIObjectClassRef class = NULL, sub = NULL, plain = NULL, again = NULL; EventHandlerUPP upp = NewEventHandlerUPP(handler);
    OSStatus e = HIObjectRegisterSubclass(kClass, kHIViewClassID, 0, upp, COUNT(kinds), kinds, NULL, &class); P("register err %ld nonnil %d\n", (long)e, class != NULL);
    e = HIObjectRegisterSubclass(kClass, kHIViewClassID, 0, upp, COUNT(kinds), kinds, NULL, &again); P("register twice err %ld nonnil %d\n", (long)e, again != NULL);
    e = HIObjectRegisterSubclass(kSub, kClass, 0, upp, COUNT(kinds), kinds, NULL, &sub); P("register subclass err %ld\n", (long)e);
    e = HIObjectRegisterSubclass(kPlain, NULL, 0, upp, 5, kinds, NULL, &plain); P("register plain err %ld\n", (long)e);
    again = NULL; e = HIObjectRegisterSubclass(CFSTR("org.graphite.probe.x"), CFSTR("org.graphite.no.such"), 0, upp, COUNT(kinds), kinds, NULL, &again); P("register bad base err %ld nonnil %d\n", (long)e, again != NULL);
    T("register nil name", e = HIObjectRegisterSubclass(NULL, kHIViewClassID, 0, upp, COUNT(kinds), kinds, NULL, &again); P("register nil name err %ld\n", (long)e));
    again = NULL; T("register nil proc", e = HIObjectRegisterSubclass(CFSTR("org.graphite.probe.n"), kHIViewClassID, 0, NULL, 0, NULL, NULL, &again); P("register nil proc err %ld\n", (long)e); if (!e && again) { e = HIObjectUnregisterClass(again); P("unregister it err %ld\n", (long)e); });
    e = HIObjectRegisterSubclass(CFSTR("org.graphite.probe.c"), kHIViewClassID, 0, upp, 1, kinds + 1, NULL, &again); P("register without construct err %ld\n", (long)e);
    HIObjectRef o = NULL, p = NULL, s = NULL;
    E("create bad", HIObjectCreate(CFSTR("org.graphite.no.such"), NULL, &o)); E("create nil", HIObjectCreate(NULL, NULL, &o));
    E("create", HIObjectCreate(kClass, NULL, &o)); E("create subclass", HIObjectCreate(kSub, NULL, &s)); E("create plain", HIObjectCreate(kPlain, NULL, &p));
    HIObjectRef os[] = {o, s, p, NULL}; CFStringRef ids[] = {kClass, kSub, kPlain, kHIViewClassID, CFSTR("com.apple.hiobject"), CFSTR("org.graphite.no.such")};
    for (int i = 0; i < 3; i++) { if (!os[i]) { P("object %d nil\n", i); continue; }
        CFStringRef id = HIObjectCopyClassID(os[i]); char b[99] = "nil"; if (id) { CFStringGetCString(id, b, 99, kCFStringEncodingUTF8); CFRelease(id); } P("object %d class %s retain %ld of", i, b, (long)CFGetRetainCount(os[i]));
        for (unsigned k = 0; k < COUNT(ids); k++) P(" %d/%d", HIObjectIsOfClass(os[i], ids[k]), HIObjectDynamicCast(os[i], ids[k]) != NULL);
        P(" target back %d valid %d\n", HIObjectFromEventTarget(HIObjectGetEventTarget(os[i])) == os[i], i < 2 ? HIViewIsValid((HIViewRef)os[i]) : -1); }
    P("application target object nil %d\n", HIObjectFromEventTarget(GetApplicationEventTarget()) == NULL);
    P("archiving ignored %d", HIObjectIsArchivingIgnored(p)); e = HIObjectSetArchivingIgnored(p, true); P(" err %ld then %d\n", (long)e, HIObjectIsArchivingIgnored(p));
    { CFDictionaryRef d = (CFDictionaryRef)-1; e = HIObjectCopyCustomArchiveData(p, &d); P("custom data err %ld nil %d\n", (long)e, d == NULL); CFStringRef k = CFSTR("k"), v = CFSTR("v"); CFDictionaryRef n = CFDictionaryCreate(NULL, (const void **)&k, (const void **)&v, 1, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
      e = HIObjectSetCustomArchiveData(p, n); P("set custom data err %ld", (long)e); d = NULL; e = HIObjectCopyCustomArchiveData(p, &d); P(" copy err %ld count %ld same %d\n", (long)e, d ? (long)CFDictionaryGetCount(d) : -1L, d == n); }
    for (UInt32 position = 0; position <= 4; position++) { e = HIObjectAddDelegate(p, o, position); P("add delegate at %lu err %ld\n", (unsigned long)position, (long)e); }
    e = HIObjectAddDelegate(p, s, kHIDelegateBefore); P("add second before err %ld\n", (long)e); // Adding p to itself recurses until the stack is gone.
    { CFDictionaryRef d = NULL; e = HIObjectCopyDelegates(p, &d); P("delegates err %ld count %ld", (long)e, d ? (long)CFDictionaryGetCount(d) : -1L);
      if (d) { CFStringRef keys[] = {kHIDelegateBeforeKey, kHIDelegateAfterKey}; for (int k = 0; k < 2; k++) { CFArrayRef a = CFDictionaryGetValue(d, keys[k]); P(" %s", k ? "after" : "before"); if (a) for (CFIndex i = 0; i < CFArrayGetCount(a); i++) { const void *x = CFArrayGetValueAtIndex(a, i); P(" %c", x == o ? 'o' : x == s ? 's' : x == p ? 'p' : '?'); } else P(" nil"); } } P("\n"); }
    e = HIObjectRemoveDelegate(p, o, kHIDelegateAfter); P("remove delegate after err %ld", (long)e); e = HIObjectRemoveDelegate(p, o, kHIDelegateBefore); P(" before err %ld", (long)e); e = HIObjectRemoveDelegate(p, o, kHIDelegateAfter); P(" again err %ld\n", (long)e);
    HIObjectRemoveDelegate(p, s, kHIDelegateBefore);
    E("unregister in use", HIObjectUnregisterClass(plain)); E("unregister with subclass", HIObjectUnregisterClass(class));
    logging = true; if (p) CFRelease(p); P("release plain"); flush(); P("\n"); if (s) CFRelease(s); P("release subclass"); flush(); P("\n"); if (o) CFRelease(o); P("release view"); flush(); P("\n"); logging = false;
    E("unregister", HIObjectUnregisterClass(plain)); E("unregister nil", HIObjectUnregisterClass(NULL));
}

// ---- The tree

static void tree(void) {
    P("== Tree\n");
    WindowRef w = window(kWindowCompositingAttribute); HIViewRef root = HIViewGetRoot(w), c = content(w); P("root %d content %d super is root %d root's super nil %d compositing %d\n", root != NULL, c != NULL, HIViewGetSuperview(c) == root, HIViewGetSuperview(root) == NULL, HIViewIsCompositingEnabled(c));
    places("content", c); places("root", root);
    HIViewRef a = view('a'), b = view('b'), d = view('d'), g = view('g'); places("new", a); P("new visible %d latent %d window %d super %c retain %ld\n", HIViewIsVisible(a), HIViewIsLatentlyVisible(a), HIViewGetWindow(a) != NULL, nameOf(HIViewGetSuperview(a)), (long)CFGetRetainCount(a));
    E("add a", HIViewAddSubview(c, a)); P("retain %ld visible %d window %d\n", (long)CFGetRetainCount(a), HIViewIsVisible(a), HIViewGetWindow(a) == w); E("add b", HIViewAddSubview(c, b)); E("add d", HIViewAddSubview(c, d)); E("add g to a", HIViewAddSubview(a, g)); order("order", c); order("in a", a);
    E("add a again", HIViewAddSubview(c, a)); order("order", c); E("add to itself", HIViewAddSubview(b, b)); // Adding a to its subview g never returns.
    E("add nil", HIViewAddSubview(c, NULL)); E("add to nil", HIViewAddSubview(NULL, a)); E("remove nil", HIViewRemoveFromSuperview(NULL)); E("remove root", HIViewRemoveFromSuperview(root));
    struct { HIViewRef v; int op; HIViewRef other; const char *l; } z[] = {{a, 1, NULL, "a to top"}, {a, 2, NULL, "a to bottom"}, {a, 1, b, "a above b"}, {d, 2, b, "d below b"}, {b, 2, a, "b below a"}, {a, 1, a, "a above itself"}, {a, 1, g, "a above its subview"}, {a, 3, NULL, "a bad op"}, {NULL, 1, NULL, "nil"}};
    for (unsigned i = 0; i < COUNT(z); i++) { E(z[i].l, HIViewSetZOrder(z[i].v, z[i].op, z[i].other)); order("order", c); }
    E("move g to c", HIViewAddSubview(c, g)); order("order", c); order("in a", a); E("remove b", HIViewRemoveFromSuperview(b)); order("order", c); P("b window %d super %c visible %d retain %ld\n", HIViewGetWindow(b) != NULL, nameOf(HIViewGetSuperview(b)), HIViewIsVisible(b), (long)CFGetRetainCount(b)); E("remove b again", HIViewRemoveFromSuperview(b));
    T("nil count", P("nil count %ld\n", (long)HIViewCountSubviews(NULL))); T("nil first", P("nil first %c next %c\n", nameOf(HIViewGetFirstSubview(NULL)), nameOf(HIViewGetNextView(NULL))));
    { ControlID id = {'prob', 5}, o = {1, 1}; HIViewRef f = NULL; OSStatus e = HIViewGetID(a, &o); P("id err %ld %ld %ld", (long)e, (long)o.signature, (long)o.id); e = HIViewSetID(g, id); P(" set err %ld", (long)e); e = HIViewFindByID(root, id, &f); P(" find err %ld %c", (long)e, nameOf(f)); id.id = 6; f = NULL; e = HIViewFindByID(root, id, &f); P(" missing err %ld %c", (long)e, nameOf(f)); e = HIViewFindByID(NULL, id, &f); P(" in nil err %ld\n", (long)e); }
    { HIViewKind k = {1, 1}; char s[9], t[9]; OSStatus e = HIViewGetKind(a, &k); four(s, k.signature); four(t, k.kind); P("kind err %ld %s %s", (long)e, s, t); e = HIViewGetKind(c, &k); four(s, k.signature); four(t, k.kind); P(" content err %ld %s %s", (long)e, s, t); e = HIViewGetKind(root, &k); four(s, k.signature); four(t, k.kind); P(" root err %ld %s %s\n", (long)e, s, t); }
    logging = true; CFRelease(b); P("release b"); flush(); P("\n"); CFRelease(g); CFRelease(d); CFRelease(a); P("release the rest"); flush(); P("\n"); DisposeWindow(w); P("dispose window"); flush(); P("\n"); logging = false;
}

// ---- Frames, bounds and conversions

static void conversions(const char *label, HIViewRef a, HIViewRef b) {
    HIPoint p = {10, 20}; OSStatus e = HIViewConvertPoint(&p, a, b); HIRect r = {{1, 2}, {3, 4}}; OSStatus f = HIViewConvertRect(&r, a, b); RgnHandle g = NewRgn(); SetRectRgn(g, 5, 6, 15, 26); OSStatus h = HIViewConvertRegion(g, a, b); Rect q; GetRegionBounds(g, &q); DisposeRgn(g);
    P("convert %s point err %ld %g %g rect err %ld", label, (long)e, p.x, p.y, (long)f); hirect(&r); P(" region err %ld %d %d %d %d\n", (long)h, q.top, q.left, q.bottom, q.right);
}

static void geometry(void) {
    P("== Geometry\n"); P("scale %g\n", HIGetScaleFactor());
    WindowRef w = window(kWindowCompositingAttribute); HIViewRef c = content(w), a = at('a', c, 10, 20, 200, 150), b = at('b', a, 30, 40, 50, 60), d = at('d', c, 100, 100, 80, 80); places("a", a); places("b", b); places("d", d);
    HIRect frames[] = {{{12, 24}, {200, 150}}, {{12, 24}, {220, 160}}, {{12, 24}, {220, 160}}, {{10.5, 20.25}, {100.5, 50.75}}, {{10.6, 20.6}, {100.6, 50.6}}, {{5, 5}, {-10, 20}}, {{-30, -40}, {10, 10}}, {{0, 0}, {40000, 10}}, {{10, 20}, {200, 150}}};
    for (unsigned i = 0; i < COUNT(frames); i++) { char l[40]; sprintf(l, "set frame %u", i); E(l, HIViewSetFrame(a, &frames[i])); places(" a", a); places(" b", b); }
    E("set frame nil view", HIViewSetFrame(NULL, &frames[0])); E("set frame nil", HIViewSetFrame(a, NULL)); { HIRect r; E("get frame nil view", HIViewGetFrame(NULL, &r)); E("get frame nil", HIViewGetFrame(a, NULL)); E("get bounds nil", HIViewGetBounds(a, NULL)); }
    E("move by", HIViewMoveBy(a, 5, -3)); places(" a", a); E("move by 0", HIViewMoveBy(a, 0, 0)); E("move by half", HIViewMoveBy(a, 0.5, 0.5)); places(" a", a); E("place at", HIViewPlaceInSuperviewAt(a, 10, 20)); places(" a", a); E("place there again", HIViewPlaceInSuperviewAt(a, 10, 20));
    E("bounds origin", HIViewSetBoundsOrigin(a, 7, 9)); places(" a", a); places(" b", b); E("bounds origin again", HIViewSetBoundsOrigin(a, 7, 9));
    conversions("a to content", a, c); conversions("b to content", b, c); conversions("content to b", c, b); conversions("b to d", b, d); conversions("d to b", d, b); T("convert", conversions("b to nil", b, NULL)); T("convert", conversions("nil to b", NULL, b)); conversions("a to a", a, a); T("convert", conversions("nil to nil", NULL, NULL));
    { HIViewRef loose = view('l'); conversions("b to loose", b, loose); CFRelease(loose); }
    HICoordinateSpace spaces[] = {kHICoordSpace72DPIGlobal, kHICoordSpaceScreenPixel, kHICoordSpaceWindow, kHICoordSpaceView}; void *things[] = {NULL, NULL, w, b};
    for (int i = 0; i < 4; i++) for (int j = 0; j < 4; j++) { HIPoint p = {10, 20}; HIRect r = {{1, 2}, {3, 4}}; HISize s = {5, 6}; HIPointConvert(&p, spaces[i], things[i], spaces[j], things[j]); HIRectConvert(&r, spaces[i], things[i], spaces[j], things[j]); HISizeConvert(&s, spaces[i], things[i], spaces[j], things[j]); P("space %d to %d point %g %g rect", i + 1, j + 1, p.x, p.y); hirect(&r); P(" size %g %g\n", s.width, s.height); }
    E("bounds origin back", HIViewSetBoundsOrigin(a, 0, 0)); { Rect r = {30, 40, 90, 140}; logging = true; SetControlBounds(b, &r); logging = false; P("set control bounds"); flush(); P("\n"); places(" b", b); logging = true; MoveControl(b, 1, 2); SizeControl(b, 33, 44); logging = false; P("move and size control"); flush(); P("\n"); places(" b", b); }
    E("scroll", HIViewScrollRect(a, NULL, 3, 4)); E("scroll nil", HIViewScrollRect(NULL, NULL, 3, 4)); { HIRect r = {{0, 0}, {20, 20}}; E("scroll rect", HIViewScrollRect(a, &r, 3, 4)); }
    { HISize m = {-7, -7}, x = {-7, -7}; logging = true; OSStatus e = HIViewGetSizeConstraints(a, &m, &x); logging = false; P("constraints err %ld %g %g %g %g", (long)e, m.width, m.height, x.width, x.height); flush(); P("\n"); HIRect o = {{-7, -7}, {-7, -7}}; CGFloat base = -7; logging = true; e = HIViewGetOptimalBounds(a, &o, &base); logging = false; P("optimal err %ld", (long)e); hirect(&o); P(" base %g", base); flush(); P("\n"); }
    DisposeWindow(w);
}

// ---- What a view keeps

static void state(void) {
    P("== State\n");
    WindowRef w = window(kWindowCompositingAttribute); ShowWindow(w); P("shown %d\n", IsWindowVisible(w)); HIViewRef c = content(w), a = at('a', c, 10, 20, 200, 150), b = at('b', a, 30, 40, 50, 60);
#define SEEN(l) P(l " a visible %d latent %d b visible %d latent %d\n", HIViewIsVisible(a), HIViewIsLatentlyVisible(a), HIViewIsVisible(b), HIViewIsLatentlyVisible(b))
    SEEN("start"); E("hide a", HIViewSetVisible(a, false)); SEEN("hidden a"); E("hide a again", HIViewSetVisible(a, false)); E("hide b", HIViewSetVisible(b, false)); SEEN("hidden both"); E("show a", HIViewSetVisible(a, true)); SEEN("shown a"); E("show b", HIViewSetVisible(b, true)); SEEN("shown both");
#define ENABLED(l) do { Boolean x = 9, y = 9; Boolean m = HIViewIsEnabled(a, &x), n = HIViewIsEnabled(b, &y); P(l " a enabled %d latent %d b enabled %d latent %d\n", m, x, n, y); } while (0)
    ENABLED("start"); E("disable a", HIViewSetEnabled(a, false)); ENABLED("disabled a"); E("disable a again", HIViewSetEnabled(a, false)); E("disable b", HIViewSetEnabled(b, false)); E("enable a", HIViewSetEnabled(a, true)); ENABLED("enabled a"); E("enable b", HIViewSetEnabled(b, true)); ENABLED("enabled both");
#define ACTIVE(l) do { Boolean x = 9, y = 9; Boolean m = HIViewIsActive(a, &x), n = HIViewIsActive(b, &y); P(l " a active %d latent %d b active %d latent %d\n", m, x, n, y); } while (0)
    ACTIVE("start"); E("deactivate a", HIViewSetActivated(a, false)); ACTIVE("deactivated a"); E("deactivate a again", HIViewSetActivated(a, false)); E("activate a", HIViewSetActivated(a, true)); ACTIVE("activated a");
    P("values %ld %ld %ld %ld\n", (long)HIViewGetValue(a), (long)HIViewGetMinimum(a), (long)HIViewGetMaximum(a), (long)HIViewGetViewSize(a));
#define VALUES(l, call) do { E(l, call); P(" values %ld %ld %ld %ld\n", (long)HIViewGetValue(a), (long)HIViewGetMinimum(a), (long)HIViewGetMaximum(a), (long)HIViewGetViewSize(a)); } while (0)
    VALUES("value over", HIViewSetValue(a, 5)); VALUES("maximum", HIViewSetMaximum(a, 100)); VALUES("value", HIViewSetValue(a, 50)); VALUES("value same", HIViewSetValue(a, 50)); VALUES("minimum", HIViewSetMinimum(a, 60)); VALUES("maximum under", HIViewSetMaximum(a, 40)); VALUES("value high", HIViewSetValue(a, 1000)); VALUES("value low", HIViewSetValue(a, -1000)); VALUES("view size", HIViewSetViewSize(a, 10)); VALUES("view size negative", HIViewSetViewSize(a, -10));
    { CFStringRef s = HIViewCopyText(a); P("text nil %d length %ld\n", s == NULL, s ? (long)CFStringGetLength(s) : -1L); E("set text", HIViewSetText(a, CFSTR("Hello"))); s = HIViewCopyText(a); char t[40] = ""; if (s) CFStringGetCString(s, t, 40, kCFStringEncodingUTF8); P("text \"%s\"\n", t); E("set text same", HIViewSetText(a, CFSTR("Hello"))); E("set text nil", HIViewSetText(a, NULL)); s = HIViewCopyText(a); P("text nil %d\n", s == NULL); }
    { UInt32 id = 77; OSStatus e = HIViewGetCommandID(a, &id); P("command err %ld %lu", (long)e, (unsigned long)id); e = HIViewSetCommandID(a, 'abcd'); id = 0; HIViewGetCommandID(a, &id); P(" set err %ld %lx\n", (long)e, (unsigned long)id); }
    for (int i = 0; i < 4; i++) { HIViewPartCode parts[] = {1, 1, 254, 0}; char l[30]; sprintf(l, "hilite %d", parts[i]); E(l, HIViewSetHilite(a, parts[i])); P(" hilite %d\n", GetControlHilite(a)); }
    { OptionBits o = 77; OSStatus e = HIViewGetAttributes(a, &o); P("attributes err %ld %lx", (long)e, (unsigned long)o); OptionBits sets[] = {1, 2, 4, 0x80}; for (int i = 0; i < 4; i++) { e = HIViewChangeAttributes(a, sets[i], 0); HIViewGetAttributes(a, &o); P(" set %lx err %ld %lx", (unsigned long)sets[i], (long)e, (unsigned long)o); } e = HIViewChangeAttributes(a, 0, 1); HIViewGetAttributes(a, &o); P(" clear err %ld %lx", (long)e, (unsigned long)o); e = HIViewChangeAttributes(a, 1, 1); HIViewGetAttributes(a, &o); P(" both err %ld %lx\n", (long)e, (unsigned long)o); }
    { HIViewFeatures f = 0; OSStatus e = HIViewGetFeatures(a, &f); P("features err %ld %08lx", (long)e, (unsigned long)f); e = HIViewChangeFeatures(a, kHIViewFeatureIsOpaque | kHIViewFeatureIgnoresClicks, kHIViewFeatureAllowsSubviews); HIViewGetFeatures(a, &f); P(" change err %ld %08lx", (long)e, (unsigned long)f); e = HIViewChangeFeatures(a, 0xFFFFFFFF, 0); HIViewGetFeatures(a, &f); P(" all err %ld %08lx", (long)e, (unsigned long)f); e = HIViewChangeFeatures(a, 0, 0xFFFFFFFF); HIViewGetFeatures(a, &f); P(" none err %ld %08lx", (long)e, (unsigned long)f); HIViewGetFeatures(c, &f); P(" content %08lx", (unsigned long)f); HIViewGetFeatures(HIViewGetRoot(w), &f); P(" root %08lx\n", (unsigned long)f); HIViewChangeFeatures(a, kHIViewFeatureAllowsSubviews, 0); }
    P("drawing enabled %d", HIViewIsDrawingEnabled(a)); OSStatus e = HIViewSetDrawingEnabled(a, false); P(" off err %ld a %d b %d", (long)e, HIViewIsDrawingEnabled(a), HIViewIsDrawingEnabled(b)); e = HIViewSetDrawingEnabled(a, false); e = HIViewSetDrawingEnabled(a, true); P(" off twice, on %d", HIViewIsDrawingEnabled(a)); e = HIViewSetDrawingEnabled(a, true); P(" on again err %ld %d\n", (long)e, HIViewIsDrawingEnabled(a)); while (!HIViewIsDrawingEnabled(a)) HIViewSetDrawingEnabled(a, true);
    { HIThemeTextInfo t; memset(&t, 0xEE, sizeof t); t.version = 0; e = HIViewGetThemeTextInfo(a, 0, 0, &t); P("text info err %ld state %lu font %u h %u v %u options %lx trunc %u lines %lu\n", (long)e, (unsigned long)t.state, t.fontID, t.horizontalFlushness, t.verticalFlushness, (unsigned long)t.options, t.truncationPosition, (unsigned long)t.truncationMaxLines);
      P("flush err %ld vertical err %ld truncation err %ld bad err %ld font nil err %ld\n", (long)HIViewSetTextHorizontalFlush(a, 0, 2), (long)HIViewSetTextVerticalFlush(a, 0, 1), (long)HIViewSetTextTruncation(a, 0, 3), (long)HIViewSetTextHorizontalFlush(a, 0, 99), (long)HIViewSetTextFont(a, 0, NULL)); memset(&t, 0xEE, sizeof t); e = HIViewGetThemeTextInfo(a, 0, 0, &t); P("text info err %ld font %u h %u v %u options %lx trunc %u lines %lu\n", (long)e, t.fontID, t.horizontalFlushness, t.verticalFlushness, (unsigned long)t.options, t.truncationPosition, (unsigned long)t.truncationMaxLines); }
    T("nil visible", P("nil visible %d\n", HIViewIsVisible(NULL))); T("nil value", P("nil value %ld\n", (long)HIViewGetValue(NULL))); T("nil text", P("nil text nil %d\n", HIViewCopyText(NULL) == NULL)); T("nil valid", P("nil valid %d\n", HIViewIsValid(NULL))); E("nil set visible", HIViewSetVisible(NULL, true)); E("nil set value", HIViewSetValue(NULL, 1)); E("nil set text", HIViewSetText(NULL, CFSTR("x"))); E("nil set enabled", HIViewSetEnabled(NULL, true)); E("nil set id", HIViewSetCommandID(NULL, 1));
    DisposeWindow(w);
}

// ---- Shapes, hits and drawing

static void hit(const char *label, HIViewRef v, float x, float y) {
    HIPoint p = {x, y}; HIViewPartCode part = 77; HIViewRef s = (HIViewRef)-1, d = (HIViewRef)-1; OSStatus e = HIViewGetPartHit(v, &p, &part), f = HIViewGetSubviewHit(v, &p, false, &s), g = HIViewGetSubviewHit(v, &p, true, &d); P("hit %s %g %g part err %ld %d subview err %ld %c deep err %ld %c\n", label, x, y, (long)e, part, (long)f, nameOf(s), (long)g, nameOf(d));
}

static void shapes(void) {
    P("== Shapes\n");
    WindowRef w = window(kWindowCompositingAttribute); ShowWindow(w); P("shown %d\n", IsWindowVisible(w)); HIViewRef c = content(w), a = at('a', c, 10, 20, 200, 150), b = at('b', a, 30, 40, 50, 60), d = at('d', c, 100, 100, 180, 80), h = at('h', a, -5, -5, 20, 20);
    HIViewPartCode parts[] = {0, 7, -1, -2, -3, -4, -5, 129}; for (unsigned i = 0; i < COUNT(parts); i++) { HIShapeRef s = NULL; logging = true; OSStatus e = HIViewCopyShape(b, parts[i], &s); logging = false; P("shape part %d err %ld", parts[i], (long)e); shape(s); flush(); P("\n"); }
    hit("content", c, 5, 5); hit("content", c, 15, 25); hit("content", c, 45, 65); hit("content", c, 150, 150); hit("content", c, 250, 150); hit("content", c, 6, 16); hit("a", a, 35, 45); hit("a", a, 190, 140); hit("a", a, 500, 500); hit("a", a, 200, 150); T("hit nil", hit("nil", NULL, 1, 1));
    HIViewSetVisible(d, false); hit("with d hidden", c, 150, 150); HIViewSetEnabled(a, false); hit("with a disabled", c, 45, 65); HIViewSetEnabled(a, true); HIViewChangeFeatures(a, kHIViewFeatureIgnoresClicks, 0); hit("with a ignoring clicks", c, 45, 65); hit("with a ignoring clicks", c, 15, 100); HIViewChangeFeatures(a, 0, kHIViewFeatureIgnoresClicks); HIViewSetVisible(d, true);
    { EventRef m; CreateEvent(NULL, kEventClassMouse, kEventMouseDown, 0, 0, &m); HIPoint g = {145, 165}, l = {45, 87}; SetEventParameter(m, kEventParamMouseLocation, typeHIPoint, sizeof g, &g); SetEventParameter(m, kEventParamWindowMouseLocation, typeHIPoint, sizeof l, &l); SetEventParameter(m, kEventParamWindowRef, typeWindowRef, sizeof w, &w); HIViewRef v = NULL; OSStatus e = HIViewGetViewForMouseEvent(HIViewGetRoot(w), m, &v); P("view for mouse err %ld %c", (long)e, nameOf(v)); v = NULL; e = HIViewGetViewForMouseEvent(a, m, &v); P(" in a err %ld %c\n", (long)e, nameOf(v)); ReleaseEvent(m); }
    { HIViewPartCode part = 77; logging = true; OSStatus e = HIViewSimulateClick(b, 7, 0, &part); logging = false; P("simulate click err %ld part %d", (long)e, part); flush(); P("\n"); }
    ShowWindow(w); E("render", HIViewRender(HIViewGetRoot(w))); P("needs display %d %d\n", HIViewGetNeedsDisplay(a), HIViewGetNeedsDisplay(b)); E("needs display", HIViewSetNeedsDisplay(a, true)); P("needs a %d b %d d %d content %d\n", HIViewGetNeedsDisplay(a), HIViewGetNeedsDisplay(b), HIViewGetNeedsDisplay(d), HIViewGetNeedsDisplay(c)); E("render a", HIViewRender(a)); P("needs a %d b %d\n", HIViewGetNeedsDisplay(a), HIViewGetNeedsDisplay(b));
    { HIRect r = {{0, 0}, {10, 10}}, far = {{150, 100}, {10, 10}}; E("needs in rect", HIViewSetNeedsDisplayInRect(a, &r, true)); P("needs a %d b %d h %d\n", HIViewGetNeedsDisplay(a), HIViewGetNeedsDisplay(b), HIViewGetNeedsDisplay(h)); E("not in rect", HIViewSetNeedsDisplayInRect(a, &r, false)); P("needs a %d h %d\n", HIViewGetNeedsDisplay(a), HIViewGetNeedsDisplay(h)); HIShapeRef s = HIShapeCreateWithRect(&far); E("subviews in shape", HIViewSetSubviewsNeedDisplayInShape(a, s, true)); P("needs a %d b %d h %d\n", HIViewGetNeedsDisplay(a), HIViewGetNeedsDisplay(b), HIViewGetNeedsDisplay(h)); E("needs in shape", HIViewSetNeedsDisplayInShape(a, s, true)); CFRelease(s); RgnHandle g = NewRgn(); SetRectRgn(g, 0, 0, 5, 5); E("needs in region", HIViewSetNeedsDisplayInRegion(b, g, true)); DisposeRgn(g); E("render", HIViewRender(HIViewGetRoot(w))); }
    HIViewChangeFeatures(d, kHIViewFeatureIsOpaque, 0); HIViewSetNeedsDisplay(c, true); E("render with d opaque", HIViewRender(HIViewGetRoot(w))); E("reshape", HIViewReshapeStructure(b)); E("region changed", HIViewRegionChanged(b, -3)); HIViewSetVisible(b, false); E("render hidden", HIViewRender(b)); HIViewSetVisible(b, true); E("render nil", HIViewRender(NULL));
    { HIRect f = {{-7, -7}, {-7, -7}}; CGImageRef i = NULL; logging = true; OSStatus e = HIViewCreateOffscreenImage(a, 0, &f, &i); logging = false; P("offscreen err %ld", (long)e); hirect(&f); P(" image %ld %ld", i ? (long)CGImageGetWidth(i) : -1L, i ? (long)CGImageGetHeight(i) : -1L); flush(); P("\n"); if (i) { OptionBits t[] = {0, 1, 0x4000, 0x4001}; for (int k = 0; k < 4; k++) { CGImageRef o = NULL; e = HICreateTransformedCGImage(i, t[k], &o); P("transform %lx err %ld %ld %ld same %d\n", (unsigned long)t[k], (long)e, o ? (long)CGImageGetWidth(o) : -1L, o ? (long)CGImageGetHeight(o) : -1L, o == i); } } }
    { HIViewTrackingAreaRef t = NULL; HIViewTrackingAreaID id = 0; OSStatus e = HIViewNewTrackingArea(a, NULL, 42, &t); P("tracking err %ld nonnil %d", (long)e, t != NULL); e = HIViewGetTrackingAreaID(t, &id); P(" id err %ld %ld", (long)e, (long)id); HIRect r = {{1, 1}, {5, 5}}; HIShapeRef s = HIShapeCreateWithRect(&r); e = HIViewChangeTrackingArea(t, s); P(" change err %ld", (long)e); e = HIViewDisposeTrackingArea(t); P(" dispose err %ld", (long)e); e = HIViewNewTrackingArea(NULL, s, 1, &t); P(" nil view err %ld", (long)e); e = HIViewDisposeTrackingArea(NULL); P(" dispose nil err %ld\n", (long)e); CFRelease(s); }
    DisposeWindow(w);
}

// ---- Layout

static void info(const char *label, HIViewRef v) {
    HILayoutInfo i; memset(&i, 0xEE, sizeof i); i.version = 0; OSStatus e = HIViewGetLayoutInfo(v, &i); HISideBinding *s[] = {&i.binding.top, &i.binding.left, &i.binding.bottom, &i.binding.right}; HIAxisScale *x[] = {&i.scale.x, &i.scale.y}; HIAxisPosition *p[] = {&i.position.x, &i.position.y};
    P("%s err %ld version %lu binding", label, (long)e, (unsigned long)i.version); for (int k = 0; k < 4; k++) P(" %c/%u/%g", nameOf(s[k]->toView), s[k]->kind, s[k]->offset); P(" scale"); for (int k = 0; k < 2; k++) P(" %c/%u/%g", nameOf(x[k]->toView), x[k]->kind, x[k]->ratio); P(" position"); for (int k = 0; k < 2; k++) P(" %c/%u/%g", nameOf(p[k]->toView), p[k]->kind, p[k]->offset); P(" active %d latent %d\n", HIViewIsLayoutActive(v), HIViewIsLayoutLatentlyActive(v));
}

static void layout(void) {
    P("== Layout\n");
    WindowRef w = window(kWindowCompositingAttribute); HIViewRef c = content(w), a = at('a', c, 0, 0, 200, 100), b = at('b', a, 20, 10, 60, 30), d = at('d', a, 120, 50, 40, 20); info("default", b);
    HIRect big = {{0, 0}, {300, 160}}, small = {{0, 0}, {200, 100}}, tiny = {{0, 0}, {50, 30}}, place = {{20, 10}, {60, 30}};
    HILayoutInfo clear; memset(&clear, 0, sizeof clear);
    for (int v = 0; v < 3; v++) for (int u = 0; u < 3; u++) {
        HILayoutInfo i = clear; i.binding.left.kind = v; i.binding.right.kind = u; i.binding.top.kind = u; i.binding.bottom.kind = v; HIViewSetFrame(a, &small); HIViewSetLayoutInfo(b, &clear); HIViewSetFrame(b, &place);
        char l[60]; sprintf(l, "bind left %d right %d top %d bottom %d", v, u, u, v); E(l, HIViewSetLayoutInfo(b, &i)); places(" set", b); if (v == 1 && u == 2) info(" info", b); E(" grow", HIViewSetFrame(a, &big)); places(" grown", b); HIViewSetFrame(a, &tiny); places(" shrunk", b); HIViewSetFrame(a, &small); places(" back", b);
    }
    HILayoutInfo i = clear; i.binding.left.toView = d; i.binding.left.kind = kHILayoutBindLeft; i.binding.top.toView = d; i.binding.top.kind = kHILayoutBindBottom; i.binding.top.offset = 5; HIViewSetFrame(b, &place); E("bind to d", HIViewSetLayoutInfo(b, &i)); places(" set", b); info(" info", b); { HIRect r = {{130, 55}, {40, 25}}; E(" move d", HIViewSetFrame(d, &r)); } places(" moved", b); E(" apply", HIViewApplyLayout(b)); places(" applied", b);
    i = clear; i.binding.left.kind = kHILayoutBindLeft; i.binding.left.offset = 12; i.binding.right.kind = kHILayoutBindRight; i.binding.right.offset = -8; HIViewSetLayoutInfo(b, &clear); HIViewSetFrame(b, &place); E("offsets", HIViewSetLayoutInfo(b, &i)); places(" set", b); E(" apply", HIViewApplyLayout(b)); places(" applied", b); HIViewSetFrame(a, &big); places(" grown", b); HIViewSetFrame(a, &small);
    for (int r = 1; r <= 3; r++) { i = clear; i.scale.x.ratio = r * 0.5; i.scale.y.ratio = r == 2 ? 0.25 : 0; HIViewSetLayoutInfo(b, &clear); HIViewSetFrame(b, &place); char l[30]; sprintf(l, "scale %g", r * 0.5); E(l, HIViewSetLayoutInfo(b, &i)); places(" set", b); HIViewApplyLayout(b); places(" applied", b); HIViewSetFrame(a, &big); places(" grown", b); HIViewSetFrame(a, &small); }
    for (int k = 0; k <= 4; k++) { i = clear; i.position.x.kind = i.position.y.kind = k; i.position.x.offset = 3; i.position.y.offset = -4; HIViewSetLayoutInfo(b, &clear); HIViewSetFrame(b, &place); char l[30]; sprintf(l, "position %d", k); E(l, HIViewSetLayoutInfo(b, &i)); places(" set", b); HIViewApplyLayout(b); places(" applied", b); HIViewSetFrame(a, &big); places(" grown", b); HIViewSetFrame(a, &small); }
    i = clear; i.scale.x.ratio = 0.5; i.scale.y.ratio = 0.5; i.position.x.kind = i.position.y.kind = kHILayoutPositionCenter; i.binding.left.kind = kHILayoutBindLeft; HIViewSetFrame(b, &place); E("all three", HIViewSetLayoutInfo(b, &i)); HIViewApplyLayout(b); places(" applied", b); HIViewSetFrame(a, &big); places(" grown", b); HIViewSetFrame(a, &small);
    i = clear; i.binding.right.kind = kHILayoutBindRight; HIViewSetLayoutInfo(b, &clear); HIViewSetFrame(b, &place); HIViewSetLayoutInfo(b, &i); E("suspend", HIViewSuspendLayout(b)); info(" info", b); HIViewSetFrame(a, &big); places(" grown", b); E("resume", HIViewResumeLayout(b)); places(" resumed", b); info(" info", b); HIViewSetFrame(a, &small); places(" small", b);
    E("suspend a", HIViewSuspendLayout(a)); info(" b", b); E("resume a", HIViewResumeLayout(a)); E("resume a again", HIViewResumeLayout(a)); i.version = 5; E("bad version", HIViewSetLayoutInfo(b, &i)); i = clear; i.binding.left.kind = 9; E("bad kind", HIViewSetLayoutInfo(b, &i)); i = clear; i.binding.left.toView = b; i.binding.left.kind = 1; E("bind to itself", HIViewSetLayoutInfo(b, &i)); E("nil view", HIViewSetLayoutInfo(NULL, &clear)); E("nil info", HIViewSetLayoutInfo(b, NULL)); E("apply nil", HIViewApplyLayout(NULL));
    HIViewRemoveFromSuperview(d); info("with d gone", b); DisposeWindow(w);
}

// ---- Focus

static void focused(const char *label, WindowRef w) { HIViewRef v = NULL; HIViewPartCode part = 77; OSStatus e = HIViewGetFocus(w, &v, &part); ControlRef k = NULL; OSErr f = GetKeyboardFocus(w, &k); P("%s focus err %ld %c part %d keyboard err %d %c\n", label, (long)e, nameOf(v), part, f, nameOf(k)); }

static void focus(void) {
    P("== Focus\n");
    WindowRef w = window(kWindowCompositingAttribute); HIViewRef root = HIViewGetRoot(w), c = content(w), a = at('a', c, 0, 0, 200, 100), b = at('b', a, 20, 10, 60, 30), d = at('d', a, 120, 50, 40, 20), g = at('g', c, 0, 120, 50, 20), h = at('h', c, 100, 120, 50, 20); HIViewRef fs[] = {b, d, g, h}; for (int i = 0; i < 4; i++) data(fs[i])->focusable = true;
    ShowWindow(w); focused("start", w); for (int i = 0; i < 6; i++) { E("advance", HIViewAdvanceFocus(root, 0)); focused(" then", w); } for (int i = 0; i < 6; i++) { E("back", HIViewAdvanceFocus(root, shiftKey)); focused(" then", w); }
    E("set focus b", HIViewSetFocus(b, 3, 0)); focused(" then", w); P("shows b %d part 5 %d d %d in a %d in c %d in g %d\n", HIViewShowsFocus(b, 3), HIViewShowsFocus(b, 5), HIViewShowsFocus(d, 3), HIViewSubtreeContainsFocus(a), HIViewSubtreeContainsFocus(c), HIViewSubtreeContainsFocus(g)); { HIViewPartCode p = 77; OSStatus e = HIViewGetFocusPart(b, &p); P("focus part err %ld %d", (long)e, p); e = HIViewGetFocusPart(a, &p); P(" a err %ld %d\n", (long)e, p); }
    E("set focus a", HIViewSetFocus(a, 3, 0)); focused(" then", w); E("set focus none", HIViewSetFocus(b, 0, 0)); focused(" then", w); E("set focus nil", HIViewSetFocus(NULL, 3, 0)); for (UInt32 o = 0; o < 8; o++) { HIViewSetFocus(h, 3, 0); char l[40]; sprintf(l, "advance options %lu", (unsigned long)o); E(l, HIViewAdvanceFocusWithOptions(root, 0, o)); focused(" then", w); }
    HIViewSetFocus(b, 3, 0); E("next of b is h", HIViewSetNextFocus(b, h)); E("advance", HIViewAdvanceFocus(root, 0)); focused(" then", w); E("back", HIViewAdvanceFocus(root, shiftKey)); focused(" then", w); E("next of b is nil", HIViewSetNextFocus(b, NULL)); E("next across parents", HIViewSetNextFocus(b, g)); E("first in a is d", HIViewSetFirstSubViewFocus(a, d)); HIViewSetFocus(h, 3, 0); for (int i = 0; i < 4; i++) { E("advance", HIViewAdvanceFocus(root, 0)); focused(" then", w); } E("first not a subview", HIViewSetFirstSubViewFocus(a, h)); E("first nil", HIViewSetFirstSubViewFocus(a, NULL));
    HIViewSetFocus(b, 3, 0); HIViewSetEnabled(d, false); HIViewSetVisible(g, false); E("advance past disabled and hidden", HIViewAdvanceFocus(root, 0)); focused(" then", w); HIViewSetFocus(h, 3, 0); HIViewSetVisible(h, false); focused("hidden focus", w); HIViewSetVisible(h, true); HIViewSetFocus(b, 3, 0); HIViewRemoveFromSuperview(b); focused("removed focus", w); E("advance in a", HIViewAdvanceFocus(a, 0)); focused(" then", w); E("advance nil", HIViewAdvanceFocus(NULL, 0)); DisposeWindow(w);
}

// ---- A window without compositing

static void classic(void) {
    P("== Without compositing\n");
    WindowRef w = window(0); ControlRef root = NULL; P("root nil %d\n", HIViewGetRoot(w) == NULL); OSErr e = GetRootControl(w, &root); P("root control err %d", e); e = CreateRootControl(w, &root); P(" create err %d nonnil %d\n", e, root != NULL); HIViewRef r = HIViewGetRoot(w); P("root now %d content nil %d compositing %d\n", r == root, content(w) == NULL, root ? HIViewIsCompositingEnabled(root) : -1);
    HIViewRef a = view('a'); HIRect f = {{10, 20}, {50, 40}}, in = {{5, 5}, {20, 10}}; HIViewSetFrame(a, &f); E("add a", HIViewAddSubview(root, a)); HIViewRef b = view('b'); E("add b", HIViewAddSubview(a, b)); E("frame of b", HIViewSetFrame(b, &in)); places("a", a); places("b", b); E("move a", HIViewMoveBy(a, 3, 3)); places("a", a); places("b", b); E("needs display", HIViewSetNeedsDisplay(a, true)); P("needs %d\n", HIViewGetNeedsDisplay(a)); E("render", HIViewRender(a)); T("convert", conversions("b to nil", b, NULL)); conversions("b to a", b, a); E("bounds origin", HIViewSetBoundsOrigin(a, 2, 3)); places("a", a); E("remove b", HIViewRemoveFromSuperview(b)); DisposeWindow(w);
}

int main(void) {
    ProcessSerialNumber me = {0, kCurrentProcess}; TransformProcessType(&me, kProcessTransformToForegroundApplication); SetFrontProcess(&me);
    signal(SIGALRM, crashed); signal(SIGBUS, crashed); signal(SIGSEGV, crashed); signal(SIGILL, crashed); signal(SIGTRAP, crashed);
    T("objects", objects()); T("tree", tree()); T("geometry", geometry()); T("state", state()); T("shapes", shapes()); T("layout", layout()); T("focus", focus()); T("classic", classic());
    P("== End\n");
    return 0;
}
