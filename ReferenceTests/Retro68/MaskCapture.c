/*
 * Captures SeedFill, CalcMask, SeedCFill, CalcCMask, CopyDeepMask and the
 * mask table. Writes "Mask.txt".
 */
#include "ProbeLog.h"

enum { rows = 12, words = 3, rowBytes = words * 2 };

static unsigned char source[rows * rowBytes];
static unsigned char result[rows * rowBytes];

/* A shape is rows of '#' and '.', 48 across at most. */
static void draw(const char *const *lines)
{
    int v, h;
    memset(source, 0, sizeof source);
    for (v = 0; v < rows && lines[v]; v++)
        for (h = 0; lines[v][h] && h < words * 16; h++)
            if (lines[v][h] == '#')
                source[v * rowBytes + h / 8] |= 0x80 >> (h % 8);
}

static const char *const ring[] = {
    "", ".########", ".#......#", ".#.####.#", ".#.#..#.#", ".#.####.#", ".#......#", ".########", "", 0
};
static const char *const cup[] = {
    "", "..#.....#", "..#.....#", "..#.....#", "..#######", "", 0
};
static const char *const solid[] = {
    "", "....#####", "....#####", "....#####", "", 0
};
static const char *const diagonal[] = {
    "", "....#", "...#.#", "..#...#", "...#.#", "....#", "", 0
};
static const char *const edges[] = {
    "################################################",
    "#..............................................#",
    "#...###........................................#",
    "################################################",
    "", "...............................................#", "#", 0
};

static void shape(const char *name, const char *const *lines)
{
    /* v, h; the last four are on set pixels at the edges of "edges". */
    static const Point seeds[] = { { 0, 0 }, { 2, 3 }, { 4, 5 }, { 1, 1 }, { 0, 5 }, { 1, 0 }, { 5, 47 }, { 6, 0 } };
    int i;
    draw(lines);
    start("source %s", name);
    bytes(source, sizeof source);
    end();
    memset(result, 0xA5, sizeof result);
    start("CalcMask %s", name);
    CalcMask((Ptr)source, (Ptr)result, rowBytes, rowBytes, rows, words);
    bytes(result, sizeof result);
    end();
    for (i = 0; i < 8; i++) {
        memset(result, 0xA5, sizeof result);
        start("SeedFill %s seed h%d v%d", name, seeds[i].h, seeds[i].v);
        SeedFill((Ptr)source, (Ptr)result, rowBytes, rowBytes, rows, words, seeds[i].h, seeds[i].v);
        bytes(result, sizeof result);
        end();
    }
    memset(result, 0xA5, sizeof result);
    start("CalcMask %s narrow", name);
    CalcMask((Ptr)source, (Ptr)result, rowBytes, rowBytes, 6, 1);
    bytes(result, sizeof result);
    end();
}

static BitMap bitmap(unsigned char *base)
{
    BitMap map;
    map.baseAddr = (Ptr)base;
    map.rowBytes = rowBytes;
    map.bounds = rect(0, 0, rows, words * 16);
    return map;
}

static void colorFills(const char *name, const char *const *lines)
{
    BitMap from, to;
    Rect all = rect(0, 0, rows, words * 16), inner = rect(1, 1, 9, 17), moved = rect(2, 3, 10, 19);
    RGBColor black = { 0, 0, 0 }, white = { 0xFFFF, 0xFFFF, 0xFFFF };
    draw(lines);
    from = bitmap(source);
    to = bitmap(result);

    memset(result, 0xA5, sizeof result);
    start("SeedCFill %s all seed h0 v0", name);
    SeedCFill(&from, &to, &all, &all, 0, 0, 0, 0);
    add(" err %d", QDError());
    bytes(result, sizeof result);
    end();

    memset(result, 0xA5, sizeof result);
    start("SeedCFill %s inner to moved seed h3 v2", name);
    SeedCFill(&from, &to, &inner, &moved, 3, 2, 0, 0);
    add(" err %d", QDError());
    bytes(result, sizeof result);
    end();

    memset(result, 0xA5, sizeof result);
    start("CalcCMask %s black", name);
    CalcCMask(&from, &to, &all, &all, &black, 0, 0);
    add(" err %d", QDError());
    bytes(result, sizeof result);
    end();

    memset(result, 0xA5, sizeof result);
    start("CalcCMask %s white inner to moved", name);
    CalcCMask(&from, &to, &inner, &moved, &white, 0, 0);
    add(" err %d", QDError());
    bytes(result, sizeof result);
    end();
}

static void deep(short depth, short maskDepth, short mode)
{
    GWorldPtr src, mask, dst, old;
    GDHandle device;
    Rect bounds = rect(0, 0, 4, 8), part = rect(0, 0, 2, 4);
    RGBColor red = { 0xFFFF, 0, 0 }, blue = { 0, 0, 0xFFFF }, gray = { 0x8000, 0x8000, 0x8000 };
    RGBColor c;
    int v, h;
    GetGWorld(&old, &device);
    start("CopyDeepMask depth %d mask %d mode %d", depth, maskDepth, mode);
    if (NewGWorld(&src, depth, &bounds, 0, 0, 0) || NewGWorld(&mask, maskDepth, &bounds, 0, 0, 0)
        || NewGWorld(&dst, depth, &bounds, 0, 0, 0)) {
        add(" no worlds");
        end();
        return;
    }
    LockPixels(GetGWorldPixMap(src));
    LockPixels(GetGWorldPixMap(mask));
    LockPixels(GetGWorldPixMap(dst));
    SetGWorld(src, 0);
    EraseRect(&bounds);
    RGBForeColor(&red);
    PaintRect(&bounds);
    SetGWorld(mask, 0);
    EraseRect(&bounds);
    {
        Rect left = rect(0, 0, 4, 2), middle = rect(0, 2, 4, 4);
        PaintRect(&left);
        RGBForeColor(&gray);
        PaintRect(&middle);
    }
    SetGWorld(dst, 0);
    RGBBackColor(&blue);
    EraseRect(&bounds);
    ForeColor(blackColor);
    BackColor(whiteColor);
    CopyDeepMask(&((GrafPtr)src)->portBits, &((GrafPtr)mask)->portBits, &((GrafPtr)dst)->portBits,
                 &bounds, &bounds, &bounds, mode, 0);
    add(" err %d", QDError());
    for (v = 0; v < 2; v++)
        for (h = 0; h < 8; h++) {
            GetCPixel(h, v * 2, &c);
            add(" %04X%04X%04X", c.red, c.green, c.blue);
        }
    end();
    (void)part;
    SetGWorld(old, device);
    DisposeGWorld(src);
    DisposeGWorld(mask);
    DisposeGWorld(dst);
}

int main(void)
{
    GrafPort port;
    if (!begin("\pMask.txt"))
        return 1;
    OpenPort(&port);

    start("GetMaskTable");
    {
        short *table = GetMaskTable();
        if (table)
            bytes(table, 128);
        else
            add(" nil");
    }
    end();

    shape("ring", ring);
    shape("cup", cup);
    shape("solid", solid);
    shape("diagonal", diagonal);
    shape("edges", edges);
    colorFills("ring", ring);
    colorFills("cup", cup);

    deep(8, 1, srcCopy);
    deep(8, 8, srcCopy);
    deep(32, 8, srcCopy);
    deep(32, 32, srcCopy);
    deep(32, 1, srcOr);
    deep(32, 8, blend);

    finish();
    return 0;
}
