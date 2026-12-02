#include <stdio.h>
#include <stdlib.h>

#include "CQuickDrawInternal.h"

/* One for the process, as the Toolbox's QDErr was; QuickDraw is not called from two threads at once. */
static int16_t last_error;

int16_t cquickdraw_error(void)
{
    return last_error;
}

void cquickdraw_set_error(int16_t error)
{
    last_error = error;
}

void cquickdraw_unimplemented(const char *function)
{
    last_error = -4; /* unimpErr */
    if (getenv("QUICKDRAW_TRACE_UNIMPLEMENTED"))
        fprintf(stderr, "libQuickDraw: %s is not implemented\n", function);
}
