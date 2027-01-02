# libQuickDraw

QuickDraw's C API over Graphite2D, as a shared library: a program written for the
classic Macintosh's `Quickdraw.h` compiles against these headers and links
`-lQuickDraw`. It is source compatibility, not binary compatibility: pointers are
the host's width and structures are naturally aligned, so nothing built for
68k or PowerPC loads it. On 32-bit hosts other than Apple's the records are
two-byte aligned instead, as Carbon's 32-bit records were, so a 32-bit Mac
program's records have the layout the library reads.

| Where | What |
| --- | --- |
| `Sources/CQuickDraw/include` | `Quickdraw.h` and `QuickDrawTypes.h`, generated from Retro68's MIT-licensed [Multiversal Interfaces](https://github.com/autc04/multiversal) (`LICENSE.multiversal`), not from Apple's headers |
| `Sources/CQuickDraw/include/QuickdrawCarbon.h` | what Carbon added, written by hand from Apple's documentation; `Quickdraw.h` includes it |
| `Sources/CQuickDraw/include/QuickdrawFonts.h` | the Font Manager's records and functions, written the same way; `QuickdrawCarbon.h` includes it |
| `Sources/CQuickDraw/include/QuickdrawLowMemory.h` | the low-memory accessors and the cursors registered by name; `QuickdrawCarbon.h` includes it |
| `Sources/CQuickDraw` | the generated stubs and export lists |
| `Sources/GraphiteQuickDrawABI` | the functions written in Swift, one `@c @implementation` each |
| `cmake/modules/GraphiteQuickDrawLibrary.cmake` | the library to install |

## Building

It is part of Graphite's CMake build (`GRAPHITE_BUILD_QUICKDRAW`, on by
default), and links Graphite's modules as that build makes them. To build it
alone, without the modules it doesn't use:

```sh
cmake -B build -G Ninja -DGRAPHITE_FREETYPE=OFF && cmake --build build --target QuickDraw
sh Tools/quickdraw-abi/check-exports.sh build/lib/libQuickDraw.dylib   # or .so
cmake --build build && cmake --install build --prefix <prefix>   # installs all of Graphite
cc -I<prefix>/include/QuickDraw Tools/quickdraw-abi/conformance/pure.c -L<prefix>/lib -lQuickDraw
cc -I<prefix>/include/QuickDraw Tools/quickdraw-abi/conformance/drawing.c -L<prefix>/lib -lQuickDraw
cc -I<prefix>/include/QuickDraw Tools/quickdraw-abi/conformance/carbon.c -L<prefix>/lib -lQuickDraw
```

On Linux, the Files library that Graphite2D links needs swift-system installed
as the module `System`.

`swift build --product QuickDraw` builds the same code for development, without
the soname or the export list.

## Adding a function

Write it in `Sources/GraphiteQuickDrawABI`, add its name to `implemented.txt`,
and run `python3 Tools/quickdraw-abi/generate-abi.py`, which drops its stub. `Quickdraw.h` and `QuickDrawTypes.h` change only through
`generate-headers.py <multiversal>`; a function Multiversal doesn't have is
declared in `QuickdrawCarbon.h`.

## What is implemented

`implemented.txt` lists it:

- points, rectangles, and the region calls that need no port, and `QDError`;
- `InitGraf` and black and white ports: `OpenPort`, `InitPort`, `ClosePort`,
  `SetPort`, `GetPort`, `SetPortBits`, `PortSize`, `MovePortTo`, `SetOrigin`,
  the clip calls, `LocalToGlobal`, `GlobalToLocal`, `GetPixel`, `ScrollRect`
  and `BitMapToRegion`;
- the pen, `LineTo` and `Line`, `ForeColor`, `BackColor`, `BackPat`, and the
  port's text settings;
- `DrawChar`, `DrawString`, `DrawText`, `CharWidth`, `StringWidth`,
  `TextWidth`, `MeasureText`, `GetFontInfo` and `CharExtra`;
- frame, paint, erase, invert and fill of rectangles, ovals, round rectangles,
  arcs, regions and polygons;
- `OpenRgn` and `CloseRgn`, `OpenPoly`, `ClosePoly`, `KillPoly` and
  `OffsetPoly`, and `MapPt`, `ScalePt`, `MapRect`, `MapRgn` and `MapPoly`;
