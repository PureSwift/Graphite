/*
 * Captures how the Apple Event Manager puts parameters in an event or a
 * record and takes them out: AEPutParamPtr, AEPutParamDesc,
 * AEPutAttributePtr, AEDeleteParam, AESizeOfParam, and what each does to an
 * event, to a record, to a list and to a null descriptor, and when the keyword
 * is there and when it is not.
 *
 * It sends nothing. It writes its results as text lines to
 * "AppleEventParams.txt" in its own folder, and refuses to run if that is
 * already there.
 */
#include <AppleEvents.h>
#include <Files.h>
#include <Processes.h>
#include <stdio.h>
#include <string.h>

static short out;

static void line(const char *text)
{
    long count = strlen(text);
    FSWrite(out, &count, text);
    count = 1;
    FSWrite(out, &count, "\r");
    FlushVol(0, 0);
}

static void pstr(Str255 to, const char *from)
{
    int n = 0;
    while (from[n] && n < 255) { to[n + 1] = (unsigned char)from[n]; ++n; }
    to[0] = (unsigned char)n;
}

static void result(const char *label, OSErr error)
{
    char text[200];
    sprintf(text, "%s -> %d", label, error);
    line(text);
}

/* The parameter's type and size, or the error. */
static void size(const char *label, AEDesc *d, AEKeyword key)
{
    DescType type = 0;
    Size n = -1;
    OSErr error = AESizeOfParam(d, key, &type, &n);
    char text[200];
    sprintf(text, "%s -> %d size %ld", label, error, error == noErr ? (long)n : -1L);
    line(text);
}

/* The long a parameter holds, or the error. */
static void number(const char *label, AEDesc *d, AEKeyword key)
{
    long value = -9999;
    DescType type = 0;
    Size n = 0;
    OSErr error = AEGetParamPtr(d, key, 'long', &type, (Ptr)&value, 4, &n);
    char text[200];
    sprintf(text, "%s -> %d value %ld", label, error, error == noErr ? value : -9999L);
    line(text);
}

static void count(const char *label, AEDesc *d)
{
    long n = -9999;
    OSErr error = AECountItems(d, &n);
    char text[200];
    sprintf(text, "%s -> %d count %ld", label, error, error == noErr ? n : -9999L);
    line(text);
}

