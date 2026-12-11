// A Mac program: exercises the Memory, Resource, Alias, Folder, Scrap and Collection Managers, and prints what they answer.
// Built for Mac OS X with Carbon, and (PROBE_CLASSIC) for Mac OS 9 with the classic Toolbox, where it writes "Managers.txt".
#ifdef PROBE_CLASSIC
#include <Quickdraw.h>
#include <MacMemory.h>
#include <Files.h>
#include <Resources.h>
#include <Fonts.h>
#include <Windows.h>
#include <Menus.h>
#include <TextEdit.h>
#include <Dialogs.h>
#include <stdarg.h>
#include <stdio.h>
#include <string.h>
enum { asiZoneName = -3, asiAliasName = 0, kARMNoUI = 0x200, kARMSearch = 0x100 };
OSErr IsAliasFile(const FSSpec *, Boolean *, Boolean *);
// The Collection Manager, which the headers here leave out.
typedef struct OpaqueCollection *Collection;
typedef unsigned long CollectionTag;
enum { kOnSystemDisk = -32768 };
typedef OSErr (*CollectionExceptionProcPtr)(Collection, OSErr);
enum { kCollectionLockMask = (long)0x80000000, kCollectionPersistenceMask = 0x40000000, kCollectionAllAttributes = (long)0xFFFFFFFF };
Collection NewCollection(void); void DisposeCollection(Collection); Collection CloneCollection(Collection); SInt32 CountCollectionOwners(Collection);
Collection CopyCollection(Collection, Collection); SInt32 GetCollectionDefaultAttributes(Collection);
void SetCollectionDefaultAttributes(Collection, SInt32, SInt32); SInt32 CountCollectionItems(Collection);
OSErr AddCollectionItem(Collection, CollectionTag, SInt32, SInt32, const void *); OSErr GetCollectionItem(Collection, CollectionTag, SInt32, SInt32 *, void *);
OSErr RemoveCollectionItem(Collection, CollectionTag, SInt32); OSErr SetCollectionItemInfo(Collection, CollectionTag, SInt32, SInt32, SInt32);
OSErr GetCollectionItemInfo(Collection, CollectionTag, SInt32, SInt32 *, SInt32 *, SInt32 *);
OSErr ReplaceIndexedCollectionItem(Collection, SInt32, SInt32, const void *); OSErr RemoveIndexedCollectionItem(Collection, SInt32);
OSErr GetIndexedCollectionItemInfo(Collection, SInt32, CollectionTag *, SInt32 *, SInt32 *, SInt32 *);
Boolean CollectionTagExists(Collection, CollectionTag); SInt32 CountCollectionTags(Collection); OSErr GetIndexedCollectionTag(Collection, SInt32, CollectionTag *);
SInt32 CountTaggedCollectionItems(Collection, CollectionTag);
OSErr GetTaggedCollectionItemInfo(Collection, CollectionTag, SInt32, SInt32 *, SInt32 *, SInt32 *, SInt32 *);
void PurgeCollection(Collection, SInt32, SInt32); void PurgeCollectionTag(Collection, CollectionTag); void EmptyCollection(Collection);
OSErr FlattenCollectionToHdl(Collection, Handle); OSErr UnflattenCollectionFromHdl(Collection, Handle);
void SetCollectionExceptionProc(Collection, void *); OSErr GetIndexedCollectionItemHdl(Collection, SInt32, Handle);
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

static void pstr(const char *label, ConstStr255Param s) { P("%s \"%.*s\"\n", label, s[0], s + 1); }