- `CopyBits` and `CopyMask`, between bitmaps and pixel maps of any depth;
- graphics worlds: `NewGWorld`, `UpdateGWorld`, `DisposeGWorld`, `GetGWorld`,
  `SetGWorld`, `GetGWorldDevice`, `GetGWorldPixMap`, `LockPixels`,
  `UnlockPixels`, `GetPixBaseAddr`, `GetPixelsState`, `SetPixelsState`,
  `AllowPurgePixels`, `NoPurgePixels`, `PixMap32Bit`, `QDDone` and
  `OffscreenVersion`;
- `GetMainDevice`, `GetDeviceList`, `GetNextDevice`, `GetGDevice` and
  `SetGDevice`;
- `RGBForeColor`, `RGBBackColor`, `GetForeColor`, `GetBackColor`, `GetCPixel`
  and `SetCPixel`;
- color ports of the program's own (`OpenCPort`), pixel maps and pixel
  patterns, the `FillC` calls, `OpColor` and `HiliteColor`;
- color tables and the Color Manager, and the other graphics device calls;
- `SeedFill`, `CalcMask`, `SeedCFill`, `CalcCMask`, `CopyDeepMask`,
  `GetMaskTable` and the cursor calls;
- the bottleneck procedures: `SetStdProcs`, `SetStdCProcs` and the `Std` calls,
  which a program's `grafProcs` are called in place of;
- pictures: `OpenPicture`, `OpenCPicture`, `ClosePicture`, `PicComment`,
  `DrawPicture`, `KillPicture`, and the Picture Utilities (`GetPictInfo` and the
  rest);
- palettes;
- `Random`, `StuffHex`, `PtToAngle`, `Fix2SmallFract`, `SmallFract2Fix` and the
  conversions between RGB and CMY, HSL and HSV;
- the accessors `GetPortBounds`, `GetPortVisibleRegion`, `GetPortTextFont`,
  `GetPortTextSize`, `GetPortTextFace`, `GetPortBitMapForCopyBits`,
  `GetRegionBounds` and `GetQDGlobalsScreenBits`, and the rest of Carbon's, for
  a port's fields, its recordings and QuickDraw's globals;
- `CreateNewPort`, `DisposePort`, `QDSwapPort` and `NewGWorldFromPtr`, whose
  pixels stay the program's;
- `QDLocalToGlobalPoint` and the like for rectangles and regions, `DeltaPoint`,
  `SlopeFromAngle`, `AngleFromSlope` and the pattern origin;
- `QDRegionToRects`, and `QDSaveRegionBits` and `QDRestoreRegionBits`;
- a line of text: `PixelToChar`, `CharToPixel`, `MeasureJustified`,
  `DrawJustified`, `PortionLine`, `VisibleLength`, `HiliteText`,
  `GetFormatOrder`, `StyledLineBreak`, `TruncString`, `TruncText` and
  `QDTextBounds`;
- the Font Manager: `GetFNum`, `GetFontName`, `RealFont`, `FMSwapFont`,
  `FontMetrics`, `FetchFontInfo` and the older calls, and the `FM…` calls that
  go through the machine's fonts and their families and read an 'sfnt' font's
  tables. Font 0 is Graphite's built-in system font; the others are the
  TrueType files `FontFinder` finds, with or without FreeType;
- QuickDraw's `LM…` low-memory accessors. Clearing `HiliteMode`'s bit makes the
  next drawing that would invert exchange the background and highlight colors;
- cursors registered by name, from pixel maps of any depth. There is no display,
  so they are kept and not shown, and the names of the system's cursors are the
  library's own. The cursor component calls answer unimpErr, as Apple documents
  that Mac OS X doesn't have them;
- `GetPortCustomXFerProc` and `SetPortCustomXFerProc`, which keep a procedure
  that drawing doesn't call yet;
- `PackBits` and `UnpackBits`;
- `New…UPP`, `Dispose…UPP` and `Invoke…UPP` for QuickDraw's routine types: a
  UPP is the routine's own address.

