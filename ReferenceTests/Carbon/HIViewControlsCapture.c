// Prints what HIView says of the system's own controls and of windows: the
// constants HIToolbox exports, each standard control's kind, class, features
// and text calls, the states of a button as it is disabled and deactivated,
// and what a tree of views is sent as it is taken apart.

#include <Carbon/Carbon.h>
#include <setjmp.h>
#include <signal.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>
#include <dlfcn.h>
#define P(...) do { printf(__VA_ARGS__); fflush(stdout); } while (0)
#define COUNT(a) (sizeof (a) / sizeof (a)[0])
static sigjmp_buf mark; static void crashed(int s) { siglongjmp(mark, s); }
#define T(label, ...) do { int s_ = sigsetjmp(mark, 1); alarm(10); if (!s_) { __VA_ARGS__; } else P(" %s crashed %d\n", label, s_); alarm(0); } while (0)
static void four(UInt32 c) { if (c < 0x20202020) P("%lu", (unsigned long)c); else P("%c%c%c%c", (int)(c >> 24), (int)(c >> 16 & 255), (int)(c >> 8 & 255), (int)(c & 255)); }
static void str(CFStringRef s) { char b[200] = "nil"; if (s) CFStringGetCString(s, b, 200, kCFStringEncodingUTF8); P("%s", b); }
static void *sym(const char *n) { return dlsym(RTLD_DEFAULT, n); }
static const CFStringRef kC = CFSTR("org.graphite.probe.v");
static OSStatus h(EventHandlerCallRef n, EventRef e, void *r) {
    UInt32 c = GetEventClass(e), k = GetEventKind(e);
    if (c == kEventClassHIObject && k == kEventHIObjectConstruct) { HIViewRef v; GetEventParameter(e, kEventParamHIObjectInstance, typeHIObjectRef, NULL, 4, NULL, &v); char *d = malloc(1); *d = '?'; return SetEventParameter(e, kEventParamHIObjectInstance, typeVoidPtr, 4, &d); }
    if (c == kEventClassHIObject && k == kEventHIObjectInitialize) { GetEventParameter(e, 'name', typeChar, NULL, 1, NULL, r); return noErr; }
    P(" %s%lu:%c", c == kEventClassHIObject ? "object" : c == kEventClassMouse ? "mouse" : "control", (unsigned long)k, r ? *(char *)r : '-');
    if (c == kEventClassHIObject && k == kEventHIObjectDestruct) return noErr;
    if (k == kEventControlHitTest) { ControlPartCode p = 7; SetEventParameter(e, kEventParamControlPart, typeControlPartCode, 2, &p); return noErr; }
    return eventNotHandledErr;
}
static const EventTypeSpec ks[] = {{kEventClassHIObject, 1}, {kEventClassHIObject, 2}, {kEventClassHIObject, 3}, {kEventClassControl, 1001}, {kEventClassControl, kEventControlHit}, {kEventClassControl, kEventControlClick}, {kEventClassControl, kEventControlTrack}, {kEventClassControl, kEventControlHitTest},
  {kEventClassControl, kEventControlRemovingSubControl}, {kEventClassControl, kEventControlOwningWindowChanged}, {kEventClassControl, kEventControlVisibilityChanged}, {kEventClassControl, kEventControlHiliteChanged}, {kEventClassControl, kEventControlTitleChanged}, {kEventClassControl, kEventControlValueFieldChanged}, {kEventClassControl, kEventControlBoundsChanged}};
