/*
 * Captures what CreateObjSpecifier makes: the descriptor's type and the bytes
 * of its data handle, for the specifier BBEdit Lite 6.1 builds ("every text
 * window") and a few others, and what disposing the inputs leaves behind.
 *
 * It sends nothing. It writes its results as text lines to
 * "ObjectSpecifier.txt" in its own folder, and refuses to run if that is
 * already there. Each dump is the descriptor's type, its handle's size and the
 * handle's bytes.
 */
#include <AppleEvents.h>
#include <Files.h>
#include <MacMemory.h>
#include <stdio.h>
#include <string.h>

/* AEObjects.h, which Multiversal doesn't have. */
pascal OSErr CreateObjSpecifier(DescType desiredClass, AEDesc *theContainer, DescType keyForm,
                                AEDesc *keyData, Boolean disposeInputs, AEDesc *objSpecifier);

static short out;

static void line(const char *text)
{
    long count = strlen(text);
    FSWrite(out, &count, text);
    count = 1;
    FSWrite(out, &count, "\r");
    FlushVol(0, 0);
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
    static const unsigned char name[] = { 19, 'O','b','j','e','c','t','S','p','e','c','i','f','i','e','r','.','t','x','t' };
    AEDesc nothing, all, first, text, spec, nested, record;
    DescType ordinal;
    short ref;
    long index = 1;
    char title[] = "Notes";

    if (FSOpen(name, 0, &ref) == noErr) { FSClose(ref); return 1; }
    if (Create(name, 0, 'Grph', 'TEXT') != noErr) return 2;
    if (FSOpen(name, 0, &out) != noErr) return 3;

    nothing.descriptorType = typeNull;
    nothing.dataHandle = NULL;
    ordinal = 'all ';
    result("CreateDesc abso all", AECreateDesc('abso', &ordinal, 4, &all));
    ordinal = 'firs';
    result("CreateDesc abso firs", AECreateDesc('abso', &ordinal, 4, &first));
    result("CreateDesc TEXT", AECreateDesc(typeChar, title, 5, &text));
    dump("null container", &nothing);
    dump("the ordinal", &all);

    /* BBEdit's: every text window of the application. */
    result("CreateObjSpecifier TxtW indx all", CreateObjSpecifier('TxtW', &nothing, 'indx', &all, false, &spec));
    dump("every text window", &spec);
    dump("container afterwards", &nothing);
    dump("key data afterwards", &all);

    result("CreateObjSpecifier cwin name", CreateObjSpecifier('cwin', &nothing, 'name', &text, false, &nested));
    dump("window by name", &nested);
    result("CreateObjSpecifier cha firs in window", CreateObjSpecifier('cha ', &nested, 'indx', &first, false, &record));
    dump("first character of it", &record);

    result("CoerceDesc to reco", AECoerceDesc(&spec, typeAERecord, &record));
    dump("as a record", &record);
    {
        long count = -1;
        result("CountItems on the specifier", AECountItems(&spec, &count));
        result("CountItems on the record", AECountItems(&record, &count));
        result("the record's count", (OSErr)count);
    }

    /* Disposing the inputs: what is left in the caller's descriptors. */
    ordinal = 'all ';
    AECreateDesc('abso', &ordinal, 4, &all);
    AECreateDesc('long', &index, 4, &nested);
    result("CreateObjSpecifier disposing", CreateObjSpecifier('cwin', &nested, 'indx', &all, true, &spec));
    dump("disposing: result", &spec);
    dump("disposing: container left", &nested);
    dump("disposing: key data left", &all);

    line("done");
    FSClose(out);
    FlushVol(0, 0);
    return 0;
}
