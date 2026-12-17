// Records what HIServices' Internet Config answers, for InternetConfigTests:
// a mapping table of this program's own, and preferences nobody has set. It
// changes no preference, and prints none of the user's.
//
//   clang -framework Carbon InternetConfigCapture.c -o capture && ./capture

#pragma clang diagnostic ignored "-Wdeprecated-declarations"
#include <Carbon/Carbon.h>
#include <stdio.h>
#include <string.h>

static ICInstance ic;

static void string(const unsigned char *s) { printf("\"%.*s\"", s[0], (const char *)s + 1); }

static void bytes(const void *at, long count) {
    for (long i = 0; i < count; i++) printf("%02x", ((const unsigned char *)at)[i]);
}

static void toPascal(Str255 to, const char *from) {
    to[0] = (unsigned char)strlen(from);
    memcpy(to + 1, from, to[0]);
}

// Both fields' values are told apart from what a call leaves alone.
static void get(const char *label, const char *key, long size, Boolean buffer) {
    Str255 name;
    toPascal(name, key);
    unsigned char data[64];
    memset(data, 0xEE, sizeof data);
    ICAttr attributes = 77;
    OSStatus status = ICGetPref(ic, name, &attributes, buffer ? data : NULL, &size);
    printf("get %s: %d attributes %u size %ld ", label, (int)status, (unsigned)attributes, size);
    if (buffer) bytes(data, 8); else printf("-");
    printf("\n");
}

static void find(const char *label, const char *key) {
    Str255 name;
    toPascal(name, key);
    ICAttr attributes = 77;
    Handle handle = NewHandle(3);
    memcpy(*handle, "old", 3);
    OSStatus status = ICFindPrefHandle(ic, name, &attributes, handle);
    printf("find %s: %d attributes %u ", label, (int)status, (unsigned)attributes);
    bytes(*handle, GetHandleSize(handle));
    printf("\n");
}

static void preferences(void) {
    get("missing", "Graphite Missing", 8, true);
    get("missing, no buffer", "Graphite Missing", 8, false);
    get("empty key", "", 8, true);
    find("missing", "Graphite Missing");
    printf("end with no session: %d\n", (int)ICEnd(ic));
    printf("begin read: %d\n", (int)ICBegin(ic, icReadOnlyPerm));
    ICPerm permission = 9;
    OSStatus status = ICGetPerm(ic, &permission);
    printf("permission: %d %u\n", (int)status, permission);
    printf("end: %d\n", (int)ICEnd(ic));
    printf("begin 9: %d\n", (int)ICBegin(ic, 9));
    Str255 name;
    toPascal(name, "Graphite Missing");
    printf("delete missing: %d\n", (int)ICDeletePref(ic, name));
    Str255 key = { 0 };
    printf("index 0: %d\n", (int)ICGetIndPref(ic, 0, key));
}

static ICMapEntry entry(OSType type, OSType creator, ICMapEntryFlags flags, const char *extension, const char *mime, const char *name) {
    ICMapEntry made;
    memset(&made, 0, sizeof made);
    made.totalLength = 999;
    made.fixedLength = kICMapFixedLength;
    made.version = 7;
    made.fileType = type;
    made.fileCreator = creator;
    made.postCreator = 'POST';
    made.flags = flags;
    toPascal(made.extension, extension);
    toPascal(made.creatorAppName, "App");
    toPascal(made.postAppName, "Post");
    toPascal(made.MIMEType, mime);
    toPascal(made.entryName, name);
    return made;
}

static void show(const char *label, OSStatus status, const ICMapEntry *e) {
    printf("%s: %d", label, (int)status);
    if (status == 0) {
        printf(" total %d fixed %d version %d type %08x creator %08x post %08x flags %d ", e->totalLength, e->fixedLength,
               e->version, (unsigned)e->fileType, (unsigned)e->fileCreator, (unsigned)e->postCreator, (int)e->flags);
        string(e->extension); printf(" "); string(e->creatorAppName); printf(" "); string(e->postAppName); printf(" ");
        string(e->MIMEType); printf(" "); string(e->entryName);
    }
    printf("\n");
}

static void count(const char *label, Handle entries) {
    long number = 77;
    OSStatus status = ICCountMapEntries(ic, entries, &number);
    printf("count %s: %d %ld, %ld bytes\n", label, (int)status, number, (long)GetHandleSize(entries));
}

// The entry is cleared first, to tell a call that leaves it alone.
static void at(const char *label, Handle entries, long position) {
    ICMapEntry found;
    memset(&found, 0, sizeof found);
    OSStatus status = ICGetMapEntry(ic, entries, position, &found);
    show(label, status, &found);
}

static void byName(Handle entries, const char *file) {
    Str255 name;
    toPascal(name, file);
    ICMapEntry found;
    char label[80];
    snprintf(label, sizeof label, "name %s", file);
    show(label, ICMapEntriesFilename(ic, entries, name, &found), &found);
}

static void byType(Handle entries, OSType type, OSType creator, const char *file) {
    Str255 name;
    toPascal(name, file);
    ICMapEntry found;
    char label[80];
    snprintf(label, sizeof label, "type %08x %08x %s", (unsigned)type, (unsigned)creator, file);
    show(label, ICMapEntriesTypeCreator(ic, entries, type, creator, name, &found), &found);
}

