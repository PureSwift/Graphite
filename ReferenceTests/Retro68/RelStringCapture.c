/*
 * Captures RelString, the ordering HFS catalogs sort names by, into
 * "RelString.bin" in the application's folder. It refuses to overwrite an
 * existing capture.
 *
 * Format GRS1: four ASCII magic bytes; four 256 x 256 matrices of one-byte
 * pairs in mode order caseSensitive * 2 + diacriticSensitive, rows in
 * first-byte order, each byte RelString's result (-1, 0 or 1) as a signed
 * byte; then the count of multi-byte cases and, for each, its four results
 * in mode order. The cases are listed in `cases` below, in order, and in
 * Graphite's TextUtilitiesTests.
 */
#include <Files.h>
#include <OSUtils.h>

static const unsigned char header[] = { 'G', 'R', 'S', '1' };
static const unsigned char fileName[] = { 13, 'R', 'e', 'l', 'S', 't', 'r', 'i', 'n', 'g', '.', 'b', 'i', 'n' };
static signed char row[256];

/* Pascal strings: a length byte, then the bytes. */
static const unsigned char *const cases[][2] = {
    { (const unsigned char *)"\001a", (const unsigned char *)"\001a" },
    { (const unsigned char *)"\001a", (const unsigned char *)"\002ab" },
    { (const unsigned char *)"\002ab", (const unsigned char *)"\001a" },
    { (const unsigned char *)"\000", (const unsigned char *)"\001a" },
    { (const unsigned char *)"\001a", (const unsigned char *)"\000" },
    { (const unsigned char *)"\000", (const unsigned char *)"\000" },
    { (const unsigned char *)"\002ab", (const unsigned char *)"\001b" },
    { (const unsigned char *)"\001b", (const unsigned char *)"\002ab" },
    { (const unsigned char *)"\002Ab", (const unsigned char *)"\002aB" },
    { (const unsigned char *)"\002aB", (const unsigned char *)"\002Ab" },
    { (const unsigned char *)"\003abc", (const unsigned char *)"\003abd" },
    { (const unsigned char *)"\003ABC", (const unsigned char *)"\003abd" },
    { (const unsigned char *)"\002e\216", (const unsigned char *)"\002ee" },
    { (const unsigned char *)"\002\216x", (const unsigned char *)"\002ez" },
    { (const unsigned char *)"\003a b", (const unsigned char *)"\003a\312b" },
    { (const unsigned char *)"\004Zeta", (const unsigned char *)"\005alpha" },
    { (const unsigned char *)"\006File10", (const unsigned char *)"\005File2" },
    { (const unsigned char *)"\002a\000", (const unsigned char *)"\001a" },
    { (const unsigned char *)"\002\216a", (const unsigned char *)"\002Eb" },
    { (const unsigned char *)"\002Ea", (const unsigned char *)"\002\216b" },
};

static OSErr writeBytes(short ref, const void *bytes, long length)
{
    long actual = length;
    OSErr error = FSWrite(ref, &actual, bytes);
    return error != noErr ? error : (actual == length ? noErr : writErr);
}

int main(void)
{
    unsigned char first[2] = { 1, 0 }, second[2] = { 1, 0 };
    unsigned char count = sizeof(cases) / sizeof(cases[0]);
    signed char results[4];
    short ref;
    int mode, a, b, i;
    OSErr error;

    error = Create(fileName, 0, 'Grph', 'DATA');
    if (error != noErr) return 1;
    error = FSOpen(fileName, 0, &ref);
    if (error != noErr) return 2;
    error = writeBytes(ref, header, sizeof(header));
    for (mode = 0; mode < 4 && error == noErr; ++mode) {
        for (a = 0; a < 256 && error == noErr; ++a) {
            first[1] = a;
            for (b = 0; b < 256; ++b) {
                second[1] = b;
                row[b] = (signed char)RelString(first, second, (mode & 2) != 0, (mode & 1) != 0);
            }
            error = writeBytes(ref, row, sizeof(row));
        }
    }
    if (error == noErr) error = writeBytes(ref, &count, 1);
    for (i = 0; i < count && error == noErr; ++i) {
        for (mode = 0; mode < 4; ++mode)
            results[mode] = (signed char)RelString(cases[i][0], cases[i][1], (mode & 2) != 0, (mode & 1) != 0);
        error = writeBytes(ref, results, sizeof(results));
    }
    if (FSClose(ref) != noErr) return 3;
    return error == noErr ? 0 : 4;
}