static void memory(void) {
    P("== Memory\n");
    Ptr p = NewPtr(100);
    long size = GetPtrSize(p); P("ptr size %ld err %d\n", size, MemError());
    SetPtrSize(p, 50); OSErr e = MemError(); size = GetPtrSize(p); P("shrunk %ld err %d\n", size, e);
    SetPtrSize(p, 80); e = MemError(); size = GetPtrSize(p); P("regrown %ld err %d\n", size, e);
    DisposePtr(p);
    Handle h = NewEmptyHandle(); e = MemError();
    P("empty handle %d master %d err %d\n", h != NULL, *h != NULL, e);
    ReallocateHandle(h, 20); e = MemError(); size = GetHandleSize(h); P("reallocated %ld master %d err %d\n", size, *h != NULL, e);
    Handle back = RecoverHandle(*h); e = MemError(); P("recover same %d err %d\n", back == h, e);
    HLock(h); EmptyHandle(h); e = MemError(); P("empty locked err %d master %d\n", e, *h != NULL);
    ReallocateHandle(h, 30); e = MemError(); P("reallocate locked err %d\n", e);
    HUnlock(h);
    HSetRBit(h); int state = HGetState(h) & 0xFF; P("rbit state %02x\n", state);
    HClrRBit(h); state = HGetState(h) & 0xFF; P("clear state %02x\n", state);
    HPurge(h); state = HGetState(h) & 0xFF; P("purge state %02x\n", state);
    HNoPurge(h);
    MoveHHi(h); P("movehhi err %d\n", MemError());
    EmptyHandle(h); e = MemError(); P("emptied master %d err %d\n", *h != NULL, e);
    size = GetHandleSize(h); e = MemError(); P("emptied size %ld err %d\n", size, e);
    ReallocateHandle(h, 8); e = MemError(); size = GetHandleSize(h); P("again %ld err %d\n", size, e);
    DisposeHandle(h);
    long grow = -1; long most = MaxMem(&grow); P("maxmem positive %d grow %ld\n", most > 0, grow);
    most = CompactMem(1000); P("compact positive %d\n", most > 0);
    long total = 0, contig = 0; PurgeSpace(&total, &contig); P("purgespace %d %d\n", total > 0, contig > 0);
    P("stack positive %d\n", StackSpace() > 0);
    ReserveMem(100); P("reserve err %d\n", MemError());
    PurgeMem(100); P("purgemem err %d\n", MemError());
    h = NewHandle(10); HLock(h); ReserveMem(10); ReallocateHandle(h, 12); e = MemError(); HUnlock(h); P("locked realloc %d\n", e); DisposeHandle(h);
}

static FSSpec made;