static void map(void) {
    Handle entries = NewHandle(0);
    ICMapEntry found;
    long position = 77;
    count("empty", entries);
    show("index 1 of empty", ICGetIndMapEntry(ic, entries, 1, &position, &found), &found);
    ICMapEntry text = entry('TEXT', 'ttxt', 4, ".txt", "text/plain", "Text");
    ICMapEntry tar = entry('TARF', 'SITx', 5, ".tar", "application/x-tar", "Tar");
    ICMapEntry tarGzip = entry('Gzip', 'SITx', 5, ".tar.gz", "application/x-gtar", "Tar, compressed");
    ICMapEntry gzip = entry('Gzip', 'Gzip', 5, ".gz", "application/x-gzip", "Compressed");
    ICMapEntry outgoing = entry('OUTG', 'ttxt', 4 | kICMapNotIncomingMask, ".out", "text/x-out", "Outgoing only");
    ICMapEntry incoming = entry('INCO', 'ttxt', 4 | kICMapNotOutgoingMask, ".inc", "text/x-inc", "Incoming only");
    ICMapEntry html = entry('TEXT', 'MOSS', 4, ".html", "text/html", "Web page");
    ICMapEntry bare = entry('BARE', 'ttxt', 4, "", "text/x-bare", "No extension");
    printf("add: %d\n", (int)ICAddMapEntry(ic, entries, &text));
    count("one", entries);
    printf("bytes "); bytes(*entries, GetHandleSize(entries)); printf("\n");
    at("at 0", entries, 0);
    long first = GetHandleSize(entries);
    ICAddMapEntry(ic, entries, &gzip);
    ICAddMapEntry(ic, entries, &tar);
    ICAddMapEntry(ic, entries, &tarGzip);
    ICAddMapEntry(ic, entries, &outgoing);
    ICAddMapEntry(ic, entries, &incoming);
    ICAddMapEntry(ic, entries, &html);
    ICAddMapEntry(ic, entries, &bare);
    count("eight", entries);
    for (long i = 0; i <= 9; i++) {
        char label[40];
        position = 77;
        OSStatus status = ICGetIndMapEntry(ic, entries, i, &position, &found);
        snprintf(label, sizeof label, "index %ld position %ld", i, position);
        show(label, status, &found);
    }
    at("inside an entry", entries, 1);
    at("at the end", entries, GetHandleSize(entries));
    at("before the start", entries, -1);
    byName(entries, "read me.txt");
    byName(entries, "READ ME.TXT");
    byName(entries, "read me.txt.bak");
    byName(entries, ".txt");
    byName(entries, "txt");
    byName(entries, "a.gz");
    byName(entries, "a.tar");
    byName(entries, "a.tar.gz");
    byName(entries, "a.out");
    byName(entries, "a.inc");
    byName(entries, "a.none");
    byName(entries, "");
    byType(entries, 'TEXT', 'ttxt', "");
    byType(entries, 'TEXT', 'MOSS', "");
    byType(entries, 'TEXT', 'MOSS', "a.txt");
    byType(entries, 'TEXT', 'ttxt', "a.html");
    byType(entries, 'TEXT', 'none', "a.html");
    byType(entries, 'TEXT', 'none', "");
    byType(entries, 'Gzip', 'none', "a.gz");
    byType(entries, 'Gzip', 'SITx', "a.gz");
    byType(entries, 'OUTG', 'ttxt', "");
    byType(entries, 'INCO', 'ttxt', "");
    byType(entries, 'none', 'ttxt', "a.txt");
    byType(entries, 0, 0, "a.txt");
    ICMapEntry longer = entry('TEXT', 'ttxt', 4, ".text", "text/plain", "Longer text");
    printf("set at 0: %d\n", (int)ICSetMapEntry(ic, entries, 0, &longer));
    count("set", entries);
    at("at 0", entries, 0);
    at("after it", entries, first + 8);
    printf("delete 0: %d\n", (int)ICDeleteMapEntry(ic, entries, 0));
    count("deleted", entries);
    at("at 0", entries, 0);
    printf("delete the end: %d\n", (int)ICDeleteMapEntry(ic, entries, GetHandleSize(entries)));
    // Entries that tie.
    ICMapEntry second = entry('TEXT', 'ttxt', 4, ".gz", "text/x-second", "Second");
    ICMapEntry other = entry('Gzip', 'SITx', 5, ".gz", "application/x-other", "Other");
    ICAddMapEntry(ic, entries, &second);
    ICAddMapEntry(ic, entries, &other);
    byName(entries, "a.gz");
    byName(entries, "a.tar.gz");
    byType(entries, 'Gzip', 'SITx', "a.gz");
    byType(entries, 'Gzip', 'none', "a.gz");
    byType(entries, 'Gzip', 'none', "a.tar.gz");
    byType(entries, 'Gzip', 'Gzip', "a.tar.gz");
    byType(entries, 'Gzip', 'SITx', "");
    byType(entries, 'Gzip', 'none', "");
    // An entry with bytes after its strings, which the total length counts.
    Handle extra = NewHandle(0);
    ICMapEntry wide = text;
    wide.fixedLength = kICMapFixedLength + 4;
    printf("add with a longer fixed part: %d, ", (int)ICAddMapEntry(ic, extra, &wide));
    bytes(*extra, GetHandleSize(extra));
    printf("\n");
    SetHandleSize(extra, 0);
    ICAddMapEntry(ic, extra, &text);
    SetHandleSize(extra, GetHandleSize(extra) + 3);
    count("with 3 bytes over", extra);
    SetHandleSize(extra, 10);
    count("cut short", extra);
}

int main(void) {
    setvbuf(stdout, NULL, _IOLBF, 0);
    printf("start: %d\n", (int)ICStart(&ic, 'grph'));
    UInt32 version = 0;
    OSStatus status = ICGetVersion(ic, kICComponentVersion, &version);
    printf("version: %d %08x\n", (int)status, (unsigned)version);
    map();
    preferences();
    printf("stop: %d\n", (int)ICStop(ic));
    printf("stop nothing: %d\n", (int)ICStop(NULL));
    return 0;
}