static HIViewRef mk(char n, HIViewRef p, float x, float y, float w, float hh) { EventRef i; CreateEvent(NULL, kEventClassHIObject, 2, 0, 0, &i); SetEventParameter(i, 'name', typeChar, 1, &n); HIObjectRef o = NULL; HIObjectCreate(kC, i, &o); ReleaseEvent(i); HIViewRef v = (HIViewRef)o; HIRect f = {{x, y}, {w, hh}}; HIViewSetFrame(v, &f); HIViewSetVisible(v, true); if (p) HIViewAddSubview(p, v); return v; }
static void describe(const char *l, ControlRef c, HIViewRef content, HIViewRef root) {
    HIViewKind k = {0, 0}; OSStatus e = HIViewGetKind(c, &k); CFStringRef id = HIObjectCopyClassID((HIObjectRef)c); HIViewFeatures f = 0; HIViewGetFeatures(c, &f); UInt32 cf = 0; OSStatus g = GetControlFeatures(c, &cf);
    ControlRef s = HIViewGetSuperview(c); HIRect r = {{0, 0}, {0, 0}}, o = r; CGFloat base = -7; HIViewGetFrame(c, &r); OSStatus oe = HIViewGetOptimalBounds(c, &o, &base);
    P("%s kind %ld ", l, (long)e); four(k.signature); P(" "); four(k.kind); P(" class "); str(id); P(" features %08lx control %ld %08lx super %s frame %g %g %g %g optimal %ld %g %g %g %g base %g retain %ld\n", (unsigned long)f, (long)g, (unsigned long)cf, !s ? "nil" : s == content ? "content" : s == root ? "root" : "?", r.origin.x, r.origin.y, r.size.width, r.size.height, (long)oe, o.origin.x, o.origin.y, o.size.width, o.size.height, base, (long)CFGetRetainCount(c));
    HIThemeTextInfo t; memset(&t, 0xEE, sizeof t); t.version = 0; e = HIViewGetThemeTextInfo(c, 0, 0, &t); P(" text info %ld state %lu font %u h %u v %u options %lx trunc %u lines %lu", (long)e, (unsigned long)t.state, t.fontID, t.horizontalFlushness, t.verticalFlushness, (unsigned long)t.options, t.truncationPosition, (unsigned long)t.truncationMaxLines);
    P(" set h %ld v %ld trunc %ld bad %ld", (long)HIViewSetTextHorizontalFlush(c, 0, 1), (long)HIViewSetTextVerticalFlush(c, 0, 1), (long)HIViewSetTextTruncation(c, 0, 2), (long)HIViewSetTextHorizontalFlush(c, 0, 99));
    memset(&t, 0xEE, sizeof t); t.version = 0; e = HIViewGetThemeTextInfo(c, 0, 0, &t); P(" then %ld h %u v %u trunc %u lines %lu\n", (long)e, t.horizontalFlushness, t.verticalFlushness, t.truncationPosition, (unsigned long)t.truncationMaxLines);
    CFStringRef x = HIViewCopyText(c); P(" text "); str(x); e = HIViewSetText(c, CFSTR("New")); x = HIViewCopyText(c); P(" set %ld ", (long)e); str(x); P(" value %ld %ld %ld %ld", (long)HIViewGetValue(c), (long)HIViewGetMinimum(c), (long)HIViewGetMaximum(c), (long)HIViewGetViewSize(c));
    HIViewContentInfo ci; memset(&ci, 0, sizeof ci); ci.contentType = kControlContentTextOnly; P(" image %ld", (long)HIViewSetImageContent(c, 0, &ci)); HIViewPartCode p = 77; HIPoint at = {3, 3}; e = HIViewGetPartHit(c, &at, &p); P(" hit %ld %d\n", (long)e, p);
}
static void window(int compositing) {
    P("== Window compositing %d\n", compositing);
    Rect r = {100, 100, 400, 500}; WindowRef w = NULL; CreateNewWindow(kDocumentWindowClass, kWindowStandardDocumentAttributes | kWindowStandardHandlerAttribute | (compositing ? kWindowCompositingAttribute : 0), &r, &w);
    ControlRef rc = NULL, root, content = NULL; OSStatus e = GetRootControl(w, &rc); root = HIViewGetRoot(w); HIViewFindByID(root, kHIViewWindowContentID, &content); P("root control err %ld nil %d is root %d is content %d\n", (long)e, rc == NULL, rc == root, rc == content);
    if (compositing) { e = CreateRootControl(w, &rc); P("create root err %ld is content %d\n", (long)e, rc == content); for (HIViewRef v = HIViewGetLastSubview(root); v; v = HIViewGetPreviousView(v)) { HIViewID i = {0, 0}; HIViewGetID(v, &i); HIViewKind k = {0, 0}; HIViewGetKind(v, &k); HIRect f; HIViewGetFrame(v, &f); P(" in root id "); four(i.signature); P(" %ld kind ", (long)i.id); four(k.kind); P(" visible %d frame %g %g %g %g\n", HIViewIsVisible(v), f.origin.x, f.origin.y, f.size.width, f.size.height); } }
    P("window object %d target back %d\n", HIObjectIsOfClass((HIObjectRef)w, CFSTR("com.apple.window")), HIObjectFromEventTarget(GetWindowEventTarget(w)) == (HIObjectRef)w); T("window class", { CFStringRef i = HIObjectCopyClassID((HIObjectRef)w); P("window class "); str(i); P("\n"); });
    ControlRef c = NULL; ControlFontStyleRec style; memset(&style, 0, sizeof style); Rect b = {10, 10, 30, 110};
    e = CreatePushButtonControl(w, &b, CFSTR("Push"), &c); P("before root: super control "); { ControlRef s = NULL; OSStatus g = GetSuperControl(c, &s); P("%ld %d\n", (long)g, s != NULL); }
    if (!compositing) { e = CreateRootControl(w, &rc); P("create root after err %ld\n", (long)e); root = rc; { ControlRef s = NULL; OSStatus g = GetSuperControl(c, &s); P(" super control %ld %d\n", (long)g, s == rc); } }
    T("push", describe("push", c, content, root));
    { struct { const char *l; OSStatus (*f)(ControlRef); } o[] = {{"deactivate", DeactivateControl}, {"disable", DisableControl}, {"activate", ActivateControl}, {"enable", EnableControl}}; P("start hilite %u active %d enabled %d\n", GetControlHilite(c), IsControlActive(c), IsControlEnabled(c)); for (unsigned i = 0; i < 4; i++) { e = o[i].f(c); P("%s err %ld hilite %u active %d enabled %d view active %d enabled %d\n", o[i].l, (long)e, GetControlHilite(c), IsControlActive(c), IsControlEnabled(c), HIViewIsActive(c, NULL), HIViewIsEnabled(c, NULL)); }
      HiliteControl(c, 255); P("hilite 255: %u active %d enabled %d\n", GetControlHilite(c), IsControlActive(c), IsControlEnabled(c)); HiliteControl(c, 0); P("hilite 0: %u active %d enabled %d\n", GetControlHilite(c), IsControlActive(c), IsControlEnabled(c)); }
    b.top += 30; b.bottom += 30; T("check", CreateCheckBoxControl(w, &b, CFSTR("Check"), 1, true, &c); describe("check", c, content, root));
    b.top += 30; b.bottom += 30; T("static", CreateStaticTextControl(w, &b, CFSTR("Static"), NULL, &c); describe("static", c, content, root));
    b.top += 30; b.bottom += 30; T("edit", CreateEditUnicodeTextControl(w, &b, CFSTR("Edit"), false, NULL, &c); describe("edit", c, content, root));
    b.top += 30; b.bottom += 30; T("scroll", CreateScrollBarControl(w, &b, 5, 0, 10, 2, false, NULL, &c); describe("scroll", c, content, root));
    b.top += 30; b.bottom += 30; T("pane", CreateUserPaneControl(w, &b, kControlSupportsEmbedding, &c); describe("pane", c, content, root));
    T("group", CreateGroupBoxControl(w, &b, CFSTR("Group"), true, &c); describe("group", c, content, root));
    if (compositing) { HIViewRef i = NULL; T("image", HIImageViewCreate(NULL, &i); HIViewAddSubview(content, i); describe("image", i, content, root)); T("scroller", HIScrollViewCreate(3, &i); HIViewAddSubview(content, i); describe("scrollview", i, content, root)); }
    HIObjectClassRef k; static int once; if (!once++) HIObjectRegisterSubclass(kC, kHIViewClassID, 0, NewEventHandlerUPP(h), COUNT(ks), ks, NULL, &k);
    HIViewRef into = compositing ? content : root; ShowWindow(w);
    HIViewRef a = mk('a', into, 200, 10, 100, 100), x = mk('b', a, 10, 10, 30, 30), y = mk('d', a, 50, 10, 30, 30); (void)y; P("\n");
    { HIViewPartCode p = 0; P("simulate:"); e = HIViewSimulateClick(x, 7, 0, &p); P(" err %ld part %d\n", (long)e, p); }
    CFRetain(y); P("release a after removing:"); HIViewRemoveFromSuperview(a); CFRelease(a); P("\n"); P("d left: super %d retain %ld", HIViewGetSuperview(y) != NULL, (long)CFGetRetainCount(y)); CFRelease(y); P("\n");
    a = mk('e', into, 200, 10, 100, 100); x = mk('f', a, 10, 10, 30, 30); P("\ndispose control:"); DisposeControl(a); P("\n"); a = mk('g', into, 200, 10, 100, 100); x = mk('i', a, 10, 10, 30, 30); CFRetain(a); P("\ndispose window:"); DisposeWindow(w); P(" retain %ld super %d window %d\n", (long)CFGetRetainCount(a), HIViewGetSuperview(a) != NULL, HIViewGetWindow(a) != NULL);
}
int main(void) {
    int s[] = {SIGSEGV, SIGBUS, SIGILL, SIGTRAP, SIGABRT, SIGALRM}; for (unsigned i = 0; i < COUNT(s); i++) signal(s[i], crashed);
    ProcessSerialNumber psn = {0, kCurrentProcess}; TransformProcessType(&psn, kProcessTransformToForegroundApplication);
    const char *ids[] = {"kHIViewWindowContentID", "kHIViewWindowCloseBoxID", "kHIViewWindowCollapseBoxID", "kHIViewWindowZoomBoxID", "kHIViewWindowToolbarButtonID", "kHIViewWindowTitleID", "kHIViewWindowToolbarID", "kHIViewWindowGrowBoxID", "kHIViewMenuContentID"};
    for (unsigned i = 0; i < COUNT(ids); i++) { HIViewID *v = sym(ids[i]); P("%s ", ids[i]); if (v) { four(v->signature); P(" %ld\n", (long)v->id); } else P("missing\n"); }
    const char *st[] = {"kHIObjectInitParamUserName", "kHIObjectInitParamDescription", "kHIObjectInitParamEventName", "kHIObjectInitParamEventType", "kHIObjectCustomDataParameterNamesKey", "kHIObjectCustomDataParameterTypesKey", "kHIObjectCustomDataParameterValuesKey", "kHIObjectCustomDataClassIDKey", "kHIObjectCustomDataSuperClassIDKey", "kHIObjectCustomDataCDEFProcIDKey", "kHIObjectCustomDataDelegateGroupParametersKey", "kHIDelegateBeforeKey", "kHIDelegateAfterKey"};
    for (unsigned i = 0; i < COUNT(st); i++) { CFStringRef *v = sym(st[i]); P("%s ", st[i]); str(v ? *v : NULL); P("\n"); }
    T("compositing", window(1)); T("plain", window(0)); P("== End\n"); return 0;
}