static void resources(void) {
    P("== Resources\n");
    short vol; long dir;
    OSErr e = FindFolder(kOnSystemDisk, kTemporaryFolderType, true, &vol, &dir);
    P("temp folder err %d\n", e);
    e = FSMakeFSSpec(vol, dir, "\015ManagersProbe", &made);
    if (e == noErr) FSpDelete(&made);
    HCreateResFile(vol, dir, "\015ManagersProbe"); P("hcreate err %d\n", ResError());
    HCreateResFile(vol, dir, "\015ManagersProbe"); P("hcreate again err %d\n", ResError());
    short before = CurResFile();
    short ref = HOpenResFile(vol, dir, "\015ManagersProbe", fsRdWrPerm); e = ResError();
    P("hopen ok %d err %d current %d\n", ref > 0, e, CurResFile() == ref);
    int attrs = GetResFileAttrs(ref); P("attrs %04x err %d\n", attrs & 0xFFFF, ResError());
    Handle h = NewHandle(10);
    for (int i = 0; i < 10; i++) (*h)[i] = 'a' + i;
    AddResource(h, 'TEST', 128, "\003ten"); P("add err %d\n", ResError());
    attrs = GetResFileAttrs(ref); P("attrs after add %04x\n", attrs & 0xFFFF);
    WriteResource(h); P("write err %d\n", ResError());
    UpdateResFile(ref); P("update err %d\n", ResError());
    attrs = GetResFileAttrs(ref); P("attrs after update %04x\n", attrs & 0xFFFF);
    char part[8]; memset(part, 0, 8);
    ReadPartialResource(h, 2, part, 4); e = ResError(); P("partial \"%.4s\" err %d\n", part, e);
    ReadPartialResource(h, 8, part, 4); P("partial past err %d\n", ResError());
    WritePartialResource(h, 4, "XY", 2); P("write partial err %d\n", ResError());
    memset(part, 0, 8); ReadPartialResource(h, 3, part, 4); e = ResError(); P("after \"%.4s\" err %d handle \"%.10s\"\n", part, e, *h);
    WritePartialResource(h, 9, "QRS", 3); P("write past err %d\n", ResError());
    long disk = GetResourceSizeOnDisk(h); P("disk %ld err %d\n", disk, ResError());
    SetResourceSize(h, 20); e = ResError(); disk = GetResourceSizeOnDisk(h); P("resized disk %ld err %d handle %ld\n", disk, e, GetHandleSize(h));
    long most = GetMaxResourceSize(h); P("max %ld\n", most);
    WritePartialResource(h, 15, "Z", 1); P("write in resized err %d\n", ResError());
    memset(part, 0, 8); ReadPartialResource(h, 15, part, 1); e = ResError(); P("read in resized \"%.1s\" err %d\n", part, e);
    UpdateResFile(ref); e = ResError(); disk = GetResourceSizeOnDisk(h); P("updated disk %ld err %d\n", disk, e);
    SetResFileAttrs(ref, mapReadOnly); e = ResError(); attrs = GetResFileAttrs(ref); P("set attrs %04x err %d\n", attrs & 0xFFFF, e);
    SetResFileAttrs(ref, 0);
    GetResFileAttrs(999); P("attrs bad ref err %d\n", ResError());
    SetResPurge(true); P("respurge err %d\n", ResError());
    short second = OpenRFPerm("\022NoSuchManagersFile", vol, fsRdPerm); e = ResError(); P("openrfperm missing %d err %d\n", second, e);
#ifndef PROBE_CLASSIC
    SInt16 top = 0, next = 0;
    e = GetTopResourceFile(&top); P("top is ours %d err %d\n", top == ref, e);
    e = GetNextResourceFile(top, &next); P("next is before %d err %d\n", next == before, e);
    Boolean inChain = false; SInt16 found = 0;
    Boolean open = FSpResourceFileAlreadyOpen(&made, &inChain, &found); P("already %d chain %d same %d\n", open, inChain, found == ref);
    e = DetachResourceFile(ref); P("detach err %d current back %d\n", e, CurResFile() == before);
    open = FSpResourceFileAlreadyOpen(&made, &inChain, &found); P("detached %d chain %d same %d\n", open, inChain, found == ref);
    Handle gone = GetResource('TEST', 128); P("search detached %d err %d\n", gone != NULL, ResError());
    e = DetachResourceFile(ref); P("detach again err %d\n", e);
    UseResFile(ref); e = ResError(); P("use detached err %d current %d\n", e, CurResFile() == ref);
    gone = Get1Resource('TEST', 128); P("get1 detached %d err %d count %d\n", gone != NULL, ResError(), Count1Resources('TEST'));
    UseResFile(before);
    e = InsertResourceFile(ref, kRsrcChainAboveAllMaps); GetTopResourceFile(&top); P("insert err %d top %d current kept %d ours %d\n", e, top == ref, CurResFile() == before, CurResFile() == ref);
    UseResFile(before);
    e = InsertResourceFile(ref, kRsrcChainAboveAllMaps); P("insert again err %d\n", e);
    gone = GetResource('TEST', 128); P("search inserted %d\n", gone != NULL);
    SInt16 orphan = 0;
    e = FSpOpenOrphanResFile(&made, fsRdPerm, &orphan); P("orphan err %d ok %d current kept %d\n", e, orphan > 0 && orphan != ref, CurResFile() == before);
    if (e == noErr) {
        gone = GetResource('TEST', 128); P("orphan searched %d\n", gone != NULL && HomeResFile(gone) == orphan);
        UseResFile(orphan); e = ResError(); P("use orphan err %d current %d\n", e, CurResFile() == orphan);
        gone = Get1Resource('TEST', 128); P("get1 orphan %d err %d count %d\n", gone != NULL, ResError(), Count1Resources('TEST'));
        UseResFile(before);
        e = InsertResourceFile(orphan, kRsrcChainBelowSystemMap); P("insert orphan err %d current kept %d\n", e, CurResFile() == before);
        UseResFile(orphan); e = ResError(); gone = Get1Resource('TEST', 128); P("use inserted orphan err %d found %d\n", e, gone != NULL);
        UseResFile(before);
        CloseResFile(orphan); P("close orphan err %d\n", ResError());
    }
    FSSpec none = made; none.name[1] = 'Z';
    open = FSpResourceFileAlreadyOpen(&none, &inChain, &found); P("other open %d ref %d\n", open, found);
#endif
    CloseResFile(ref); P("close err %d\n", ResError());
}

