/*
 * The calls that need no port, from C, against the installed library:
 *
 *   cc -I<prefix>/include/QuickDraw pure.c -L<prefix>/lib -lQuickDraw
 *
 * It prints nothing but a count when every check holds.
 */
#include <stdio.h>

#include <Quickdraw.h>

static int failures, checks;

#define CHECK(condition)                                            \
    do {                                                            \
        checks++;                                                   \
        if (!(condition)) {                                         \
            failures++;                                             \
            printf("%s:%d: %s\n", __FILE__, __LINE__, #condition);  \
        }                                                           \
    } while (0)

static int same(const Rect *r, int top, int left, int bottom, int right)
{
    return r->top == top && r->left == left && r->bottom == bottom && r->right == right;
}

int main(void)
{
    Rect a, b, c;
    Point p, q;
    RgnHandle one, two, three;

    SetPt(&p, 3, 4);
    SetPt(&q, 10, 20);
    CHECK(p.h == 3 && p.v == 4);
    AddPt(p, &q);
    CHECK(q.h == 13 && q.v == 24);
    SubPt(p, &q);
    CHECK(q.h == 10 && q.v == 20);
    CHECK(!EqualPt(p, q) && EqualPt(p, p));

    SetRect(&a, 0, 0, 10, 10);
    SetRect(&b, 5, 5, 20, 20);
    CHECK(SectRect(&a, &b, &c) && same(&c, 5, 5, 10, 10));
    UnionRect(&a, &b, &c);
    CHECK(same(&c, 0, 0, 20, 20));
    OffsetRect(&c, 1, 2);
    CHECK(same(&c, 2, 1, 22, 21));
    InsetRect(&c, 3, 4);
    CHECK(same(&c, 6, 4, 18, 18));
    p.h = 0, p.v = 0;
    CHECK(PtInRect(p, &a) && !PtInRect(p, &b));
    Pt2Rect(q, p, &c);
    CHECK(same(&c, 0, 0, 20, 10));
    SetRect(&c, 5, 5, 5, 9);
    CHECK(EmptyRect(&c) && !EmptyRect(&a) && EqualRect(&a, &a));

    one = NewRgn();
    two = NewRgn();
    three = NewRgn();
    CHECK(one && EmptyRgn(one) && (**one).rgnSize == 10);
    RectRgn(one, &a);
    CHECK((**one).rgnSize == 10 && same(&(**one).rgnBBox, 0, 0, 10, 10));
    SetRectRgn(two, 5, 5, 20, 20);
    UnionRgn(one, two, three);
    CHECK(QDError() == noErr);
    /* Not a rectangle: more than the header, which the program reads in its own byte order. */
    CHECK((**three).rgnSize > 10 && same(&(**three).rgnBBox, 0, 0, 20, 20));
    p.h = 1, p.v = 1;
    CHECK(PtInRgn(p, three));
    p.h = 15, p.v = 1;
    CHECK(!PtInRgn(p, three));
    SectRgn(one, two, three);
    CHECK(same(&(**three).rgnBBox, 5, 5, 10, 10));
    DiffRgn(one, two, one); /* into one of its own inputs */
    p.h = 7, p.v = 7;
    CHECK(!PtInRgn(p, one));
    XorRgn(one, two, three);
    SetRect(&c, 0, 0, 2, 2);
    CHECK(RectInRgn(&c, three));
    CopyRgn(three, two);
    CHECK(EqualRgn(three, two));
    OffsetRgn(two, 100, 0);
    CHECK(!EqualRgn(three, two));
    SetEmptyRgn(two);
    CHECK(EmptyRgn(two));
    SetRectRgn(two, 0, 0, 10, 10);
    InsetRgn(two, 2, 2);
    CHECK(same(&(**two).rgnBBox, 2, 2, 8, 8));
    CHECK(PtInRgn(p, NULL) == 0 && QDError() == paramErr);
    DisposeRgn(one);
    DisposeRgn(two);
    DisposeRgn(three);

    /* Every function the headers declare is written, so none says it isn't. */
    InitCursor();
    CHECK(QDError() == noErr);

    printf("%d checks, %d failed\n", checks, failures);
    return failures != 0;
}