int main(void)
{
    Str255 name;
    short vRef;
    ProcessSerialNumber psn;
    AEDesc target, event, record, list, null, other;
    long v;
    char hello[] = "hello";
    DescType type;
    Size n;
    long attr;

    pstr(name, "AppleEventParams.txt");
    if (FSOpen(name, 0, &vRef) == noErr) { FSClose(vRef); return 1; }
    if (Create(name, 0, 'Grph', 'TEXT') != noErr) return 2;
    if (FSOpen(name, 0, &out) != noErr) return 3;

    psn.highLongOfPSN = 0;
    psn.lowLongOfPSN = kCurrentProcess;
    AECreateDesc(typeProcessSerialNumber, &psn, sizeof psn, &target);
    result("CreateAppleEvent", AECreateAppleEvent('Grph', 'test', &target, kAutoGenerateReturnID, kAnyTransactionID, &event));

    /* Putting parameters in an event. */
    v = 11;
    result("PutParamPtr key1", AEPutParamPtr(&event, 'key1', 'long', &v, 4));
    result("PutParamPtr key2", AEPutParamPtr(&event, 'key2', typeChar, hello, 5));
    number("GetParamPtr key1", &event, 'key1');
    count("CountItems event", &event);
    v = 22;
    result("PutParamPtr key1 again", AEPutParamPtr(&event, 'key1', 'long', &v, 4));
    number("GetParamPtr key1 after replacing", &event, 'key1');
    size("SizeOfParam key1", &event, 'key1');
    size("SizeOfParam key2", &event, 'key2');
    size("SizeOfParam missing", &event, 'nope');
    v = 33;
    AECreateDesc('long', &v, 4, &other);
    result("PutParamDesc key3", AEPutParamDesc(&event, 'key3', &other));
    result("PutParamDesc key3 again with the same desc", AEPutParamDesc(&event, 'key3', &other));
    AEDisposeDesc(&other);
    number("GetParamPtr key3", &event, 'key3');

    /* Deleting. */
    result("DeleteParam key1", AEDeleteParam(&event, 'key1'));
    number("GetParamPtr key1 after deleting", &event, 'key1');
    result("DeleteParam key1 again", AEDeleteParam(&event, 'key1'));
    result("DeleteParam missing", AEDeleteParam(&event, 'nope'));
    number("GetParamPtr key3 still there", &event, 'key3');
    size("SizeOfParam key2 still there", &event, 'key2');
    result("DeleteParam key2", AEDeleteParam(&event, 'key2'));
    result("DeleteParam key3", AEDeleteParam(&event, 'key3'));
    count("CountItems event with no parameters", &event);

    /* Attributes are not parameters. */
    attr = 0;
    result("GetAttributePtr evcl", AEGetAttributePtr(&event, keyEventClassAttr, typeType, &type, &attr, 4, &n));
    result("DeleteParam evcl (an attribute)", AEDeleteParam(&event, keyEventClassAttr));
    result("GetAttributePtr evcl after", AEGetAttributePtr(&event, keyEventClassAttr, typeType, &type, &attr, 4, &n));
    result("DeleteParam addr (an attribute)", AEDeleteParam(&event, keyAddressAttr));
    result("GetAttributePtr addr after", AEGetAttributePtr(&event, keyAddressAttr, typeWildCard, &type, &attr, 0, &n));
    v = 5;
    result("PutAttributePtr evcl", AEPutAttributePtr(&event, keyEventClassAttr, typeType, "Grph", 4));
    result("GetAttributePtr evcl after putting", AEGetAttributePtr(&event, keyEventClassAttr, typeType, &type, &attr, 4, &n));
    result("PutParamPtr evcl (a parameter of that name)", AEPutParamPtr(&event, keyEventClassAttr, 'long', &v, 4));
    result("DeleteParam evcl (now a parameter too)", AEDeleteParam(&event, keyEventClassAttr));
    result("GetAttributePtr evcl after both", AEGetAttributePtr(&event, keyEventClassAttr, typeType, &type, &attr, 4, &n));
    AEDisposeDesc(&event);

    /* A record. */
    result("CreateList record", AECreateList(NULL, 0, true, &record));
    v = 1;
    result("PutParamPtr rec k001", AEPutParamPtr(&record, 'k001', 'long', &v, 4));
    count("CountItems record", &record);
    result("DeleteParam rec k001", AEDeleteParam(&record, 'k001'));
    result("DeleteParam rec k001 again", AEDeleteParam(&record, 'k001'));
    count("CountItems record after", &record);
    result("PutParamPtr rec k002", AEPutParamPtr(&record, 'k002', 'long', &v, 4));
    result("DeleteParam rec k002", AEDeleteParam(&record, 'k002'));
    AEDisposeDesc(&record);

    /* A list takes no keywords. */
    result("CreateList list", AECreateList(NULL, 0, false, &list));
    result("PutParamPtr list k001", AEPutParamPtr(&list, 'k001', 'long', &v, 4));
    result("DeleteParam list k001", AEDeleteParam(&list, 'k001'));
    result("SizeOfParam list k001", AESizeOfParam(&list, 'k001', &type, &n) );
    AEDisposeDesc(&list);

    /* A descriptor that is neither. */
    AECreateDesc('long', &v, 4, &other);
    result("PutParamPtr on a long", AEPutParamPtr(&other, 'k001', 'long', &v, 4));
    result("DeleteParam on a long", AEDeleteParam(&other, 'k001'));
    AEDisposeDesc(&other);
    null.descriptorType = typeNull;
    null.dataHandle = NULL;
    result("PutParamPtr on a null descriptor", AEPutParamPtr(&null, 'k001', 'long', &v, 4));
    result("DeleteParam on a null descriptor", AEDeleteParam(&null, 'k001'));
    result("DeleteParam on a null pointer", AEDeleteParam(NULL, 'k001'));

    AEDisposeDesc(&target);
    line("done");
    FSClose(out);
    FlushVol(0, 0);
    return 0;
}