static void aliases(void) {
    P("== Aliases\n");
    AliasHandle alias = NULL; Boolean changed = true; FSSpec target; Str63 text;
    OSErr e = NewAlias(NULL, &made, &alias); P("new err %d ok %d\n", e, alias != NULL);
    if (!alias) return;
    e = GetAliasInfo(alias, asiAliasName, text); P("info err %d", e); pstr("", text);
    e = GetAliasInfo(alias, asiZoneName, text); P("zone err %d", e); pstr("", text);
    e = GetAliasInfo(alias, 60, text); P("deep err %d", e); pstr("", text);
    e = ResolveAlias(NULL, alias, &target, &changed); P("resolve err %d changed %d same parent %d", e, changed, target.parID == made.parID); pstr("", target.name);
    Boolean isAlias = true, isFolder = true;
    e = IsAliasFile(&made, &isAlias, &isFolder); P("isalias err %d alias %d folder %d\n", e, isAlias, isFolder);
    target = made; isAlias = true;
    e = ResolveAliasFile(&target, true, &isFolder, &isAlias); P("resolvefile err %d folder %d aliased %d", e, isFolder, isAlias); pstr("", target.name);
    e = UpdateAlias(NULL, &made, alias, &changed); P("update same err %d changed %d\n", e, changed);
    FSSpec moved;
    FSMakeFSSpec(made.vRefNum, made.parID, "\015ManagersMoved", &moved); FSpDelete(&moved);
    e = FSpRename(&made, "\015ManagersMoved"); P("rename err %d\n", e);
    e = ResolveAlias(NULL, alias, &target, &changed); P("resolve moved err %d changed %d", e, changed); pstr("", target.name);
    e = UpdateAlias(NULL, &moved, alias, &changed); P("update moved err %d changed %d\n", e, changed);
    e = ResolveAlias(NULL, alias, &target, &changed); P("resolve updated err %d changed %d", e, changed); pstr("", target.name);
    short count = 2; FSSpec list[2]; Boolean needs = true;
    e = MatchAlias(NULL, kARMSearch | kARMNoUI, alias, &count, list, &needs, NULL, NULL); P("match err %d count %d needs %d", e, count, needs); pstr("", list[0].name);
    AliasHandle minimal = NULL;
    e = NewAliasMinimal(&moved, &minimal); P("minimal err %d ok %d\n", e, minimal != NULL);
    if (minimal) { e = ResolveAlias(NULL, minimal, &target, &changed); P("resolve minimal err %d", e); pstr("", target.name); DisposeHandle((Handle)minimal); }
    FSSpec nothing;
    FSMakeFSSpec(made.vRefNum, made.parID, "\017ManagersNothing", &nothing);
    AliasHandle none = NULL;
    e = NewAlias(NULL, &nothing, &none); P("new missing err %d ok %d\n", e, none != NULL);
    e = IsAliasFile(&nothing, &isAlias, &isFolder); P("isalias missing err %d\n", e);
#ifndef PROBE_CLASSIC
    P("user type %08x\n", (unsigned)GetAliasUserType(alias));
    SetAliasUserType(alias, 'abcd'); P("set user type %08x size same %d\n", (unsigned)GetAliasUserType(alias), GetAliasSize(alias) == GetHandleSize((Handle)alias));
    e = ResolveAlias(NULL, alias, &target, &changed); P("resolve typed err %d\n", e);
#endif
    e = FSpDelete(&moved); P("delete err %d\n", e);
    e = ResolveAlias(NULL, alias, &target, &changed); P("resolve deleted err %d", e); pstr("", target.name);
    count = 2; e = MatchAlias(NULL, kARMSearch | kARMNoUI, alias, &count, list, &needs, NULL, NULL); P("match deleted err %d count %d\n", e, count);
    DisposeHandle((Handle)alias);
}

static OSErr excepted;
static OSErr exception(Collection c, OSErr status) { excepted = status; return status; }