Every function in `symbols.txt` is written, so there are no stubs. Some can do
nothing useful here and report that instead: there is no Resource Manager, so
`GetCCursor`, `GetPixPat`, `GetNewPalette`, `GetPicture`, `GetPattern`,
`GetCursor` and a `GetCTable` of an unknown ID give NULL; there is no display, so the cursor, `ActivatePalette` and `GetColor`
change nothing on screen. Drawing goes straight to a port's pixels, so
`QDIsPortBuffered` is false and the dirty region is always empty. The text flags
and antialiasing are kept and given back, and change nothing.

## What is left out

- Core Graphics (`QDBeginCGContext`, `CreateCGContextForPort`, `QDPict…`),
  and ColorSync's profiles: its calls that draw through QuickDraw have the
  system's alone;
- `RgnToHandle`, `HandleToRgn`, `ATSUCopyToHandle` and `ATSUPasteFromHandle`,
  as there are no Memory Manager handles (`GraphiteATSUCopyStyleData` and
  `GraphiteATSUPasteStyleData` have what the last two put in one);
- `FNSProfileCreate`, `FNSProfileOpen` and the two that take an `FSRef`, as
  there is no File Manager (`GraphiteFNSProfileMake` makes a profile of what
  a file holds, and writes it through a routine);
- `StandardGlyphs`;
- `FMActivateFonts`, `FMDeactivateFonts`, `FMGetFontContainer` and
  `FMGetFontContainerFromFontFamilyInstance`, which take the File Manager's
  records (`GraphiteFontsActivate`, `GraphiteFontsDeactivate` and
  `GraphiteFontFilePath` do their work with paths), and
  `FMFontGetCGFontRefFromFontFamilyInstance`.

## What was compared with a Macintosh

The behaviour is Graphite's engine's. The port, pen and text-setting calls
replay what Mac OS 9.2.2 left in a GrafPort
(`ReferenceTests/Retro68/GrafPortCapture.c`). The pixels of filling, lines,
shapes, pen modes, `ScrollRect` and `BitMapToRegion` are compared with Mac OS
9.2.2's (`ReferenceTests/Retro68/QuickDrawDrawingCapture.c`); some ovals,
round rectangles and filled arcs still differ by single pixels at their edges.
Polygons, region recording and mapping are compared too
(`ReferenceTests/Retro68/PolygonCapture.c`); only mapping into an inverted
rectangle differs. So are `CopyBits` and `CopyMask`
(`ReferenceTests/Retro68/CopyBitsCapture.c`); only a source rectangle outside
its bitmap differs, which Graphite doesn't read. Text is compared in a bitmap
font of the probe's own (`ReferenceTests/Retro68/TextCapture.c`); a few pixels
differ in bold condensed text and at 9 points. Graphics worlds are compared
too (`ReferenceTests/Retro68/GWorldCapture.c`); what differs is listed below.
The Font Manager's errors, and what it answers for a font or a family it doesn't
have, are Mac OS X 10.5.8's
(`ReferenceTests/Carbon/FontManager-macos-10.5.8-ppc.txt`). `Random`,
`StuffHex`, `PtToAngle` and the color conversions give what Mac OS
9.2.2 gave on every captured line
(`ReferenceTests/Retro68/UtilitiesCapture.c`).

What Carbon added is compared with Mac OS X 10.5.8's, through
`ReferenceTests/Carbon/QuickDrawAccessorsCapture.c` built against Carbon and
against this library. Besides the font's widths, what differs is deliberate:
`NewGWorldFromPtr` refuses a world without pixels or with rows too short for it,
`QDRestoreRegionBits` restores an offscreen port's pixels, and a text size of
zero is Mac OS 9's 12 points.

The programs below were also built against this library and their output
compared with Mac OS 9.2.2's. What differed:

- `MaskCapture.c`: `SeedCFill` of an open shape seeded inside it, and
  `CopyDeepMask` in `srcOr` with a colored source, which does what `CopyBits`
  here does;
- `ColorManagerCapture.c`: handle sizes, seeds, the inverse table's contents,
  and what follows from the screen being 1 bit deep here and 32 on the Mac;
- `PictureRecordCapture.c`: only what follows from the font's widths, in text's
  positions and in the metrics the measuring procedure reports;
- `PictInfoCapture.c`: nothing but the host's byte order and alignment.

## Text and fonts

