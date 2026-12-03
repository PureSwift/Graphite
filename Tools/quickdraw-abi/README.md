# libQuickDraw

QuickDraw's C API over Graphite2D, as a shared library: a program written for the
classic Macintosh's `Quickdraw.h` compiles against these headers and links
`-lQuickDraw`. It is source compatibility, not binary compatibility: pointers are
the host's width and structures are naturally aligned, so nothing built for
68k or PowerPC loads it.

| Where | What |
| --- | --- |
| `Sources/CQuickDraw/include` | `Quickdraw.h` and `QuickDrawTypes.h`, generated from Retro68's MIT-licensed [Multiversal Interfaces](https://github.com/autc04/multiversal) (`LICENSE.multiversal`), not from Apple's headers |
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
```

`swift build --product QuickDraw` builds the same code for development, without
the soname or the export list.

## Adding a function

Write it in `Sources/GraphiteQuickDrawABI`, add its name to `implemented.txt`,
and run `python3 Tools/quickdraw-abi/generate-abi.py`, which drops its stub. The
headers change only through `generate-headers.py <multiversal>`.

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
- `CopyBits` and `CopyMask` between black and white bitmaps.

Every other function in `symbols.txt` is exported as a stub that sets `unimpErr`
(-4), which `QDError` returns, and gives zero; set
`QUICKDRAW_TRACE_UNIMPLEMENTED` to have each one name itself. Color ports,
GWorlds, `CopyDeepMask` and pictures are stubs.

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
differ in bold condensed text and at 9 points.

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
the port at its own bitmap with `SetPortBits`.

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
  `OpenRgn` and `OpenPoly` are recording, until they are closed or the port is
  initialized or closed; `rgnSave` and `polySave` are only marked.
  `OpenPort` makes `visRgn` and `clipRgn`; `ClosePort` frees them and sets them
  to NULL, so drawing in a closed port that is still current does nothing.
- `InitGraf` takes the address of a `QDGlobals`' `thePort` and fills in the
  fields before it.
- A line, shape or `GetPixel` needs `portBits.rowBytes` long enough for the
  bounds; a port whose `rowBytes` has its high bits set (a color port) draws
  nothing.

`CGrafPort`, `PixMap` and the other structures a program reaches into come with
the calls that use them.
