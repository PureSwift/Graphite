# CarbonCore reference capture

`EqualString-macos-10.5.8-ppc.bin` was captured on a PowerPC iBook G4 running
Mac OS X 10.5.8 (build 9L31a), using the system's 32-bit Python 2.5.1 and
CarbonCore's `EqualString` through ctypes. It contains the `GEQ1` matrix
described in the [Retro68 reference workflow](../Retro68/README.md). It is an
OS X Carbon reference, not a capture from Classic Mac OS 9; the Mac OS 9.2.2
capture in `../Retro68` is byte-identical to it.

SHA-256: `81cfed0c4bc3deb1d4bc2d02f82ef9ecb32e781fefa42344c73b1dcc4af91559`

To reproduce on a 32-bit-capable PowerPC Mac, run
`/usr/bin/python EqualStringCapture.py > EqualString.bin`. Record the OS build,
architecture, and Python version with any new capture. The Graphite test
`TextUtilitiesTests/capturedCarbonResults()` uses the checked-in capture by
default. Set `GRAPHITE_EQUALSTRING_CAPTURE` to compare another capture.

`EqualStringLengths.py` captures the multi-byte and length cases checked by
`TextUtilitiesTests/carbonLengthReference()`; its output is ordered by the
cases in that script and the same four sensitivity modes.

`CodeFragmentsCapture.py` probes the Code Fragment Manager using `CarbonLib`.
On the same Mac OS X 10.5.8 iBook, opening a missing library returned -2804;
opening `CarbonLib` and counting its symbols succeeded. Indexed lookup at zero
and one succeeded; lookup at the count and at count plus one returned -2802.
`FindSymbol` found `EqualString`, but rejected `equalstring` and a missing name
with -2802. `CloseConnection` returned zero and left its input value nonzero.
These observations apply to this Carbon baseline; they differ from the older
Classic documentation's one-based indexing and must not be generalized without
checking other implementations.

On that same host, `GetSharedLibrary` returned -2804 for `carbonlib` (different
case), and -50 for flags 2 and 99. Flags 1 and 5 succeeded for `CarbonLib`.
Two flag-1 loads returned the same connection value; closing one left the
other usable, and the second close succeeded.

`PEFFragmentsCapture.py` assembles small PEF containers (no compiler needed) and
loads them with `GetMemFragment`, or `GetDiskFragment` when run with `disk`. Its
output on the same Mac OS X 10.5.8 iBook is `PEFFragments-macos-10.5.8-ppc.txt`,
and with `disk` it is `PEFFragmentsDisk-macos-10.5.8-ppc.txt`.
The container must declare two instantiated sections (code and data); with only
one, CFM ignores the transition vectors in the data section, so main, the
initializer and imports silently do nothing. Observed results:

