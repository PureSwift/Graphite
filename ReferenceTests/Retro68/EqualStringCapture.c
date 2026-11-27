#include <Files.h>
#include <TextUtils.h>

/* A fixed-size, versioned capture; integers are represented as bytes. */
static const unsigned char header[] = { 'G', 'E', 'Q', '1' };
static unsigned char row[32];
static const unsigned char fileName[] = { 15, 'E', 'q', 'u', 'a', 'l', 'S', 't', 'r', 'i', 'n', 'g', '.', 'b', 'i', 'n' };

static OSErr writeBytes(short ref, const void *bytes, long length)
{
    long actual = length;
    OSErr error = FSWrite(ref, &actual, bytes);
    return error != noErr ? error : (actual == length ? noErr : writErr);
}

int main(void)
{
    unsigned char first[2] = { 1, 0 }, second[2] = { 1, 0 };
    short ref;
    int mode, a, b, i;
    OSErr error;

    /* Refuse to overwrite a previous capture. */
    error = Create(fileName, 0, 'Grph', 'DATA');
    if (error != noErr) return 1;
    error = FSOpen(fileName, 0, &ref);
    if (error != noErr) return 2;
    error = writeBytes(ref, header, sizeof(header));
    for (mode = 0; mode < 4 && error == noErr; ++mode) {
        for (a = 0; a < 256 && error == noErr; ++a) {
            first[1] = a;
            for (i = 0; i < 32; ++i) row[i] = 0;
            for (b = 0; b < 256; ++b) {
                second[1] = b;
                if (EqualString(first, second, (mode & 2) != 0, (mode & 1) != 0))
                    row[b / 8] |= 1 << (b % 8);
            }
            error = writeBytes(ref, row, sizeof(row));
        }
    }
    if (FSClose(ref) != noErr) return 3;
    return error == noErr ? 0 : 4;
}