static void collections(void) {
    P("== Collections\n");
    Collection c = NewCollection();
    P("new %d owners %d defaults %08x\n", c != NULL, (int)CountCollectionOwners(c), (unsigned)GetCollectionDefaultAttributes(c));
    OSErr e = AddCollectionItem(c, 'bbbb', 2, 5, "bravo"); P("add err %d\n", e);
    AddCollectionItem(c, 'aaaa', 7, 5, "alpha"); AddCollectionItem(c, 'bbbb', 1, 3, "one"); AddCollectionItem(c, 'cccc', -4, 0, NULL);
    P("count %d tagged b %d tags %d exists %d %d\n", (int)CountCollectionItems(c), (int)CountTaggedCollectionItems(c, 'bbbb'), (int)CountCollectionTags(c),
      CollectionTagExists(c, 'cccc'), CollectionTagExists(c, 'dddd'));
    for (SInt32 i = 1; i <= 5; i++) {
        CollectionTag tag = 0; SInt32 id = 0, size = 0, attrs = 0;
        e = GetIndexedCollectionItemInfo(c, i, &tag, &id, &size, &attrs);
        P("  item %d err %d '%.4s' id %d size %d attrs %08x\n", (int)i, e, (char *)&tag, (int)id, (int)size, (unsigned)attrs);
    }
    char data[16]; SInt32 size = 16; memset(data, 0, 16);
    e = GetCollectionItem(c, 'aaaa', 7, &size, data); P("get err %d size %d \"%s\"\n", e, (int)size, data);
    size = 2; memset(data, 0, 16); e = GetCollectionItem(c, 'aaaa', 7, &size, data); P("get short err %d size %d \"%s\"\n", e, (int)size, data);
    size = 0; memset(data, 0, 16); e = GetCollectionItem(c, 'aaaa', 7, &size, data); P("get none err %d size %d \"%s\"\n", e, (int)size, data);
    memset(data, 0, 16); e = GetCollectionItem(c, 'aaaa', 7, NULL, data); P("get all err %d \"%s\"\n", e, data);
    e = GetCollectionItem(c, 'aaaa', 8, &size, data); P("get missing err %d\n", e);
    e = AddCollectionItem(c, 'aaaa', 7, 6, "ALPHA!"); memset(data, 0, 16); size = 16; GetCollectionItem(c, 'aaaa', 7, &size, data); P("replace err %d count %d \"%s\"\n", e, (int)CountCollectionItems(c), data);
    SInt32 id = 0, index = 0, attrs = 0;
    e = GetTaggedCollectionItemInfo(c, 'bbbb', 2, &id, &index, &size, &attrs); P("tagged err %d id %d index %d size %d\n", e, (int)id, (int)index, (int)size);
    e = GetCollectionItemInfo(c, 'cccc', -4, &index, &size, &attrs); P("info err %d index %d size %d\n", e, (int)index, (int)size);
    CollectionTag tag = 0; e = GetIndexedCollectionTag(c, 2, &tag); P("tag 2 err %d '%.4s'\n", e, (char *)&tag);
    e = GetIndexedCollectionTag(c, 4, &tag); P("tag 4 err %d\n", e);
    e = SetCollectionItemInfo(c, 'bbbb', 1, kCollectionLockMask, kCollectionLockMask); P("lock err %d\n", e);
    e = GetCollectionItemInfo(c, 'bbbb', 1, &index, &size, &attrs); P("locked attrs %08x\n", (unsigned)attrs);
    e = AddCollectionItem(c, 'bbbb', 1, 3, "two"); P("replace locked err %d\n", e);
    e = ReplaceIndexedCollectionItem(c, 2, 3, "two"); P("replace indexed locked err %d\n", e);
    size = 16; memset(data, 0, 16); GetCollectionItem(c, 'bbbb', 1, &size, data); P("locked data \"%s\"\n", data);
    e = RemoveCollectionItem(c, 'bbbb', 2); P("remove unlocked err %d\n", e);
    e = RemoveCollectionItem(c, 'bbbb', 1); P("remove locked err %d count %d\n", e, (int)CountCollectionItems(c));
    e = RemoveIndexedCollectionItem(c, 2); P("remove indexed locked err %d count %d\n", e, (int)CountCollectionItems(c));
    PurgeCollection(c, kCollectionLockMask, kCollectionLockMask); P("purge locked count %d\n", (int)CountCollectionItems(c));
    PurgeCollectionTag(c, 'bbbb'); P("purge tag locked count %d\n", (int)CountCollectionItems(c));
    AddCollectionItem(c, 'bbbb', 1, 3, "one"); AddCollectionItem(c, 'bbbb', 2, 5, "bravo"); SetCollectionItemInfo(c, 'bbbb', 1, kCollectionLockMask | 5, kCollectionLockMask | 5);
    P("restored count %d\n", (int)CountCollectionItems(c));
#ifndef PROBE_CLASSIC
    SetCollectionExceptionProc(c, NewCollectionExceptionUPP(exception));
    e = RemoveCollectionItem(c, 'zzzz', 1); P("remove missing err %d excepted %d\n", e, excepted);
    SetCollectionExceptionProc(c, NULL);
#endif
    e = RemoveCollectionItem(c, 'zzzz', 1); P("remove missing err %d\n", e);
    e = SetCollectionItemInfo(c, 'cccc', -4, kCollectionPersistenceMask, 0); P("unpersist err %d\n", e);
    Handle flat = NewHandle(0);
    e = FlattenCollectionToHdl(c, flat); P("flatten err %d size %ld\n", e, GetHandleSize(flat));
    P("  bytes");
    for (long i = 0; i < GetHandleSize(flat) && i < 200; i++) P(" %02x", (unsigned char)(*flat)[i]);
    P("\n");
    Collection d = NewCollection();
    e = UnflattenCollectionFromHdl(d, flat); P("unflatten err %d count %d\n", e, (int)CountCollectionItems(d));
    e = GetCollectionItemInfo(d, 'bbbb', 1, &index, &size, &attrs); P("copy locked err %d attrs %08x\n", e, (unsigned)attrs);
    e = GetCollectionItemInfo(d, 'cccc', -4, &index, &size, &attrs); P("copy unpersisted err %d\n", e);
    Collection copy = CopyCollection(c, NULL); P("copy count %d\n", (int)CountCollectionItems(copy));
    Collection clone = CloneCollection(c); P("clone same %d owners %d\n", clone == c, (int)CountCollectionOwners(c));
    DisposeCollection(clone); P("owners %d\n", (int)CountCollectionOwners(c));
    PurgeCollectionTag(c, 'aaaa'); P("purged tag count %d\n", (int)CountCollectionItems(c));
    PurgeCollection(c, kCollectionLockMask, kCollectionLockMask); P("purged locked count %d\n", (int)CountCollectionItems(c));
    e = RemoveIndexedCollectionItem(c, 9); P("remove index err %d\n", e);
    e = RemoveIndexedCollectionItem(c, 1); P("remove index 1 err %d count %d\n", e, (int)CountCollectionItems(c));
    Handle got = NewHandle(0); e = GetIndexedCollectionItemHdl(d, 1, got); P("hdl err %d size %ld\n", e, GetHandleSize(got));
    SetCollectionDefaultAttributes(c, kCollectionAllAttributes, 0x12); P("defaults %08x\n", (unsigned)GetCollectionDefaultAttributes(c));
    EmptyCollection(c); P("emptied %d\n", (int)CountCollectionItems(c));
    DisposeCollection(c); DisposeCollection(d); DisposeCollection(copy);
}
#ifndef PROBE_CLASSIC
static OSStatus heard; static void *heardWith;
static OSStatus notify(OSType message, void *arg, void *refCon) { heard = (OSStatus)message; heardWith = refCon; return 0; }