- An initializer returning any nonzero value, including -1, fails the load with
  -2821 (not the initializer's own value). An initializer that traps kills the
  process, so initializers do run. Run `init_trap` by name to see this.
- A strong import of a missing symbol from a present library fails with -2807
  and the error message names the library and symbol. A strong import from a
  missing library fails with -2804. Weak libraries and weak symbols that are
  missing load successfully. A present symbol resolves.
- A bad first tag fails with -2806. An `m68k` architecture tag in the container
  was not rejected by `GetMemFragment`; a real `cfrg` was not involved.
- `GetIndSymbol` returns exports in loader export-table order (hash order), and
  exported symbols report class 2 for a Retro68-built library's functions.
- Loading the same fragment bytes again from a new buffer (or a new file with
  `disk`), under the same or a different name, produces a distinct
  connection. Loading the same buffer again returns the same connection, and
  each load is closed separately (`same_buffer_*`), so memory fragments are
  shared by their container, not their name.
- `GetSharedLibrary` with flag 1 does not find a loaded memory or disk
  fragment by its name; it returns -2804 (`shared_lookup`).
- Real Retro68 output imports `InterfaceLib`, which does not exist on OS X, so
  such libraries fail with -2804 here. The Retro68 `MakePEF` writes no
  initializer or terminator, only exports and a main entry.

`CodeFragmentsLifetimeCapture.py` (output in
`CodeFragmentsLifetime-macos-10.5.8-ppc.txt`) probes load flags and private
copies of `CarbonLib` on the same host:

- `GetSharedLibrary` succeeds only for flags 1 and 5. Flags 0, 2, 3, 4 and 6
  through 8 return -50.
- A flag-5 load returns a connection distinct from the shared one and from
  other private copies. Each closes independently, in any order.
- A flag-1 load after a private copy returns the most recently loaded
  connection for that name, including the private copy: loading 1, 5, 1 yields
  connections c0, c1, c1, and 1, 5, 5, 1 yields c0, c1, c2, c2. Repeated flag-1
  loads with no private copy in between return the same connection. A private
  copy loaded before any shared connection is not returned: 5, 1, 1 yields c0,
  c1, c1. A flag-1 load that returns a private copy is an owning reference, so
  that connection closes once per load.
- Passing a closed connection to `CountSymbols` kills the process, so stale
  connection handling cannot be observed as a result code. A null connection
  returns -50; a garbage value kills the process. Run `stale` or `garbage` by
  name to see this.
- After the shared connection a private copy was made under closes, a flag-1
  load succeeds but does not return the still-open copy (`original_closed_*`).

Graphite's `CodeFragmentRegistry` replays the captured load sequences in its
tests. Where the reference system crashes, Graphite returns a result code
instead: a closed or unknown connection fails with -2801 (`cfragNoConnectionErr`),
as Graphite cannot kill the guest process at that point and a result code is
safer for the host.

## Memory, resources, aliases, folders, the scrap and collections

`Managers-macos-10.5.8-ppc.txt` is what `../Retro68/ManagersCapture.c` printed
on Mac OS X 10.5.8 (build 9L31a, `Power Macintosh`), running in UTM's emulated
PowerPC Mac rather than on the iBook. It was built without `PROBE_CLASSIC` as a
PowerPC Mach-O program against the 10.6 SDK with Xcode 3.2.6's GCC 4.2.1:

    gcc -arch ppc -mmacosx-version-min=10.5 -std=gnu99 -O2 \
        ../Retro68/ManagersCapture.c -framework Carbon -o ManagersCapture

and run from Terminal with no arguments (an argument of the letters `m`, `r`,
`a`, `f`, `s`, `c` runs only those sections). The file is its standard output.
On standard error it said `SetResPurge is not implemented.` and, for each of
the Folder Manager's notification calls, that the "notification functionality
is not available in this release"; those calls return -50.

The same program's answers on Mac OS 9.2.2 are
`../Retro68/Managers-macos-9.2.2-ppc.txt`, which has no Folder Manager, Scrap
Manager or resource chain sections. Where the two systems differ:

- `ReallocateHandle` on a locked handle succeeds here, and fails with -112 on
  Mac OS 9. `EmptyHandle` on one fails with -112 on both.
- `HPurge` leaves the handle's state 0 here; Mac OS 9 sets 0x40.
- An alias's zone name is empty here and "*" on Mac OS 9.
- `UpdateAlias` reports a change here whether or not the target moved; Mac OS
  9 reports none for the same target, or after `ResolveAlias` has already
  brought the alias up to date.
- `GetCollectionItem` with a size of 0 passed in copies the whole item here,
  and nothing on Mac OS 9.
- The pad byte after an odd-sized item of a flattened collection is 0 here.

Otherwise the shared sections agree, the Resource Manager's included: the
file's attributes after `AddResource` are 0x60, reads and writes past a
resource's end report no error, and `GetResourceSizeOnDisk` still answers the
old size after `SetResourceSize` and `UpdateResFile`.

The resource chain, which only this system has:

- `DetachResourceFile` leaves the file open and out of the chain:
  `FSpResourceFileAlreadyOpen` still finds it and says it isn't in the chain,
  `GetResource` no longer searches it, `UseResFile` on it fails with -193, and
  detaching it again fails with -193. Detaching the current file makes the one
  below it current.
- `InsertResourceFile` above all maps puts it at the top and makes it the
  current file. Inserting a file that is already in the chain reports no
  error. Inserting below the system map leaves the current file alone.
- `FSpOpenOrphanResFile` opens a second copy of a file that is already open,
  outside the chain and without making it current: `UseResFile` on it fails
  with -193 until it is inserted.

The Folder Manager:

- `IdentifyFolder` names the preferences folder 'pref', and the volume's root
  'dtop'.
- `GetFolderDescriptor`, given a cleared record of the structure's size, fails
  with -50 for every type, one just added included. `AddFolderDescriptor` again for the same type fails with -4271;
  `RemoveFolderDescriptor` succeeds for a type that isn't there.
- `AddFolderRouting` again for the same route fails with -4274, and
  `FindFolderRouting` for a route that was removed with -4275.
- `DetermineIfPathIsEnclosedByFolder` fails with -43 for a path that doesn't
  exist.

The Scrap Manager: a flavor can be put once (-4989 again), unknown flags fail
with -4997, a flavor that isn't there with -102, and a stale reference with
-4990. A promised flavor's data is asked of the keeper procedure when it is
read or when `CallInScrapPromises` is called. A named scrap is separate from
the clipboard, which is the same scrap each time it is asked for until it is
cleared.

## The Font Manager

`FontManager-macos-10.5.8-ppc.txt` is what `../Retro68/FontManagerCapture.c`
printed on the same Mac OS X 10.5.8 in UTM, built the same way:

    gcc -arch ppc -mmacosx-version-min=10.5 -std=gnu99 -O2 \
        ../Retro68/FontManagerCapture.c -framework Carbon -o FontManagerCapture

and run from Terminal with no arguments (`q` runs only the calls QuickDraw
makes of the Font Manager, `c` only Mac OS X's own). The file is its standard
output. Its first section is the one Mac OS 9.2.2 answers too, in
`../Retro68/FontManager-macos-9.2.2-ppc.txt`; the systems differ there only in
their system font (Lucida Grande 13, family 1024, here; Charcoal 12, family
2002, there), in the width table's size (2048 bytes here, 1962 there), in
`FMSwapFont`'s `fontHandle` (none here), in one pixel of the height of Times
24's "A", and in Helvetica bold italic, which is a font of its own here and is
left to QuickDraw to slant there.

- `FMSwapFont` answers with what is left for QuickDraw to make of a style.
  Bold or italic that the family has a font for costs nothing and leaves
  `curStyle` without it; bold that it hasn't (Monaco) is 1 `boldPixels` and 1
  `extra`. Italic never has `italicPixels`. Underline is 1, 1, 1; outline is 1
  `shadowPixels` and shadow 2, together 3, with 2 `extra` for either and 3 for
  both; condense is -2 `extra` and extend 2. `numer` and `denom` come back
  256/256 for a scale of 1/1.
- `OutlineMetrics` measures each box up from the baseline and from the glyph's
  left edge: `top` is the glyph's lowest row (0 for "A", -5 for "g"), `bottom`
  its highest, `left` 0 and `right` its width, whatever the left side bearing.
  `yMax` and `yMin` are the highest `bottom` and lowest `top`.
- `IsOutline` is true, and `FMSwapFont` and `FetchFontInfo` answer, for a
  family number that no font has; `RealFont` is false for one.
- Text is anti-aliased from 12 points up until `SetAntiAliasedTextEnabled`
  says otherwise.
- An iterator ends with -980 (`kFMIterationCompleted`), and goes on answering
  it. A family that is none is -981 (`kFMInvalidFontFamilyErr`), except to
  `FMFontGetCGFontRefFromFontFamilyInstance`, which answers -108. A font that
  is none is -50, not -982.
- `FMGetFontTable` and `FMGetFontTableDirectory` always answer the whole size.
  The directory is copied as far as the buffer goes, with no error; a table is
  copied only if the bytes asked for are all in it, and is -50 otherwise. A
  table the font hasn't is -984 (`kFMFontTableAccessErr`).
- `FMGetFontFromFontFamilyInstance` for Times bold answers another font than
  for Times plain, with an intrinsic style of bold;
  `FMGetFontFamilyInstanceFromFont` gives the family and that style back.
- `FMGetFontFamilyResource` answers a 'FOND' whose family ID is the family's.

## ATSUI

`ATSUI-macos-10.5.8-ppc.txt` is what `ATSUICapture.c` printed on the same Mac
OS X 10.5.8 in UTM, built with

    gcc -arch ppc -mmacosx-version-min=10.5 -std=gnu99 -O2 \
        ATSUICapture.c -framework Carbon -o ATSUICapture

and run from Terminal twice, with `s` (styles) and then `l` (layouts). The
file is its standard output. It lays nothing out: it is what an `ATSUStyle`
and an `ATSUTextLayout` keep and give back.

- A tag that isn't set reads as -8801 (`kATSUNotSetErr`) with its default and
  its size, the size even when the buffer is too small or none. A style's tags
  are 256 to 298 and a layout's 1 to 17 and 32767; any other, a program's own
  included, is -8799. A value of the wrong size is -8798.
- The default size is 13 points, the ascent 13 and the descent 4. The
  RGB-and-alpha color reads as the RGB one, with alpha 1, until it is set
  itself.
- A style compares by what is set: one with a size of 13 set contains a new
  one. Features and variations are no attributes (`ATSUGetAllAttributes`
  doesn't list them) but a style that has them isn't empty. The reference
  constant isn't copied, compared or cleared.
- `ATSUGetFontFeature` takes an index, and features list by type and then
  selector; variations by axis.
- A layout with no text answers -8790 for its runs and its font matching. Its
  runs cover its text; characters with no style set are a run of no style. An
  offset at the text's end is in the last run; one outside is -8792, as is a
  run of no characters or one reaching past the text.
- `ATSUCreateTextLayoutWithTextPtr` with lengths short of the text gives the
  rest to the last style as another run; with lengths past it, answers -8792
  and still hands back a layout; with `kATSUToTextEnd` as a length, starts
  that run one character early.
- `ATSUTextInserted` grows the run at the offset; `ATSUTextDeleted` wants all
  its characters inside the text.
- A line's controls are asked for by any offset in the line. One the line
  hasn't reads as -8801 with the layout's value, and `ATSUGetAllLineControls`
  lists the layout's along with the line's.
- Tabs come back in order of position, and the count is all of them whatever
  the buffer holds.
- `ATSUSetObjFontFallbacks` with a font that is none is -8796.

## ATSUI's measuring

`ATSUI2-macos-10.5.8-ppc.txt` is what `ATSUICapture2.c` printed on the same
Mac, built as `ATSUICapture.c` is and run from Terminal with no argument (its
fonts, glyphs, layouts and flattening). Its text is
"Café au lait\tmon ami, encore une fois.", 39 characters with a
combining accent at 4 and a tab at 13, set in the font `ATSUFindFontFromName`
finds for Helvetica (Helvetica Bold Oblique) at 12 points, and for a second
run from 13 on, Times's (Times Bold Italic) at 18 and bold. Mac Roman names
are written out as UTF-8.

- `ATSUFindFontFromName` by family gives one of its fonts; a name no font has
  is -8796, as is font 0 or one that isn't. Helvetica's FOND is 21, and its
  font (bold, oblique) comes back as style 3. A name code a font hasn't is
  -8905; a tracking setting, variation or instance it hasn't is -8801.
- The accent is a deleted glyph (0xFFFF) where the e is, with no advance; its
  caret is halfway across the e. Each glyph's flags hold the character's size
  in bytes (2), and 0x40000 for white space. Ideal positions are the font's
  advances; carets are at whole pixels.
- `ATSUGetUnjustifiedBounds` measures what the characters advance (the accent
  nothing; the tab a space's width without tab stops), and the most their
  fonts reach up and down, rounded: 9 and 3 for Helvetica at 12, 14 and 4 for
  Times at 18; all 0 for no characters, -8792 past the text.
- A caret runs from the top of the line to its bottom, leaning as the font
  after it leans: 1.912 right at the top and 0.637 left at the bottom for
  Helvetica Bold Oblique's 12°. `ATSUGetGlyphBounds` gives one trapezoid a
  line, from the caret before the characters to the one after;
  `ATSUGetTextHighlight` the whole pixels it covers, and leaves the region as
  it was for no characters.
- By character the cursor moves a character at a time, into the accent too;
  by cluster it skips the accent; by word it stops at the ends of words and
  at each character that isn't of one (a space, a comma, a tab). Past the end
  is -8792, a movement type that isn't one -50.
- `ATSUBreakLine` breaks after spaces or before a tab, where the ink fits the
  width; with none that fits, in the word (-8808), after the characters that
  fit, or at the start if none does. Kept, its break stays through
  `ATSUBatchBreakLines`, whose own breaks the next batch replaces.
  `ATSUSetSoftLineBreak` at the text's start keeps nothing, at its end keeps
  a break, past it is -8792. Setting the text clears the breaks; inserting
  nothing doesn't. A line's positions are from its own start.
- `ATSUFlattenStyleRunsToStream` writes 'ustl' big-endian: the version (2),
  size, 0, where the runs are and where the styles are; the runs; the styles,
  each with its size, its counts and its attributes in order of tag, values
  padded to 4 bytes and the font named by its full name in a 'namd' record.
  A buffer too small is -8903, a format other than 'ustl' -8901, a stream cut
  short -8902. `ATSUCopyToHandle` writes the version (1), size and counts,
  then the attributes unpadded, the font as four bytes of 8, the name's length
  and the name, then two bytes of 0.
- Where this Mac answers otherwise than Graphite does: 10.5 composes the e
  and the accent into one glyph, splits a character for
  `ATSUPositionToOffset` at other points than its halves, and rounds some
  carets from its own hinted advances.

## Icon Utilities and Icon Services

`Icons-macos-10.5.8-ppc.txt` is what `IconsCapture.c` printed on the same Mac
OS X 10.5.8 in UTM, built with Xcode 3.2.6's gcc and the 10.6 SDK as

    gcc -arch ppc -mmacosx-version-min=10.5 -std=gnu99 -O2 \
        IconsCapture.c -framework Carbon -o IconsCapture

and run from Terminal in `/tmp`. Its icons are drawn from rules in the program (a 32 by 32
mask with a notch and an image of its edge and a diagonal, a 16 by 16 one of
lines), so `Graphite2DTests/IconCaptureTests` builds the same ones and replays
every plot pixel for pixel into a white 48 by 48 GWorld.

- A suite takes the 18 types of `ForEachIconDo`'s order (ICN#, icl4, icl8,
  ics#, … h8mk), a member of nil too; any other is -50. A label past 7 is -50.
- The size drawn is the one nearest the rectangle's longer side, the smaller
  on a tie, of those the icon has a 1-bit mask or an 8-bit mask for. Members
  are asked for in order: the 1-bit image and mask, the 8-bit masks (its own,
  then large, huge, small), the 32-bit image, the 8-bit one. A hit test asks
  for the masks only.
- The icon is stretched over the rectangle; aligned, its mask's bounds are
  then moved within it, centered halves rounding down. Enlarging takes the
  source pixel under each pixel's center; shrinking, every source pixel whose
  center falls in it, black winning, so one-pixel lines survive. Regions and
  hit tests take the alignment too.
- Transforms are worked in 16 bits a channel. A label multiplies by its tint
  and turns white halfway to it; disabled is halfway to white (a 1-bit icon's
  black is 0x8080); selected halves the brightest channel and quarters the
  others. Offline and open dither black at every fourth pixel, rows
  alternating by two, from the rectangle's corner; open fills the mask with
  ccccff and outlines it in black, and drops the label.
- An 8-bit mask's alpha blends as `(c * a + b * (256 - a)) >> 8`.
- `PlotIconHandle` masks an 'ICON' with all it encloses; `PlotSICNHandle`
  draws nothing and answers noErr.
- A family orders its members small to large (icm, ics, is32, s8mk, ICN#,
  icl, il32, l8mk, huge, it32, t8mk), types it doesn't know after. 32-bit
  members are packed a plane at a time: runs of 3 to 130 as n + 125 and the
  byte, others in up to 128 as n - 1. Short data is padded with zeros; nil or
  none removes the member. Getting one it hasn't is -50 with an empty handle;
  32-bit data comes back with each pixel's first byte 0.
- An IconRef registers with one owner; `GetIconRef` gives it and an owner
  more; a type nobody registered gives a generic icon. Registering again
  makes a new IconRef and takes an owner from the old, which is registered
  again once the new one is released. Unregistered, an IconRef is -2580
  whoever holds it; unregistering what isn't is -2581, as is `UpdateIconRef`
  of a registered icon. The 'tile' variant is another icon; 'open' and 'drop'
  are the same with transform 3 and 0x4000.
- `IconRefToRgn` looks only at 1-bit masks: an IconRef with an 'l8mk' and
  'ics#' but no 'ICN#' gives the small mask enlarged, while `PtInIconRef` and
  `IconRefToHIShape` use the 'l8mk'.
- Where this Mac answers otherwise than Graphite does: QuickDraw's
  `PlotIcon` draws 33 by 33 for 32 by 32 and stretches by no nearest-pixel
  rule; `GetIconFamilyData` of 'PICT' makes a picture; an IconRef's 16-pixel
  and selected plots go through Core Graphics; and a generic IconRef's
  address is reused.

## The Appearance Manager and HITheme

`Appearance-macos-10.5.8-ppc.txt` is what `AppearanceCapture.c` printed on
the same Mac OS X 10.5.8 in UTM, built as

    gcc -arch ppc -mmacosx-version-min=10.5 -std=gnu99 -O2 \
        AppearanceCapture.c -framework Carbon -o AppearanceCapture

and run from Terminal in `/tmp`, with the blue Aqua appearance and Lucida
Grande; two runs printed the same. It records numbers in full, and of
drawing only the area drawn over and how many pixels changed, not Aqua's
artwork. `GraphiteAppearanceTests/AppearanceCaptureTests` prints the same
lines from `GraphiteAppearance` and compares them, and `ThemeDrawingTests`
checks that Graphite's flat drawing of each piece stays
within the area the Mac drew over.

- Metrics 0 to 141 are fixed numbers; 142 and up are -50. Brushes -5 to -1
  and 1 to 59 have a QuickDraw color, others -30560; their CGColors are the
  same, but for the window's gray (232) behind the window brushes, and the
  sheet and drawer brushes' alphas. A text color past the list is -30563.
  A brush's text color pairs brushes 1 to 6 active and inactive; others
  answer -30568.
- Cursors 0 to 22; only 7 and 11 to 14 animate, others -30565.
- Theme fonts 0 to 8 and 100 to 109 are Lucida Grande at 9 to 14 points;
  a line is 11, 12, 13, 15, 16 or 17 high by size. A text's height is its
  lines times that; its baseline is the ascent less the height.
- A button's content and background follow its kind and the rectangle's
  height: a push button under 20 high is the small one, a popup button
  picks its own size; check boxes, radio buttons and disclosure triangles
  center their mark on the left. Inset bevels and rounded buttons have no
  shape (-18057).
- A scroll bar's thumb is at least 26 (small: 20), its length in proportion
  to the view; its value rounds half up. Its arrows sit together at the end.
  Sliders' thumbs and tick marks follow fixed tables by size and direction.
- Window regions follow the type: a document title bar is 22 high, a
  utility one 16, its buttons 11 by 12; plain dialogs, shadows and popups
  answer -50.
- Where this Mac answers otherwise than Graphite does: the first rows of
  some push, mini push, incDec and large round buttons; a tall radio
  button's focus; push buttons too narrow for their ends; a small slider's
  stray pixels and a mini slider's page part at the thumb's start; and a
  check box's 0x10 adornment, which is -192.

## Carbon's QuickDraw accessors

`QuickDrawAccessors-macos-10.5.8-ppc.txt` is `QuickDrawAccessorsCapture.c` on
Mac OS X 10.5.8 in UTM. It prints what the calls Carbon added to QuickDraw
answer: a port's fields, recordings swapped out of it, the globals, coordinates,
a region's rectangles, worlds over a program's pixels, and laying out a line of
text, less what `TextWidth` measures so that the font doesn't matter. It builds
as the others do, or against `libQuickDraw` with `-DGRAPHITE`, to compare the
two. What it settles:

- `CharExtra` is kept rounded down; a text size of zero counts as 13 points,
  the size of Mac OS X's system font (12 on Mac OS 9).
- `MoveTo` puts the pen's fraction back in the middle of the pixel.
- `PortionLine` is 1/32 of the text size for each space, times the scaling,
  whatever the font, style, `SpaceExtra` and `CharExtra`.
- `PixelToChar` gives the pixel where two characters meet to the first, and the
  middle of a character to its leading half.
- `StyledLineBreak` needs a line wider than its text. It breaks before the word
  there is no room for even if that starts before the run does, and leaves the
  width at -1 pixel.
- `TruncString` and `TruncText` need more room than the ellipsis takes, and
  otherwise leave no text at all.
- `HiliteText` keeps its offsets in the order given. `SlopeFromAngle` repeats
  every half turn.
- `QDRegionToRects` needs both directions (-50), and a result other than zero
  for a rectangle only skips the rest: the last call still comes, and the
  answer is 0.
- `NewGWorldFromPtr` without bounds and `GetFormatOrder` without a procedure
  crash, so the probe leaves them out.

Graphite differs on purpose in refusing a world without pixels or with rows too
short for it (-50), which the Mac accepts, and in restoring an offscreen
port's pixels, where the Mac's `QDRestoreRegionBits` leaves them. It also keeps
Mac OS 9's 12 points for a text size of zero.

## HIObject and HIView

`HIView-macos-10.5.8-ppc.txt` is `HIViewCapture.c` on Mac OS X 10.5.8 in UTM. The
probe registers a view class of its own, gives each view a letter, and prints
what the calls answer and the events each sends. `GraphiteViewsTests` makes the
same calls on Graphite's views and compares the lines. What it settles:

- A superview takes over the reference its subview's maker had: the count is 1
  before and after, and a view taken out is the program's again.
- Subviews are in front of those added before them. Index 1 is the one at the
  back. Adding a view where it is does nothing.
- A view laid out by another is told of its new bounds before the other is. A
  bound side moves as far as what it is bound to; its offset isn't used, and
  setting or applying a layout moves nothing by itself.
- Hiding tells the innermost views first, showing the outermost, and disabling
  and deactivating the outermost. Only views whose state changes are told.
- A value is put over the minimum before it is under the maximum, and a view
  size leaves it alone. Setting a value says so even if it ends up the same.
- Hilite parts 254 and 0 disable and enable, leaving the part pressed before.
- No view stands for the window's structure in conversions, not its content.
- The focus goes from the view at the back to the front, each before those in
  it in either direction, and around again. A view that can't have it gives it
  back to the one that did; advancing with none to have it leaves none.
- Without compositing there is no content view, and frames and bounds are both
  in the window's content, so moving a view moves what is in it.
- Registering a class without a name crashes. So does making an object its own
  delegate, and adding a view to one of its own subviews never returns; the
  probe leaves those two out.

`HIViewControls-macos-10.5.8-ppc.txt` is `HIViewControlsCapture.c` there: the
constants HIToolbox exports, and each standard control's kind, class, features
and answers to the text calls. It also shows that a view both disabled and
inactive has the hilite 255, that making a control gives a window its root
control, that `GetRootControl` is the content view with compositing, and that a
view destroyed takes its subviews out, front to back, before it goes.

`HIViewSetFirstSubViewFocus` made no difference to where the focus went, and
Graphite only keeps it. The test leaves out how often the Mac asks views for
their regions and next focus candidates.

## The standard controls, and the port a view draws in

Two probes have not been run on a Mac yet, so there are no captures of them
here. Build and run them from Terminal on Mac OS X 10.5:

    gcc -arch ppc -mmacosx-version-min=10.5 -std=gnu99 -O2 \
        StandardControlsCapture.c -framework Carbon -o StandardControlsCapture
    ./StandardControlsCapture > StandardControls-macos-10.5.8-ppc.txt
    ./StandardControlsCapture classic > StandardControlsClassic-macos-10.5.8-ppc.txt

    gcc -arch ppc -mmacosx-version-min=10.5 -std=gnu99 -O2 \
        ViewPortCapture.c -framework Carbon -o ViewPortCapture
    ./ViewPortCapture > ViewPort-macos-10.5.8-ppc.txt

`StandardControlsCapture.c` prints what the calls that make and change the
standard controls answer, and what each kind of control is once made. An
argument, whatever it is, runs it in a window without compositing.
`ViewPortCapture.c` prints QuickDraw's origin, clip and visible region while a
view draws itself, next to the CGContext's, and where its paint comes out.

## Internet Config

`InternetConfig-macos-27.0.1-arm64.txt` is the output of
`InternetConfigCapture.c` on an Apple M4 running macOS 27.0.1 (build 26A434),
built for arm64 against HIServices. It covers the table of file mappings, in a
handle of the program's own, and preferences nobody has set. It sets none, so
what `InternetConfig` does with one that is there follows the notes in
`InternetConfig.h`. `InternetConfigTests` compares Graphite with it, apart from
three lines: macOS counts an entry cut short as whole, answers for an index one
past the last with the last entry it read, and reads an empty entry from a
position inside another. Graphite gives an error for each.
