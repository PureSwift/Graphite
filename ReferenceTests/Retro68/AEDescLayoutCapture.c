/*
 * Captures what the Apple Event Manager keeps in a descriptor's data handle:
 * lists, records and events, empty and with items, parameters and attributes,
 * nested, and after replacing and deleting. Programs that write that data
 * themselves (BBEdit Lite 6.1 does) depend on its layout.
 *
 * It sends nothing. It writes its results as text lines to "AEDescLayout.txt"
 * in its own folder, and refuses to run if that is already there. Each dump is
 * the descriptor's type, its handle's size and the handle's bytes.
 */
#include <AppleEvents.h>
#include <Files.h>
#include <MacMemory.h>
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

static void dump(const char *label, const AEDesc *d)
{
    char text[200];
    DescType type = d->descriptorType;
    Size size, i;
    int used;

    if (d->dataHandle == NULL) {
        sprintf(text, "%s: type %.4s handle nil", label, (const char *)&type);
        line(text);
        return;
    }
    size = GetHandleSize((Handle)d->dataHandle);
    sprintf(text, "%s: type %.4s size %ld", label, (const char *)&type, (long)size);
    line(text);
    used = 0;
    for (i = 0; i < size && i < 1024; ++i) {
        used += sprintf(text + used, "%02x", (unsigned char)(*(Handle)d->dataHandle)[i]);
        if (i % 4 == 3) text[used++] = ' ';
        if (i % 32 == 31 || i == size - 1) {
            text[used] = 0;
            line(text);
            used = 0;
        }
    }
}

int main(void)
{
    Str255 name;
    short vRef;
    ProcessSerialNumber psn;
    AEDesc target, event, record, list, inner, got, copy;
    long v;
    char hello[] = "hello";
    DescType keys[2];

    pstr(name, "AEDescLayout.txt");
    if (FSOpen(name, 0, &vRef) == noErr) { FSClose(vRef); return 1; }
    if (Create(name, 0, 'Grph', 'TEXT') != noErr) return 2;
    if (FSOpen(name, 0, &out) != noErr) return 3;

    /* A list: empty, then one item at a time. */
    result("CreateList list", AECreateList(NULL, 0, false, &list));
    dump("list empty", &list);
    v = 0x11223344;
    result("PutPtr long", AEPutPtr(&list, 0, 'long', &v, 4));
    dump("list long", &list);
    result("PutPtr TEXT 5", AEPutPtr(&list, 0, typeChar, hello, 5));
    dump("list long TEXT", &list);
    result("PutPtr TEXT 0", AEPutPtr(&list, 0, typeChar, hello, 0));
    dump("list long TEXT empty", &list);
    result("PutPtr null", AEPutPtr(&list, 0, typeNull, NULL, 0));
    dump("list long TEXT empty null", &list);
    result("DeleteItem 2", AEDeleteItem(&list, 2));
    dump("list after deleting item 2", &list);

    /* A record. */
    result("CreateList record", AECreateList(NULL, 0, true, &record));
    dump("record empty", &record);
    v = 1;
    result("PutParamPtr k001", AEPutParamPtr(&record, 'k001', 'long', &v, 4));
    dump("record k001", &record);
    result("PutParamPtr k002", AEPutParamPtr(&record, 'k002', typeChar, hello, 3));
    dump("record k001 k002", &record);
    v = 2;
    result("PutParamPtr k001 again", AEPutParamPtr(&record, 'k001', 'long', &v, 4));
    dump("record k001 replaced", &record);

    /* Nested: a list and a record in a record, a record in a list. */
    result("PutParamDesc list in record", AEPutParamDesc(&record, 'list', &list));
    dump("record with a list", &record);
    result("CreateList inner record", AECreateList(NULL, 0, true, &inner));
    v = 7;
    AEPutParamPtr(&inner, 'k007', 'long', &v, 4);
    result("PutParamDesc record in record", AEPutParamDesc(&record, 'reco', &inner));
    dump("record with a list and a record", &record);
    result("PutDesc record in list", AEPutDesc(&list, 0, &inner));
    dump("list with a record", &list);
    result("GetParamDesc list", AEGetParamDesc(&record, 'list', typeWildCard, &got));
    dump("the list got back", &got);
    AEDisposeDesc(&got);
    result("DuplicateDesc record", AEDuplicateDesc(&record, &copy));
    dump("the duplicate", &copy);
    AEDisposeDesc(&copy);
    AEDisposeDesc(&inner);
    AEDisposeDesc(&record);
    AEDisposeDesc(&list);

    /* An event for this process, with fixed IDs so two runs compare. */
    psn.highLongOfPSN = 0;
    psn.lowLongOfPSN = kCurrentProcess;
    result("CreateDesc target", AECreateDesc(typeProcessSerialNumber, &psn, sizeof psn, &target));
    dump("target", &target);
    result("CreateAppleEvent", AECreateAppleEvent('core', 'crel', &target, 0x1234, 0x55667788, &event));
    dump("event empty", &event);
    got.descriptorType = '????';
    got.dataHandle = (Handle)0x12345678;
    result("GetAttributeDesc optk on a new event", AEGetAttributeDesc(&event, keyOptionalKeywordAttr, typeAEList, &got));
    {
        char text[100];
        DescType type = got.descriptorType;
        sprintf(text, "  left type %.4s handle %08lx", (const char *)&type, (unsigned long)got.dataHandle);
        line(text);
    }
    v = 11;
    result("PutParamPtr key1", AEPutParamPtr(&event, 'key1', 'long', &v, 4));
    dump("event key1", &event);
    result("PutParamPtr key2", AEPutParamPtr(&event, 'key2', typeChar, hello, 5));
    dump("event key1 key2", &event);

    /* The optional keywords, as an attribute. */
    result("CreateList keywords", AECreateList(NULL, 0, false, &list));
    keys[0] = 'key1';
    keys[1] = 'key2';
    AEPutPtr(&list, 0, 'keyw', &keys[0], 4);
    AEPutPtr(&list, 0, 'keyw', &keys[1], 4);
    dump("keyword list", &list);
    result("PutAttributeDesc optk", AEPutAttributeDesc(&event, keyOptionalKeywordAttr, &list));
    dump("event with optk", &event);
    AEDisposeDesc(&list);
    result("GetAttributeDesc optk", AEGetAttributeDesc(&event, keyOptionalKeywordAttr, typeAEList, &got));
    dump("optk got back", &got);
    AEDisposeDesc(&got);
    v = 99;
    result("PutAttributePtr zzzz", AEPutAttributePtr(&event, 'zzzz', 'long', &v, 4));
    dump("event with another attribute", &event);
    result("DeleteParam key1", AEDeleteParam(&event, 'key1'));
    dump("event without key1", &event);
    result("DuplicateDesc event", AEDuplicateDesc(&event, &copy));
    dump("event duplicate", &copy);
    AEDisposeDesc(&copy);
    AEDisposeDesc(&event);

    /* An event with no target, and the automatic return ID. */
    result("CreateAppleEvent nil target", AECreateAppleEvent('Grph', 'test', NULL, kAutoGenerateReturnID, kAnyTransactionID, &event));
    dump("event without a target", &event);
    AEDisposeDesc(&event);

    AEDisposeDesc(&target);
    line("done");
    FSClose(out);
    FlushVol(0, 0);
    return 0;
}