static void folders(void) {
    P("== Folders\n");
    short vol; long dir; OSErr e = FindFolder(kUserDomain, kPreferencesFolderType, true, &vol, &dir);
    Str63 name; short found = 0;
    e = GetFolderName(kUserDomain, kPreferencesFolderType, &found, name); P("name err %d", e); pstr("", name);
    OSType type = 0;
    e = IdentifyFolder(vol, dir, &type); P("identify err %d '%.4s'\n", e, (char *)&type);
    type = 0; e = IdentifyFolder(vol, 2, &type); P("identify root err %d '%.4s'\n", e, (char *)&type);
    FolderDesc desc; memset(&desc, 0, sizeof desc);
    e = GetFolderDescriptor(kPreferencesFolderType, sizeof desc, &desc); P("desc err %d size %ld type ok %d", e, (long)desc.descSize, desc.foldType == kPreferencesFolderType); pstr("", desc.name);
    e = GetFolderDescriptor('zzzz', sizeof desc, &desc); P("desc unknown err %d\n", e);
    e = AddFolderDescriptor('zzzz', 0, kRelativeFolder, kPreferencesFolderType, 0, 0, "\014Probe Folder", false); P("add desc err %d\n", e);
    e = AddFolderDescriptor('zzzz', 0, kRelativeFolder, kPreferencesFolderType, 0, 0, "\014Probe Folder", false); P("add desc again err %d\n", e);
    e = GetFolderDescriptor('zzzz', sizeof desc, &desc); P("desc added err %d", e); pstr("", desc.name);
    UInt32 total = 0; OSType types[4];
    e = GetFolderTypes(4, &total, types); P("types err %d some %d\n", e, total > 4);
    e = RemoveFolderDescriptor('zzzz'); P("remove desc err %d\n", e);
    e = RemoveFolderDescriptor('zzzz'); P("remove desc again err %d\n", e);
    e = AddFolderRouting('TEXT', kSystemFolderType, kPreferencesFolderType, 0, false); P("route err %d\n", e);
    e = AddFolderRouting('TEXT', kSystemFolderType, kPreferencesFolderType, 0, false); P("route again err %d\n", e);
    OSType to = 0; RoutingFlags flags = 9;
    e = FindFolderRouting('TEXT', kSystemFolderType, &to, &flags); P("find route err %d to pref %d flags %d\n", e, to == kPreferencesFolderType, (int)flags);
    FolderRouting routes[2]; total = 0;
    e = GetFolderRoutings(2, &total, sizeof(FolderRouting), routes); P("routes err %d total %d type ok %d\n", e, (int)total, routes[0].fileType == 'TEXT');
    e = RemoveFolderRouting('TEXT', kSystemFolderType); P("unroute err %d\n", e);
    e = FindFolderRouting('TEXT', kSystemFolderType, &to, &flags); P("find gone err %d\n", e);
    Boolean inside = false; FSRef ref;
    FSFindFolder(kUserDomain, kPreferencesFolderType, true, &ref);
    e = FSDetermineIfRefIsEnclosedByFolder(kUserDomain, kDomainLibraryFolderType, &ref, &inside); P("enclosed err %d %d\n", e, inside);
    e = FSDetermineIfRefIsEnclosedByFolder(kUserDomain, kDocumentsFolderType, &ref, &inside); P("not enclosed err %d %d\n", e, inside);
    e = DetermineIfPathIsEnclosedByFolder(kUserDomain, kCurrentUserFolderType, (const UInt8 *)"/nowhere/at/all", true, &inside); P("path err %d %d\n", e, inside);
    FolderManagerNotificationUPP upp = NewFolderManagerNotificationUPP(notify);
    e = FolderManagerRegisterNotificationProc(upp, (void *)7, 0); P("register err %d\n", e);
    OSStatus s = FolderManagerRegisterCallNotificationProcs('test', NULL, 0); P("called %d heard %d with %d\n", (int)s, heard == 'test', (int)(long)heardWith);
    e = FolderManagerUnregisterNotificationProc(upp, (void *)7); P("unregister err %d\n", e);
    e = FolderManagerUnregisterNotificationProc(upp, (void *)7); P("unregister again err %d\n", e);
    FSRef ext; e = FSFindFolderExtended(kUserDomain, kPreferencesFolderType, true, 0, NULL, &ext); P("extended err %d same %d\n", e, FSCompareFSRefs(&ref, &ext) == noErr);
}

