/* What libQuickDraw's own C and Swift share. Not installed. */
#ifndef GRAPHITE_CQUICKDRAW_INTERNAL_H
#define GRAPHITE_CQUICKDRAW_INTERNAL_H

#include <stdint.h>

/* The result QDError gives: noErr, or why the last call that reports one failed. */
int16_t cquickdraw_error(void);
void cquickdraw_set_error(int16_t error);

/* What a function not yet in Swift does: sets unimpErr (-4), and names itself
 * on standard error if QUICKDRAW_TRACE_UNIMPLEMENTED is set. */
void cquickdraw_unimplemented(const char *function);

#endif
