/*
 * The ColorSync calls that draw through QuickDraw, written by hand from
 * Apple's documentation. QuickdrawCarbon.h includes it. The types are
 * ColorSync's own, named by their tags alone, so that its header can follow.
 */
#ifndef QUICKDRAWCOLORSYNC_H
#define QUICKDRAWCOLORSYNC_H

#include "Quickdraw.h"

#ifdef __cplusplus
extern "C" {
#endif

struct OpaqueCMProfileRef;
struct OpaqueCMMatchRef;
struct OpaqueCMWorldRef;

/* Picture comments that turn matching on and off. */
enum { kQDEnableMatchingComment = 222, kQDDisableMatchingComment = 223 };

extern void CMEnableMatchingComment(Boolean enableIt);
extern OSStatus NCMBeginMatching(struct OpaqueCMProfileRef *src, struct OpaqueCMProfileRef *dst, struct OpaqueCMMatchRef **myRef);
extern void CMEndMatching(struct OpaqueCMMatchRef *myRef);
extern void NCMDrawMatchedPicture(PicHandle myPicture, struct OpaqueCMProfileRef *dst, Rect *myRect);
extern OSStatus NCMUseProfileComment(struct OpaqueCMProfileRef *prof, UInt32 flags);
extern OSStatus CWMatchPixMap(struct OpaqueCMWorldRef *cw, PixMap *myPixMap, void *progressProc, void *refCon);
extern OSStatus CWCheckPixMap(struct OpaqueCMWorldRef *cw, PixMap *myPixMap, void *progressProc, void *refCon, BitMap *resultBitMap);

#ifdef __cplusplus
}
#endif

#endif