static int kept;
static OSStatus keeper(ScrapRef scrap, ScrapFlavorType type, void *data) {
    kept++;
    return PutScrapFlavor(scrap, type, kScrapFlavorMaskNone, 5, "later");
}

static void scrap(void) {
    P("== Scrap\n");
    OSStatus e = ClearCurrentScrap(); P("clear err %d\n", (int)e);
    ScrapRef s = NULL; e = GetCurrentScrap(&s); P("current err %d ok %d\n", (int)e, s != NULL);
    UInt32 count = 9; e = GetScrapFlavorCount(s, &count); P("count err %d %d\n", (int)e, (int)count);
    Size size = 0; e = GetScrapFlavorSize(s, 'TEXT', &size); P("size none err %d\n", (int)e);
    e = PutScrapFlavor(s, 'TEXT', kScrapFlavorMaskNone, 5, "hello"); P("put err %d\n", (int)e);
    e = PutScrapFlavor(s, 'TEXT', kScrapFlavorMaskNone, 5, "again"); P("put again err %d\n", (int)e);
    e = PutScrapFlavor(s, 'bin ', kScrapFlavorMaskSenderOnly, 3, "\1\2\3"); P("put bin err %d\n", (int)e);
    e = PutScrapFlavor(s, 'bad ', 0x100, 3, "abc"); P("put bad flags err %d\n", (int)e);
    e = GetScrapFlavorSize(s, 'TEXT', &size); P("size err %d %ld\n", (int)e, (long)size);
    char data[16]; memset(data, 0, 16); size = 3;
    e = GetScrapFlavorData(s, 'TEXT', &size, data); P("data err %d size %ld \"%s\"\n", (int)e, (long)size, data);
    size = 16; e = GetScrapFlavorData(s, 'TEXT', &size, data); P("data all err %d size %ld \"%.5s\"\n", (int)e, (long)size, data);
    ScrapFlavorFlags flags = 9; e = GetScrapFlavorFlags(s, 'bin ', &flags); P("flags err %d %d\n", (int)e, (int)flags);
    e = GetScrapFlavorFlags(s, 'none', &flags); P("flags none err %d\n", (int)e);
    e = GetScrapFlavorCount(s, &count); P("count %d\n", (int)count);
    ScrapFlavorInfo info[4]; count = 4; e = GetScrapFlavorInfoList(s, &count, info);
    P("list err %d count %d has text %d\n", (int)e, (int)count, info[0].flavorType == 'TEXT' || info[1].flavorType == 'TEXT');
    ScrapPromiseKeeperUPP upp = NewScrapPromiseKeeperUPP(keeper);
    e = SetScrapPromiseKeeper(s, upp, NULL); P("keeper err %d\n", (int)e);
    e = PutScrapFlavor(s, 'prom', kScrapFlavorMaskNone, kScrapFlavorSizeUnknown, NULL); P("promise err %d\n", (int)e);
    size = 16; memset(data, 0, 16); e = GetScrapFlavorData(s, 'prom', &size, data); P("promised err %d size %ld \"%s\" kept %d\n", (int)e, (long)size, data, kept);
    e = CallInScrapPromises(); P("callin err %d kept %d\n", (int)e, kept);
    ScrapRef named = NULL; e = GetScrapByName(CFSTR("com.perry.probe"), kScrapClearNamedScrap, &named); P("named err %d other %d\n", (int)e, named != s);
    e = GetScrapFlavorCount(named, &count); P("named count %d\n", (int)count);
    ScrapRef again = NULL; GetScrapByName(kScrapClipboardScrap, kScrapGetNamedScrap, &again); P("clipboard same %d\n", again == s);
    e = ClearCurrentScrap(); GetCurrentScrap(&s); GetScrapFlavorCount(s, &count); P("cleared err %d count %d\n", (int)e, (int)count);
    e = GetScrapFlavorSize((ScrapRef)&count, 'TEXT', &size); P("bad ref err %d\n", (int)e);
}

#endif

#ifdef PROBE_CLASSIC
int main(void) {
    InitGraf(&qd.thePort); InitFonts(); InitWindows(); InitMenus(); TEInit(); InitDialogs(NULL); InitCursor();
    FSSpec spec;
    FSMakeFSSpec(0, 0, "\014Managers.txt", &spec);
    FSpDelete(&spec); FSpCreate(&spec, 'ttxt', 'TEXT', smSystemScript);
    FSpOpenDF(&spec, fsRdWrPerm, &out);
    memory(); resources(); aliases(); collections();
    FSClose(out);
    return 0;
}
#else
int main(int argc, char **argv) {
    const char *which = argc > 1 ? argv[1] : "mrafsc";
    if (strchr(which, 'm')) memory();
    if (strchr(which, 'r') || strchr(which, 'a')) resources();
    if (strchr(which, 'a')) aliases();
    if (strchr(which, 'f')) folders();
    if (strchr(which, 's')) scrap();
    if (strchr(which, 'c')) collections();
    return 0;
}
#endif