There is no Font Manager in this library, so a program written in C has no way
to add a font: every `TextFont` draws in the built-in 12 point system font, from
Pomme, stretched to other sizes. It has printable ASCII only and its glyphs are
not Chicago's, so widths and pixels differ from a Macintosh's. With Graphite's
`FreeType` option on, the library also links FreeType, though it doesn't use it
yet.

## The screen

There is no display. `qd.screenBits`, and so a new port, is 640 by 480 pixels of
memory, 1 bit deep. A program that wants its pixels reads them there, or points
the port at its own bitmap with `SetPortBits`. Its device is the only one.

## Graphics worlds

A world is a color port with pixels of 1, 2, 4, 8, 16 or 32 bits, big-endian on
every host. It differs from a Macintosh's in that:

- depth 0 means the screen's, which is 1 bit here;
- its pixels never move and are never purged: baseAddr is always a pointer, not
  a handle, and `LockPixels` only sets the state;
- `UpdateGWorld` keeps the world and its pixel map where they are. Without
  `clipPix` or `stretchPix` it keeps the pixels there were, and `stretchPix`
  does not mix colors as a Macintosh did;
- disposing of the world that is the current port leaves no current port, so
  drawing does nothing until one is set.

`CharExtra` needs a color port, as a `GrafPort` has no field for it. It widens
every character but a space, in proportion to `TextSize`, and is rounded to
1/4096 of a point.

## Structures and ownership

The program reads QuickDraw's structures, so their layout is part of the API.

- `Point` and `Rect` are plain values. On Apple's platforms they are
  `<MacTypes.h>`'s.
- `PolyHandle`: `OpenPoly` allocates it and only `KillPoly` frees it, on the
  same terms as a `RgnHandle`.
- `RgnHandle`: `NewRgn` allocates it and only `DisposeRgn` frees it; it is not a
  Memory Manager handle, so `GetHandleSize`, `DisposeHandle` and `free` don't
  apply. The handle never moves; the block it points to does whenever a region
  call writes it. `rgnSize`, `rgnBBox` and the data after them are in the host's
  byte order.
- A NULL pointer or handle is ignored (a region call sets `paramErr`), where a
  Macintosh would have faulted.
- `QDError` and the library as a whole are for one thread at a time.

- `GrafPort` is the program's own record, in the host's layout: a program may
  write its fields. The library keeps nothing about a port outside it but what
  `OpenRgn` and `OpenPoly` are recording, until they are closed, and its
  pattern origin and text flags, until the port is initialized or closed;
  `rgnSave` and `polySave` are only marked.
  `OpenPort` makes `visRgn` and `clipRgn`; `ClosePort` frees them and sets them
  to NULL, so drawing in a closed port that is still current does nothing.
- `InitGraf` takes the address of a `QDGlobals`' `thePort` and fills in the
  fields before it.
- A line, shape or `GetPixel` needs `rowBytes` long enough for the bounds.

- A world's port, pixel map, color table and device are the library's, and
  `DisposeGWorld` frees them (not a device the program gave with
  `noNewDevice`). Their handles are not Memory Manager handles. The program
  reads them; change a world's colors and bounds with calls.
- Color ports are the ones `NewGWorld` and `OpenCPort` make. `SetPort` takes
  one, cast to `GrafPtr`, and `CopyBits` takes `&((GrafPtr)world)->portBits`.
- On 64-bit hosts `CGrafPort`'s fields are in another order than a Macintosh's,
  so that `portVersion` and `portPixMap` stay where `portBits` tells a color
  port from a `GrafPort`. `portRect`, `visRgn` and `clipRgn` are at the same
  offsets in both records; `pnLoc`, `txFont` and the later fields are not, so
  read those through the right type.

## Pictures

- `picSize` and `picFrame` are in the host's byte order, as a program reads
  them; the opcodes after them are a picture's own bytes, big-endian. A program
  that reads a PICT file into a handle on a little-endian host swaps those ten
  bytes before `DrawPicture`.
- A `PicHandle` the library made is freed by `KillPicture` only.
- A picture records a pixel pattern as its bit pattern, and does not record
  `CopyMask` or `CopyDeepMask`.
- QuickTime-compressed images in a picture are not drawn.
- Picking colors for the Picture Utilities keeps the most used ones, whatever
  method is asked for.
