# Classic Mac reference captures

These small applications capture results from Apple's Toolbox for comparison
with Graphite. Run them on a real Macintosh or an emulator running original
Classic Mac OS. A reimplementation of the Toolbox, including Graphite or
Executor, is not an independent reference.

## Build

Install [Retro68](https://github.com/autc04/Retro68) and configure a separate
build directory with its 68k or PowerPC toolchain file, for example:

```sh
cmake -S ReferenceTests/Retro68 -B /tmp/graphite-reference-ppc \
  -DCMAKE_TOOLCHAIN_FILE=/path/to/Retro68-build/toolchain/powerpc-apple-macos/cmake/retroppc.toolchain.cmake
cmake --build /tmp/graphite-reference-ppc
```

Use `m68k-apple-macos` in the toolchain path for a 68k build. Transfer the
generated `EqualStringCapture.bin` MacBinary application to the Mac, preserving
its resource fork, and launch it. It creates `EqualString.bin` in its working
directory and refuses to overwrite an existing file. An incomplete capture
must be removed before retrying. Capture the data fork back to the host.
LaunchAPPL may be used with a configured original-system backend; consult
Retro68's configuration instructions. Do not use its Executor backend as the
reference.

Record the OS version, machine or emulated model, CPU architecture, ROM and
system software versions, and script configuration alongside every capture.
Keep the unmodified capture and its provenance together. Repeat on PowerPC Mac
OS 9 and a 68k system when available.

## Compare EqualString

`EqualString-macos-9.2.2-ppc.bin` is the capture from Mac OS 9.2.2 under UTM
(see below). It is byte-identical to the Mac OS X 10.5.8 CarbonCore capture,
`../Carbon/EqualString-macos-10.5.8-ppc.bin`, and Graphite passes against it.
SHA-256: `81cfed0c4bc3deb1d4bc2d02f82ef9ecb32e781fefa42344c73b1dcc4af91559`

Set `GRAPHITE_EQUALSTRING_CAPTURE` to the absolute path of the captured data
fork and run `TextUtilitiesTests/capturedCarbonResults()` in Xcode, or:

```sh
GRAPHITE_EQUALSTRING_CAPTURE=/absolute/path/EqualString.bin swift test --filter capturedCarbonResults
```

The test rejects truncated or unknown files and reports each differing byte
pair. Without the environment variable it uses the checked-in Carbon capture.
The capture covers all one-byte pairs, including NUL, with each combination of
case and diacritic sensitivity. Multi-byte length behavior is also checked
against the PowerPC Mac OS X Carbon reference.

Format `GEQ1` is four ASCII magic bytes followed by four matrices in mode order
`caseSensitive * 2 + diacriticSensitive`. Each matrix contains 256 rows in
first-byte order, each row 32 bytes. The bit `secondByte % 8` in byte
`secondByte / 8` is one when EqualString returned true.

## Mac OS 9 under UTM

Captured on Mac OS 9.2.2 in UTM (QEMU `mac99`, PowerPC), with File Sharing
on. Mac OS 9 there did not mount disk images attached as USB drives, and it
does not mount an IDE disk without driver partitions. `MakeIDEDisk.py` copies
the partition map and drivers from the VM's own system disk, adds an HFS
partition and copies the applications onto it:

```sh
export PATH=/path/to/Retro68-build/toolchain/bin:$PATH
python3 ReferenceTests/Retro68/MakeIDEDisk.py "/path/to/Mac OS 9.2.2.utm/Data/SYSTEM.qcow2" \
  Graphite-Capture.img GraphiteCapture /tmp/graphite-reference-ppc/FileManagerCapture.bin
```

The `mac99` machine has two IDE buses; UTM's empty CD drive holds the second,
so replace it with the image (in `config.plist`, or UTM's settings) while the
VM is shut down. Launch the application from the mounted volume, shut down
from the Special menu, then read the result back:

```sh
hmount Graphite-Capture.img 1 && hcopy -r :FileManager.txt FileManager.txt; humount
```

## File Manager

`FileManagerCapture.c` makes a folder `GFMProbe`, records how `FSMakeFSSpec`
resolves names and partial pathnames and how a locked file's forks open, then
removes the folder. Its output on Mac OS 9.2.2 is
`FileManager-macos-9.2.2-ppc.txt`, unmodified (CR line endings). Graphite's
`SnapshotCatalog` follows it:

- An item that exists comes back with the catalog's spelling; a missing one
  is fnfErr with the name as given.
- A name with a colon that does not start with one is a full pathname
  (`Sub:` is nsvErr). A trailing colon on the last name changes nothing: a
  file is still named, and a missing item is still fnfErr with a spec.
- A path through a file, a missing folder, `::` above the root, folder 1 with
  an empty name, and an unknown folder ID are dirNFErr. Folder 1 with another
  name than the volume's is fnfErr with a spec in folder 1.
- A 32-byte name is bdNamErr; 31 bytes is accepted.
- Two read-only opens of a fork get distinct reference numbers. A number just
  closed was not given to the next open.
- A locked file opens for reading with fsCurPerm and fsRdPerm, and a write
  then fails with wrPermErr (-61). Opening it for writing returned -5000
  (afpAccessDenied) because File Sharing was on; without it the File Manager
  documents permErr (-54), which Graphite returns.

## RelString

`RelStringCapture.c` records RelString, the ordering HFS sorts catalog names
by, for every pair of one-byte strings in each combination of case and
diacritic sensitivity, then for a list of multi-byte cases. Its output on Mac
OS 9.2.2 is `RelString-macos-9.2.2-ppc.bin` (format `GRS1`, described in the
source). SHA-256:
`a7f76c55b4c4d23cd6542452957e47383412c2eeb20716a7b19caf3af314b475`

- Each mode is a total order of the 256 bytes, and the bytes it finds equal
  are exactly those EqualString finds equal.
- Strings compare in one pass, byte by byte, the first difference deciding:
  with diacritics significant, "éx" sorts after "ez". A prefix sorts before
  the longer string, an embedded NUL included.
- Case-sensitive, uppercase sorts before lowercase. Space and the
  non-breaking space (0xCA) are equal in every mode.
- The diacritic-insensitive orders are not the fully sensitive order applied
  to folded letters, so Graphite keeps one measured key table per mode
  (`Sources/GraphiteCore/RelStringKeys.swift`).

`TextUtilitiesTests/relStringMatchesMacOS9()` checks Graphite against the
capture, or against `GRAPHITE_RELSTRING_CAPTURE` when it is set.

## Catalog order

`CatalogOrderCapture.c` makes two folders on an HFS volume, lists them with
indexed `PBGetCatInfo`, and deletes them. One holds a file for every one-byte
name but NUL and the colon, the other a list of longer names (format `GCO1`,
described in the source). Its output on Mac OS 9.2.2, on an HFS volume made by
`MakeIDEDisk.py`, is `CatalogOrder-macos-9.2.2-ppc.bin`. SHA-256:
`d566856ad71bb759a560709c3f9215d36696c7ca9f70d036cec94afb9f329626`

- HFS listed both folders in RelString's case-insensitive,
  diacritic-sensitive order, with no exceptions: its catalog comparison
  agrees with RelString on every name tried.
- Of the 254 one-byte names, HFS kept 214: one per class of names EqualString
  finds equal with case ignored and diacritics significant.
- Numbers are not compared as numbers ("File10" before "File2").

`CatalogOrderTests` checks that `SnapshotCatalog` and indexed `PBGetCatInfo`
list the same names in the same order.

## High-level events

`HighLevelEventCapture.c`, with a SIZE resource (`HighLevelEventCapture.r`)
that makes it aware of high-level events, records how the Event Manager hands
Apple events to a program. It sends events to its own process serial number,
not `kCurrentProcess`, so they go through its event queue. Its output on Mac
OS 9.2.2 is `HighLevelEvents-macos-9.2.2-ppc.txt` (CR line endings).

- The first event a program started from the Finder gets is `oapp`, as an
  `EventRecord` of kind 23 whose message is the class (`'aevt'`) and whose
  `where` is the ID, its high half in `v` (`0x6F61`) and its low half in `h`
  (`0x7070`).
- `FlushEvents(everyEvent, 0)` left a queued high-level event, and
  `FlushEvents(app1Mask, highLevelEventMask)` did not stop at one: high-level
  events are not in the Operating System's queue.
- `GetNextEvent(everyEvent)` returned an app1 event posted after two
  high-level events before either of them.
- With two high-level events retrieved and neither processed,
  `AEProcessAppleEvent` on the second record delivered the second event; the
  first was then gone, and processing its record gave `noOutstandingHLE`
  (-608). So did a record of kind 12 and the second record again.

`EventTests.classicHighLevelEventsStayApart` and `AppleEventInboxTests` check
`ClassicEventQueue` and `AppleEventInbox` against these.

## Memory Manager

`MemoryManagerCapture.c` calls the Memory Manager in its application heap
and writes each call's result and its own MemError, flushing the volume after
every line. Its output on Mac OS 9.2.2 is
`MemoryManager-macos-9.2.2-ppc.txt` (CR line endings).

- Sizes: `NewHandle(-1)` and `NewPtr(-1)` gave memSCErr (-116); one too
  large, memFullErr (-108). `SetHandleSize` and `SetPtrSize` took a negative
  size as 0, without an error. `NewHandle(0)` and `NewPtr(0)` gave blocks of
  no bytes, and `SetHandleSize(h, 0)` kept the master pointer set.
- State: `HGetState` gave the locked (0x80), purgeable (0x40) and resource
  (0x20) bits, and `HSetState(0xFF)` set only those.
- A handle's state went with its block. For a handle with no block, an empty
  or purged one, `HGetState`, `HLock`, `HUnlock`, `HPurge`, `GetHandleSize`
  and `SetHandleSize` gave nilHandleErr (-109); `HGetState` returned 0x93,
  that error's low byte. `ReallocateHandle` gave the handle a block with no
  bits set.
- `EmptyHandle` and `ReallocateHandle` of a locked handle gave memPurErr
  (-112) and left it as it was. A locked block that couldn't grow where it
  was gave memFullErr and kept its size; an unlocked one moved.
- `PurgeMem` purged a purgeable block, its master pointer then nil.
- A disposed handle's master pointer was the next `NewHandle` gave.
- Nil: `DisposeHandle`, `EmptyHandle` and `DisposePtr` gave noErr;
  `GetPtrSize(nil)` gave memAZErr (-113).

`HeapZoneTests` checks `HeapZone` against these.

## Mixed Mode

`MixedModeCapture.c` records the routine descriptors `NewRoutineDescriptor`
and `NewFatRoutineDescriptor` write, then calls descriptors it builds itself
with `CallUniversalProc` from PowerPC code. Its PowerPC targets return a
letter and keep their arguments; its 68k code is `moveq #n,d0; rts`, so a
68k routine returns n. It never disposes a descriptor it has called, so that
no two share an address. Its output on Mac OS 9.2.2 is
`MixedMode-macos-9.2.2-ppc.txt` (CR line endings). Its last case crashed
with a type 3 error, as it did in an earlier run, so the file ends with that
case's heading.

- Descriptors: `NewRoutineDescriptor` wrote 32 bytes, one record with
  kUseNativeISA (0x0004) and the ISA byte as given, even 02, 10 and 11. With
  a nil procedure it returned nil, MemError 0. `NewFatRoutineDescriptor`
  wrote 52 bytes: a 68k record, then a PowerPC one, with no flags.
  `DisposeRoutineDescriptor(nil)` gave noErr.
- Choice of record: with routineCount 0, record 0 ran. Otherwise record 1
  ran, whatever the records' ISAs, flags and selectors and the descriptor's
  flags: [PowerPC, 68k] ran the 68k code. Rewriting a descriptor in place
  changed what ran, so nothing was cached by address.
- Selectors: none of the dispatched calls dispatched. The selector reached
  the target as its first argument, kDontPassSelector or not, and a
  selector no record had, with no default, ran record 0.
- Targets: 68k code given without a descriptor ran as 68k code, and a
  relative 68k target was an offset from the descriptor's start. A relative
  PowerPC target that didn't need preparing crashed.

The capture doesn't cover 68k callers, which reach a descriptor through its
trap word, or PowerPC fragments that need preparing. `MixedModeTests` checks
`GraphiteMixedMode` against the capture; Graphite throws for the cases that
crashed or weren't run.

## Region recording

`RegionRecordingCapture.c` draws in a port over a bitmap in memory, between
`OpenRgn` and `CloseRgn`, and writes the region each case gives: its record's
bytes, the pen's location and how many pixels were inked. Its output on Mac OS
9.2.2 is `RegionRecording-macos-9.2.2-ppc.txt` (CR line endings), from the
UTM setup above.

- Nothing was drawn while a region was open, whatever the verb: no pixel was
  inked by paint, erase, invert or fill either.
- Only framed shapes were recorded: FrameRect, FrameOval, FrameRoundRect,
  FrameRgn and FramePoly gave the shape's region, whatever the pen's size,
  and with the pen hidden. PaintRect, EraseRect, InvertRect, FillRect and
  PaintOval gave nothing, so did FrameRect on an empty rectangle, and
  FrameArc, whose edge alone encloses nothing.
- Shapes combined by the even-odd rule: two overlapping rectangles left the
  overlap out.
- Lines added a region only as a path that came back to where it began. A
  triangle of three `LineTo`s gave the same region as `FramePoly`; one line,
  or two lines that didn't close, gave an empty one. (A single diagonal
  `Line(4,4)` gave a staircase of pixels, which Graphite doesn't reproduce.)
  `LineTo` moved the pen as usual, and `FramePoly` left it at the polygon's
  last point.
- A polygon's region is bounded in each row by its edges; the rule was
  measured later, under Polygons and mapping below.
- A second `OpenRgn` started the region over, and `CloseRgn` with none open
  gave an empty region, with no error.

`RegionRecordingTests` checks `Port.beginRegion` and `endRegion` against the
capture.

## Process Manager

`ProcessManagerCapture.c` records what the Process Manager says about the
processes running: its own serial number and `GetProcessInformation` record,
the list `GetNextProcess` walks, the front process, `SameProcess` on the
special serial numbers and the errors for numbers that name no process. Values
that differ from run to run (launch date, active time, sizes) are recorded as
zero or not. It ran from the Finder, on Mac OS 9.2.2 in UTM with File Sharing
on. Its output is `ProcessManager-macos-9.2.2-ppc.txt` (CR line endings).

- A serial number is a high long of 0 and a low long of the process's number
  in its high half and a generation (1, or 2 for the File Sharing extension)
  in its low half. `kNoProcess` is 0, `kSystemProcess` 1, `kCurrentProcess` 2.
- `GetNextProcess(kNoProcess)` gave the first process; the list was in launch
  order, background-only programs first, the Finder (`FNDR`/`MACS`, no
  launcher) after them, then what the Finder opened with the Finder as its
  launcher. After the last one it gave procNotFound (-600) and set the serial
  number to `kNoProcess`.
- `GetProcessInformation` took `kCurrentProcess` as the caller. `kSystemProcess`,
  `kNoProcess` and a number nothing runs under were procNotFound. A record
  whose `processInfoLength` was 4 was paramErr; 60 is `sizeof(ProcessInfoRec)`.
  Name and `processAppSpec` were filled only when the caller gave pointers.
- `GetNextProcess(kCurrentProcess)` and `GetNextProcess` of a number nothing
  runs under were procNotFound.
- `SameProcess` never failed: `kCurrentProcess` equals the caller's own number,
  and two equal numbers are the same even when no process has them.
- `SetFrontProcess` of the caller gave noErr but the Finder was still in front
  just after: a process comes forward when it next calls the Event Manager.
  An unknown number was procNotFound.

`ProcessManagerTests` rebuilds the probe's output from `ProcessManager` and
compares it with the capture line by line.

## Notification Manager

`NotificationManagerCapture.c` calls `NMInstall` and `NMRemove` on records of
its own, writing each call's result and the record's fields afterwards, and
removes every request before it ends. It ran from the Finder on Mac OS 9.2.2 in
UTM. Its output is `NotificationManager-macos-9.2.2-ppc.txt` (CR line endings).

- `sizeof(NMRec)` is 36; `nmType` is 8.
- A request installed set its `nmReserved` to 550, the same for every request
  in the run, and nothing else in the record changed. `nmFlags` and `nmPrivate`
  stayed 0.
- Requests were queued first in, first out through `qLink`. Installing a record
  already queued gave noErr and did not queue it twice; a record alone in the
  queue had its `qLink` then point at itself.
- `NMRemove` of a queued record gave noErr, the record before it then linking
  to the one after; the removed record's own `qLink` was left. Removing a
  record that was removed already, or never installed, gave qErr (-1).
- A record whose `qType` was not 8 (0 or 99) gave nmTypErr (-299) from both
  calls, and was left as it was. A record installed again after it was
  removed was queued as before.
- A response procedure of -1 (remove the request automatically) and a message
  were accepted. The capture could not show what the Notification Manager
  presents: it removed each request at once.

`NotificationManagerTests` rebuilds the probe's output from
`NotificationManager`, the guest's records being the test's, and compares it
with the capture line by line.


## File Manager writes

`FileManagerWritesCapture.c` works in a folder it makes ("GFWProbe") on the
volume it ran from and deletes it at the end: `FSpDirCreate`, `FSpCreate`,
`FSWrite`, `SetEOF`, `FSpDelete`, `FSpRename`, `FSpCatMove`, `FSpSetFLock` and
`FSpRstFLock`, each call's result written with what `PBGetCatInfo` then said.
It ran from the Finder on Mac OS 9.2.2 in UTM, on its IDE disk image. Its
output is `FileManagerWrites-macos-9.2.2-ppc.txt` (CR line endings).

- A name of more than 31 bytes, or none, gave bdNamErr (-50) from
  `FSpDirCreate` and `FSpRename`; a name with a colon was read as a path, whose
  volume was not there (nsvErr, -35), except from `FSpRename`, which gave
  renameErr (-59). `FSpCreate` with an empty name gave dupFNErr, the empty name
  being the folder itself.
- An item whose name was there in any case, a folder's included, gave dupFNErr
  (-48) from every call that makes or names one. Renaming a file to its own name
  in another case worked. A folder that was not there gave fnfErr (-43), not
  dirNFErr, and a volume that was not there nsvErr.
- A file with a fork open could be renamed but not deleted (fBsyErr, -47). A
  file locked with `FSpSetFLock` could be neither renamed nor deleted (fLckdErr,
  -45); `FSpRstFLock` on a file that was not locked gave noErr.
- A folder with an item in it could not be deleted (fBsyErr).
- `FSpCatMove` takes the destination folder's own spec. A file, or a folder that
  was not there, gave fnfErr; an item of the name in the folder gave dupFNErr; a
  folder moved into itself or into its own descendant gave badMovErr (-122);
  moving an item into the folder it was in gave noErr and changed nothing. A
  moved folder kept its ID.
- The dates a new item has were within a minute of the clock, and its
  modification date was not before its creation date.
- `SetEOF` past the end made the file longer, and the bytes read in the
  extension were whatever the disk block held: not zeros, and not the same in
  two runs. (Locked file opened for writing gave afpAccessDenied, -5000, in
  the run, which Graphite's `Fork` still gives as permErr.)

`FileManagerWritesTests` makes the same calls on `FileSystem`'s `createFile`,
`createDirectory`, `delete`, `rename`, `catMove`, `lock` and `unlock`, and
compares each result with the capture's.

## File Manager parameter blocks

`FileManagerBlocksCapture.c` works in a folder it makes ("GFBProbe") and deletes
it at the end. It makes the File Manager's parameter-block calls: files and
forks, the lock, the catalog by index, file IDs, `PBCatSearch`, the desktop
database, file sharing's calls on a volume that isn't shared, `FSpExchangeFiles`
and an asynchronous call. Retro68's headers leave several of the blocks out, so
the probe reaches their fields by offset. It ran from the Finder on Mac OS 9.2.2
in UTM, on its IDE disk image. Its output is
`FileManagerBlocks-macos-9.2.2-ppc.txt` (CR line endings).

- `FSpExchangeFiles` traded the files' contents and left each name its type,
  creator and file number. A file with itself gave sameFileErr (-1306), a folder
  notAFileErr (-1302) and a missing file fnfErr.
- A file's ID was its file number. Making it twice gave fidExists (-1301) with
  the same ID; a folder gave notAFileErr. Deleting the ID twice gave noErr both
  times, and the ID still resolved afterwards; an ID no file has gave fidNotFound
  (-1300).
- `PBClose` of a reference number already closed gave fnOpnErr (-38).
- After `PBHGetFInfo`, ioDirID held the file's number, not its folder.
- `PBCatSearch` gave eofErr (-39) with its last match, and noErr when asked for
  no matches.
- The desktop database gave afpItemNotFound (-5012) for an application, icon or
  comment it didn't have, and for a reference number that was no database's.
- `PBLockRange` and `PBUnlockRange` gave noErr. `PBHGetLogInInfo`,
  `PBHGetDirAccess`, `PBHMapID`, `PBGetXCatInfo` and `PBHOpenDeny` gave noErr;
  `PBHSetDirAccess` and `PBGetForeignPrivs` paramErr; `PBHMapName` fnfErr;
  `PBUnshare` -5025.
- `PBHGetFInfoAsync` of a file that wasn't there returned noErr, with fnfErr in
  ioResult.

`FileManagerWritesTests` makes `FileSystem`'s `exchange` as the capture's
`FSpExchangeFiles`. The file number that stays with a name is not reproduced:
Graphite's is the inode, which goes with the contents.

## Resource Manager writes

`ResourceManagerWritesCapture.c` makes resource files in a folder it makes
("GRWProbe") and removes: `FSpCreateResFile`, `FSpOpenResFile`, `AddResource`,
`ChangedResource`, `WriteResource`, `RemoveResource`, `SetResInfo`,
`SetResAttrs`, `DetachResource`, `ReleaseResource`, `UpdateResFile` and
`CloseResFile`, reading ResError after each and opening the files again to see
what was kept. It ran from the Finder on Mac OS 9.2.2 in UTM. Its output is
`ResourceManagerWrites-macos-9.2.2-ppc.txt` (CR line endings).

- A new resource file's fork is 286 bytes. Making one in a file that has a
  resource fork gave dupFNErr (-48); opening a file with no resource fork gave
  -1 and eofErr (-39), one that isn't there fnfErr (-43). Opening a file again
  gave the same reference number.
- `AddResource` of a type and ID the file has gave addResFailed (-194), and so
  did adding a handle that was a resource already. A resource added had
  `resChanged` (02) set; read back, it did not. Types and IDs are kept in order:
  a new type among the types by its code (`AAAA MMMM ZZZZ`, added as `MMMM`,
  `AAAA`, `ZZZZ`) and a new ID among the type's (`1 100 200 300`), in memory and
  on disk. `SetResInfo` to a new ID leaves a resource where it was (`200 129`).
- `ChangedResource` or `WriteResource` of a handle that is no resource, and
  `HomeResFile` of one, gave resNotFound (-192); `RemoveResource` of one gave
  rmvResFailed (-196).
- A file opened read-only refused `AddResource` and `ChangedResource` with
  wrPermErr (-61), but `WriteResource`, `SetResInfo` and `RemoveResource` gave
  noErr: the resource was gone, or renamed, until the file was closed, and the
  fork never changed.
- `SetResInfo` to an ID another resource had gave noErr: two resources then
  have it. A protected resource refused `ChangedResource` (resAttrErr, -198),
  `SetResInfo` (-198) and `RemoveResource` (-196), but `WriteResource` gave noErr.
  `SetResAttrs` set the attributes whole (`resPurgeable | resLocked` is 30) and
  cleared protection; they are kept in the fork once the resource is changed.
- `DetachResource` gave noErr and left the resource in the file; the handle's
  home was then -1 and `ChangedResource` of it resNotFound. `Get1Resource` then
  gave another handle. `ReleaseResource` of a removed handle or one that was no
  resource gave resNotFound. `UseResFile`, `UpdateResFile` and `CloseResFile`
  of a reference number that was no file gave resFNotFound (-193), and left the
  current file alone. `CloseResFile` wrote the changes without an
  `UpdateResFile`.
- A resource added made the fork longer at once, by its bytes, a length word and
  its map entry (315 bytes for one of 5, 344 for two); `UpdateResFile` did not
  change that. A resource that grew made it longer by as much; one that shrank
  did not make it shorter, and one removed did (389, 389, 315). Graphite writes
  the fork at an update or close, packed, and gives the same lengths but for
  the shrunk resource's.
- `Get1Resource` of an ID that isn't there left ResError at 0 in the run;
  Graphite's `ResourceChain.get` still throws resNotFound, as before.

`ResourceManagerWritesTests` makes the same changes with `ResourceFile` and
`ResourceChain` and compares each result with the capture's.

## Volume parameters

`VolumeParmsCapture.c` calls `PBHGetVolParmsSync` on the startup volume with
every size of buffer from 0 to 64 bytes, by volume number 0, by a name, by bad
volume numbers and for each volume mounted, writing the call's result,
`ioActCount`, how much of the buffer it touched and the buffer's fields. It
ran from the Finder on Mac OS 9.2.2 in UTM. Its output is
`VolumeParms-macos-9.2.2-ppc.txt` (CR line endings).

- The buffer is 24 bytes: version 3 (`vMVersion`), `vMAttrib` 0x91E49FFC, a nil
  `vMLocalHand`, no server (`vMServerAdr` 0), grade 0, foreign privilege model 0
  and `vMExtendedAttributes`, 0x120E for the HFS volume the probe ran from and
  0x127E for the HFS+ startup disk, which also supports files over 2 GB and long
  and multi-script names.
- `ioReqCount` of 0 to 24 gave that many bytes and the same `ioActCount`, with
  noErr even for 0; more than 24 gave 24 and `ioActCount` 24. The bytes past
  `ioActCount` were not touched. A field the count cut through was zeros, not
  the field's first bytes: 4 bytes gave `0003 0000`, 6 gave `0003 91E4 9FFC`.
- `ioNamePtr` was not used: a name that no volume has gave the default
  volume's answer. A volume number that is no mounted volume's (-1234, 99) gave
  nsvErr (-35) and left the buffer and `ioActCount` as they were. A number of 0
  is the default volume.

`VolumeParametersTests` replays the capture's sizes and the refused volumes
against `FileSystem.volumeParameters`, which describes every volume as the
plain HFS one.

## Device Manager

`DeviceManagerCapture.c` calls `GetDCtlEntry` for each driver reference number
from -64 to -1 and writes whether there is a device control entry and what is in
it: the driver's flags, reference number, delay, event mask, menu and whether
its pointers are set. It ran from the Finder on Mac OS 9.2.2 in UTM. Its output
is `DeviceManager-macos-9.2.2-ppc.txt` (CR line endings). An earlier run also
asked for 0 and up; those answers were bytes of other things, and the program
crashed at 2 with an address error, so the probe asks for negative numbers only.

- The unit table had 96 units (`UnitNtryCnt`). Of the 64 numbers asked, 24 had
  an entry (drivers open on the machine; the probe did not read their names)
  and 40 gave nil, among them -48 to -43 and -40 to -12.
- An entry's `dCtlRefNum` was the number it was asked for, in every one. Flags
  all had 0x4000 or 0x1000 set, among them 0x4400, 0x4421, 0x1F2C and 0x1F28. Which drivers are open belongs to the machine.

`DeviceControlTableTests` checks that a table made of the capture's entries
gives each by its number and nil for the others, and that a table with no
drivers has none; `DeviceControlTable` is empty until its owner adds the drivers
it has, so a program with none gets nil, as for a unit with no driver.

## Desktop Manager

`DesktopManagerCapture.c` calls `PBDTGetPath` for the startup volume, the
default volume, a volume's name, the volumes mounted and two that aren't, then
`PBDTGetAPPL`, `PBDTGetIcon`, `PBDTGetIconInfo` and `PBDTGetComment` through the
reference number it gave, for the Finder's creator (`MACS`) and one nobody has
(`zzzz`). It only reads. It ran from the Finder on Mac OS 9.2.2 in UTM. Its
output is `DesktopManager-macos-9.2.2-ppc.txt` (CR line endings).

- `PBDTGetPath` gave noErr and a positive `ioDTRefNum` for each volume mounted,
  the same number each time for a volume (by number, by 0, by its name with and
  without a colon) and another for the other volume. A volume number that is no
  volume's (-1234, 99) gave nsvErr (-35) and left `ioDTRefNum` as it was.
- Every lookup through the reference number of the startup volume, which here
  is the probe's own disk image, gave afpItemNotFound (-5012) and wrote
  nothing: no application for either creator, no icon of any of four types, no
  icon info, no comment, not for the probe's own file either. That database had
  no entries; the probe did not run against the Macintosh HD's. A reference
  number that is no database's (999, 0) gave rfNumErr (-51).

`DesktopManagerTests` checks the reference numbers' rules and the lookups'
answers against the capture. `DesktopManager` gives every volume an empty
database.


## Apple Event parameters

`AppleEventParamsCapture.c` builds an Apple Event with `AECreateAppleEvent`,
puts parameters with `AEPutParamPtr` and `AEPutParamDesc`, replaces one, and
measures them with `AESizeOfParam`. It then deletes them with `AEDeleteParam`:
present, already deleted, never there, an attribute's keyword (`evcl`, `addr`),
a keyword that is both attribute and parameter, a record from
`AECreateList(true)`, a list, a `long` descriptor, a null descriptor and a NULL
pointer. It ran from the Finder on Mac OS 9.2.2 in UTM. Its output is
`AppleEventParams-macos-9.2.2-ppc.txt` (CR line endings).

- Putting an existing keyword replaced its data and left the count alone; the
  same descriptor put twice was noErr. `AESizeOfParam` gave the data size
  (4 and 5 bytes) and errAEDescNotFound (-1701) for a keyword that isn't there.
- `AEDeleteParam` gave noErr once, then -1701 for the same keyword and for a
  missing one; the other parameters stayed. Deleting
  an attribute's keyword gave -1701 and the attribute stayed, even after
  `AEPutAttributePtr`. A parameter of an attribute's name was a separate item:
  putting it and deleting it left the attribute.
- A record behaved as an event does. A list gave errAEWrongDataType (-1703) for
  a put and -1701 for a delete or size. A `long` descriptor, a null descriptor
  and a NULL pointer gave errAENotAEDesc (-1704) for each call.

`DescriptorParametersTests` checks `putParameter`, `sizeOfParameter` and
`deleteParameter` on `Descriptor` against the capture.

## GrafPort

`GrafPortCapture.c` makes ports of its own over a 32 by 16 pixel bitmap in
memory, never the screen, and prints every field of the port record (but the
addresses) after `OpenPort`, `SetPortBits`, `SetOrigin`, `PortSize`,
`MovePortTo`, `ClipRect`, `SetClip`, `GetClip`, the pen calls, the text calls,
`ForeColor`, `BackColor`, `SetPort`, `InitPort` and `ClosePort`. It ran from
the Finder on Mac OS 9.2.2 in UTM. Its output is
`GrafPort-macos-9.2.2-ppc.txt` (CR line endings).

- A new port had the screen's pixels (rowBytes 80, bounds 0,0,480,640), all of
  them in its port rectangle and visRgn; its clipRgn was as wide as can be
  (-32767 to 32767); bkPat white, fillPat black, pnLoc (0,0), pnSize (1,1),
  pnMode 8 (patCopy), pnPat black, pnVis 0, txFont 0, txFace 0, txMode 1
  (srcOr), txSize 0, fgColor 33, bkColor 30. `OpenPort` made it current.
- `SetOrigin` moved the port rectangle, the pixels' bounds and visRgn, and
  left clipRgn. `PortSize` changed only the port rectangle. `MovePortTo(left,
  top)` moved only the pixels' bounds, to put the port rectangle's top left at
  (left, top) on the device; the regions stayed. `LocalToGlobal` subtracts the
  bounds' top left.
- `ClipRect` and `SetClip` set clipRgn alone, with no limit to the port;
  `GetClip` copies it.
- `PenSize` kept 0 and negative sizes as given. `HidePen` and `ShowPen` count
  pnVis down and up. `PenNormal` reset the size, mode and pattern, and left the
  location and pnVis. `SetPenState` restored them all.
- `TextFace(0xFF)` read back as -1 (a signed byte), `ForeColor(redColor)` as
  205, and `SpaceExtra` kept its Fixed value.
- `SetPort(0)` changed nothing. `InitPort` gave a port the screen's pixels
  and the new-port values again. `ClosePort` of the current port left it
  current.

`GrafPortTests` replays the capture's calls on a `Port` and checks every field
it has; `GrafPortRecord` is the record's 108 bytes, laid out as the capture's
offsets say.

## Window records

`WindowRecordCapture.c` opens windows of its own on the screen and prints the
record's size and field offsets, then each window's fields, port rectangles
and regions after `NewWindow` (in storage given and in the heap, invisible and
visible), `ShowWindow`, `SelectWindow`, `SendBehind`, `HiliteWindow`,
`SetWTitle`, `SetWRefCon`, `MoveWindow`, `SizeWindow`, `ValidRect`,
`InvalRect`, `BeginUpdate`, `EndUpdate`, `HideWindow`, `ShowHide`,
`CloseWindow` and `DisposeWindow`, and for nine window definition IDs. It ran
from the Finder on Mac OS 9.2.2 in UTM. Its output is
`WindowRecord-macos-9.2.2-ppc.txt` (CR line endings).

- The record is 156 bytes: the 108 byte port, then windowKind at 108, visible
  110, hilited 111, goAwayFlag 112, spareFlag 113, strucRgn 114, contRgn 118,
  updateRgn 122, windowDefProc 126, dataHandle 130, titleHandle 134,
  titleWidth 138, controlList 140, nextWindow 144, windowPic 148, refCon 152.
- A new window had windowKind 8, txFont 1, the screen's rowBytes and bounds
  that put its content at (0,0) locally. `NewWindow` did not change the
  current port. Invisible, its regions were empty and its visRgn too.
- Shown, a document window (procID 0) of content (60,40,160,240) had a
  structure box of (38,34,167,247), and its content in updateRgn.
- spareFlag was 1 for the zooming kinds (procID 8 and 12). `GetWVariant` gave
  the procID's low four bits.
- nextWindow linked the windows front to back. Only visible ones were counted
  by `FrontWindow`.
- `BeginUpdate` made visRgn the part to redraw and emptied updateRgn;
  `EndUpdate` put visRgn back.

`GuestWindowRecord` is the record's 156 bytes, and `ClassicWindowDefinition`
the frames measured for each procID; `ClassicWindowTests` checks both against
the capture. The capture gives the structure regions' boxes, not their shapes.
`StandardWindowDefinition`, which Carbon's window classes use, keeps its own
frames.

`WindowManager` follows the capture too: hiding the front window puts it
behind the next one, an active window sent behind stops being active,
`beginUpdate` narrows the visible region and leaves the clip region, `showHide`
shows or hides a window where it is, and a moved window takes its update
region with it.

## QuickDraw drawing

`QuickDrawDrawingCapture.c` draws in a port of its own over a 64 by 32 pixel
bitmap in memory, never the screen, and prints the bitmap's rows after filling,
erasing and painting with ports whose bounds and port rectangle are moved about,
ovals, round rectangles, arcs, lines, frames, regions, the pattern modes,
`ScrollRect` and `BitMapToRegion`. It ran from the Finder on Mac OS 9.2.2 in
UTM. It writes `QDDraw.txt`, kept here as
`QuickDrawDrawing-macos-9.2.2-ppc.txt` (CR line endings).

- Patterns repeated from the origin of the port's local coordinates, not from
  the corner of its bitmap or of its port rectangle.
- A line was drawn from its upper end, whichever end it started at, by a fixed
  point slope: a steep line has one pixel a row, where it crosses the middle of
  the row; a shallow line has, in each row, the pixels from where it crosses
  the middle of the row above to where it crosses the middle of this one. A
  line leaning left mirrored one leaning right. The pen hangs below and to the
  right. Exact diagonals leaning left were not drawn.
- `ScrollRect` was not limited by the port rectangle: with it shrunk, all of
  the rectangle given still scrolled, within the bitmap, clipRgn and visRgn.
  Nor was other drawing, measured later under CopyBits below.

`DrawingCaptureTests` makes the probe's calls through libQuickDraw and compares
every line. Five pictures still differ, 51 pixels in all, and the test lists
them: a 9 by 51 oval; filled and framed round rectangles with 16 by 10
corners; and `PaintArc` where an arc's angles end.

## Polygons and mapping

`PolygonCapture.c` records polygons with `OpenPoly`, draws them, looks at the
pen while `OpenPoly` and `OpenRgn` are open, and calls `MapPt`, `ScalePt`,
`MapRect`, `MapPoly` and `MapRgn`. It draws only in a port of its own over a
bitmap in memory. It ran from the Finder on Mac OS 9.2.2 in UTM. It writes
`Polygon.txt`, kept here as `Polygon-macos-9.2.2-ppc.txt` (CR line endings).

- `OpenPoly` and `OpenRgn` hid the pen (pnVis -1) and marked polySave or
  rgnSave; closing showed it again. After `ShowPen` lines drew as usual, and
  were still recorded.
- With the pen hidden nothing was drawn: `PaintPoly` and `FillPoly` left no
  pixel.
- A polygon held the start of its first line and the end of each. `MoveTo` and
  rectangle calls added nothing; a polygon without a line had no points and an
  empty box.
- `PaintPoly` filled what recording the same lines as a region gave, closing
  an open polygon. Each edge bounded a row at a point on the fixed point slope
  `LineTo` uses: a shallow edge at the far end of the line's run in that row;
  a steep one at the line's pixel there, or, leaning right, at the next row's.
- `FramePoly` left the pen at the polygon's last point.
- `MapPt` rounded halves away from zero, and took an empty source as 1 wide or
  high. `ScalePt` gave at least 1 for a positive size and 0 otherwise, and did
  nothing for an empty source. `MapRect` and `MapRgn` mapped corners.
  `MapPoly` did nothing if either rectangle was empty.

`PolygonCaptureTests` makes the probe's calls through libQuickDraw and compares
every line. Twelve differ, all mapping into an inverted rectangle.

## CopyBits

`CopyBitsCapture.c` copies between black and white bitmaps of its own with
`CopyBits` and `CopyMask`: the transfer modes, scaling, clipping, masks, the
port's colors, a hidden pen and overlapping copies. It ran from the Finder on
Mac OS 9.2.2 in UTM. It writes `CopyBits.txt`, kept here as
`CopyBits-macos-9.2.2-ppc.txt` (CR line endings).

- Along each axis, with the source's length over the destination's in 16.16
  fixed point: shrinking, a destination pixel was set if any source pixel it
  covered was, counting from half a source pixel in; stretching, it took the
  source pixel just under half a destination pixel in. `CopyMask` scaled its
  source and mask the same way.
- Drawing was not limited by the port rectangle: `CopyBits` and `PaintRect`
  drew past a shrunk one, within the bitmap, visRgn and clipRgn.
- A destination with the port's pixels, even through a copy of its `BitMap`,
  was clipped by the port's regions and left alone with the pen hidden.
  Another bitmap was neither.
- In a black and white port, white copied as white and every other color as
  black.
- A copy within one bitmap read the source as it was before.
- A source rectangle reaching outside its bitmap copied the memory there.

`CopyBitsCaptureTests` makes the probe's calls through libQuickDraw and
compares every line. The two with a source outside its bitmap differ: Graphite
leaves the destination there.

## Text

`TextCapture.c` records `GetFontInfo`, `CharWidth`, `StringWidth`, `TextWidth`
and `MeasureText`, and what `DrawChar`, `DrawString` and `DrawText` draw: every
style, the text modes, `SpaceExtra`, `CharExtra` and sizes the font has not. It
draws in a font of its own, `GraphiteProbe`, a `FOND` and a 12 point `NFNT` in
`TextCapture.r`, so none of Apple's fonts is needed to draw the same again. It
ran from the Finder on Mac OS 9.2.2 in UTM. It writes `Text.txt`, kept here as
`Text-macos-9.2.2-ppc.txt` (CR line endings).

- Bold drew the glyphs twice a pixel apart; italic moved a row a pixel right
  for every two above the baseline, rounding down below it. Bold, extend and
  outline widened a character by a pixel, shadow by two, outline with shadow by
  three, and condense narrowed it by one. Italic and underline widened nothing,
  and `GetFontInfo`'s `widMax` followed the same sums.
- Underline was a row below the baseline, left out beside the pixels of
  descenders, before and after the italic slant; with outline or shadow it
  started a pixel left of the pen.
- Outline and shadow surrounded the glyphs by one pixel up and left and one,
  two or three down and right, and left the glyphs themselves white.
- A character the font lacks drew its missing symbol; a carriage return had no
  width.
- `srcCopy` and the `not` modes drew the whole cell, from the pen over the
  advance, or as far as the last glyph reached past it.
- `SpaceExtra` was summed in fixed point: widths dropped the fraction, and
  drawing started from half a pixel. `CharExtra` did nothing in a `GrafPort`.
- A size the font lacked was the 12 point strike, styled first, stretched by
  the ratio of the sizes in 16.16 fixed point, as `CopyBits` stretches.
  Metrics rounded halves up; widths dropped the fraction.
- The pen's pattern, mode and size and the background pattern did nothing; a
  hidden pen drew nothing and moved all the same; an open region recorded
  nothing.

`TextCaptureTests` makes the probe's calls through libQuickDraw and compares
every line. Three differ: a pixel at the right edge of bold condensed text, and
a few pixels of the two pictures shrunk to 9 points.

## GWorlds

`GWorldCapture.c` records what `NewGWorld` makes at every depth (the port,
pixel map, color table and device), rowBytes for a range of widths, its flags
and errors, `SetGWorld` and `SetPort`, the `LockPixels` calls, drawing and the
color calls in a world, `CopyBits` between every pair of depths and
`UpdateGWorld`. It ran from the Finder on Mac OS 9.2.2 in UTM, with a screen 32
bits deep. It writes `GWorld.txt`, kept here as `GWorld-macos-9.2.2-ppc.txt`
(CR line endings).

- A row was its pixels rounded up to a long, four bytes more, rounded up to 16.
  The pixel map's rowBytes had its high bit set.
- The port was a `CGrafPort`: portVersion `0xC001`, pnLocHFrac `0x8000`. An
  indexed world's color table had the depth as its seed, flags `0x8000` and
  zero entry values; a direct world's had a size of 0.
- A depth of 3 gave `cDepthErr` (-157); -1, empty bounds and `noNewDevice`
  without a device gave `paramErr`. 24 made a world of the screen's depth, as 0
  did.
- `SetGWorld` of a world used the world's device, whatever was passed.
  `SetPort` left the device alone.
- `UpdateGWorld` returned flags saying what changed; a new size with neither
  `clipPix` nor `stretchPix` returned `stretchPix`.
- A color matched the table with each component cut to 4 bits, unless it was in
  the table exactly. A table of grays only matched by luminance.
- Where the foreground and background colors differed but had the same pixel
  value, the foreground drew as the inverse of that value.

`GWorldCaptureTests` makes the probe's calls through libQuickDraw and compares
every line, leaving out what differs by design: the pixel map's reserved long,
its baseAddr before `LockPixels`, and whether `UpdateGWorld` made a new world
or pixel map. 15 lines differ, and the test lists them: the main device and
what depths 0 and 24 make, as the screen here is 1 bit deep; the pixels
`UpdateGWorld` leaves with no flags or stretches with `stretchPix`; and the
flags it returns for smaller bounds.

## Utilities

`UtilitiesCapture.c` records `Random` from a range of seeds, `StuffHex`,
`PtToAngle` over rectangles of several shapes, `SlopeFromAngle` and where
`AngleFromSlope` changes its answer, and the Color Picker's conversions. It ran
from the Finder on Mac OS 9.2.2 in UTM. It writes `Utilities.txt`, kept here as
`Utilities-macos-9.2.2-ppc.txt` (CR line endings).

- `Random` stepped `randSeed`, taken as unsigned, by 16807 modulo 2^31 - 1, and
  gave 0 for a low word of `0x8000`.
- `StuffHex` left out a last character without a pair and refused nothing: a
  character up to `'9'`, or from `0x80`, gave its low four bits, any other those
  of its code plus 9.
- `AngleFromSlope` stayed with a degree until the slope was 501 past
  `SlopeFromAngle`'s, which from 73 degrees on was not quite the tangent in
  fixed point. `PtToAngle`'s answers all follow from that.
- `PtToAngle`'s center was the rectangle's sides added and shifted down. A
  point straight above or below it gave 0 or 180; then a rectangle without
  width gave 90 or 270, and one without height 180 or 0.
- `Fix2SmallFract` gave `0xFFFF` for 1 and above, and a negative number's low
  word.
- `RGB2HSL` and `RGB2HSV` rounded saturation to the nearest and hue down;
  converting back rounded each product to the nearest, so colors did not always
  survive the round trip.

`UtilitiesCaptureTests` makes the probe's calls through libQuickDraw and
compares every line but the slope calls', which are not QuickDraw's. All match.

## Window and menu tracking

`TrackingCapture.c` records what `TrackGoAway`, `DragWindow` and `MenuSelect`
do with a press and release of the mouse, into
`Tracking-macos-9.2.2-ppc.txt` (CR line endings). It needs someone, or
something, at the mouse: the front window's title says what to do at each of
its 12 steps. The button has to stay down while the pointer moves; drags too
quick for Mac OS to follow give a useless capture.

- `TrackGoAway` answers true where the button is released on the close box.
- `DragWindow` moves the window as far as the pointer moved. Released outside
  its limit rectangle, even by 14 pixels, the window stays where it was. A
  window behind comes to the front.
- A release on a dimmed item or outside the menus answers 0, and `MenuChoice`
  still names the menu, with the dimmed item's number or 0. A choice leaves
  the menu's title hilited.
- A click on a title leaves the menu open.
- Menu items are 16 pixels tall and a separator 6.

Not captured: a drag at the limit's edges, a rear window released outside the
limit (Graphite selects it), a drag with the Command key, and submenus.

## Apple event data

`AEDescLayoutCapture.c` dumps what the Apple Event Manager keeps in a
descriptor's data handle: lists, records and events, empty and filled, nested,
and after replacing and deleting. Programs that write that data themselves
depend on it; BBEdit Lite 6.1 builds the event that opens its untitled window
this way. It sends nothing, and writes `AEDescLayout.txt`. The output on Mac OS
9.2.2 is `AEDescLayout-macos-9.2.2-ppc.txt` (CR line endings). All values are
big-endian, and an item's data is padded to an even length that its size
doesn't count; the padding byte is whatever followed the data copied.

A list or record (type `list` or `reco`):

| Offset | Size | Contents |
|---|---|---|
| 0 | 4 | 0 |
| 4 | 4 | varies between runs of the same calls; leftover |
| 8 | 4 | offset of the first item, 24 |
| 12 | 4 | the descriptor's type (`optk` for an attribute got back) |
| 16 | 4 | item count |
| 20 | 4 | 0 |
| 24 | | items |

A list's item is its type, size and data; a record's is its keyword, type, size
and data. A list or record inside another is its count, a zero long and its
items: the outer 16 bytes are left out.

An event (type `aevt`):

| Offset | Size | Contents |
|---|---|---|
| 0 | 4 | 0 |
| 4 | 4 | leftover |
| 8 | 4 | offset of the first parameter |
| 12 | 4 | count of the attributes in the attribute list below |
| 16 | 4 | parameter count |
| 20 | 30 | zero, through offset 49 |
| 50 | 4 | event class |
| 54 | 4 | event ID |
| 58 | 4 | return ID |
| 62 | | target address: type, size, data |
| | 4 | `aevt` |
| | 4 | the words 1 and 1 |
| | | attributes: keyword, type, size, data |
| | 4 | `;;;;` |
| | | parameters: keyword, type, size, data |

- The transaction ID is a listed attribute, and is left out when it is
  `kAnyTransactionID`. With no target, the address has size 0 and a type that
  is not meaningful.
- `AEGetAttributeDesc` for a keyword that isn't there gave -1701 and left the
  result typeNull with a nil handle.
- A duplicate has the same bytes.

`DescriptorClassicDataTests` builds the same lists, records and events with
`Descriptor.classicData()` and compares them byte for byte, apart from the
leftover long and padding byte. The null-target event is not compared: its
target type is not meaningful.

## Object specifiers

`ObjectSpecifierCapture.c` builds object specifiers with `CreateObjSpecifier`
and dumps their data handles; BBEdit Lite 6.1 builds the first one, every text
window. The output is `ObjectSpecifier-macos-9.2.2-ppc.txt` (CR line endings).

- A specifier is typed `'obj '`. Its data is the number of items, a zero and
  the items `want`, `from`, `form` and `seld`, in that order, laid out as a
  record's items: a record without its header. A specifier inside another is
  the same bytes.
- `form` is typed `'enum'`, and a null container is a `'null'` item of no
  length.
- Coercing a specifier to a record gives a record's header that still names
  `'obj '`. `AECountItems` refuses the specifier itself with -1704.
- With `disposeInputs` false both inputs are left as they were. With it true,
  the key data was disposed of; a container of type `'long'` was left.

`Descriptor.objectSpecifier(desiredClass:container:keyForm:keyData:)` builds
one, and `ObjectSpecifierTests` compares its bytes with the capture.

## Window frames

`WindowFrameCapture.c` draws a zoomable document window with a close box
(procID 8, as BBEdit Lite 6.1 opens) and its two scroll bars on a 32-bit
screen, and reads the screen back: two sizes, each active with the bars
highlighted 254, with nothing to scroll, at two thumb positions, and
inactive. The output is `WindowFrame-macos-9.2.2-ppc.txt` (CR line endings):
each picture's structure and content boxes, then a line of `count*rrggbb`
runs per row of pixels, from two pixels outside the structure.

- The structure is 22 pixels above the content, 6 left and 7 right and below,
  as the window record capture found.
- The pictures include what was behind the window where the structure box
  does not cover it, and its shadow.
- The VM keeps both scroll arrows together at the end of each bar.
- `PlatinumDocumentFrame` and `PlatinumScrollBar` draw all ten pictures pixel
  for pixel (`WindowFrameDrawingTests`), apart from the title's text, which is
  in Charcoal.
- A horizontal scroll bar was a vertical one on its side, and the edges of the
  frame repeated along their length.
- Not captured: a window without a close or zoom box, pressed boxes and parts,
  an active bar highlighted 255, a proportional thumb, how wide a break a title
  gets in the stripes (56 pixels for "untitled"), and where a thumb goes when
  its place isn't a whole pixel.

## Control records

`ControlRecordCapture.c` makes two scroll bars in a window of its own, the
first invisible with an empty rectangle as BBEdit Lite 6.1 makes its window's,
and prints the record's field offsets, then each record and the head of the
window's control list after `NewControl`, `ShowControl`, `HideControl`,
`HiliteControl`, the value and range calls, `MoveControl`, `SizeControl`,
`SetControlTitle` and `DisposeControl`, and the part `TestControl` found down
the middle of the bar. It ran from the Finder on Mac OS 9.2.2 in UTM. Its
output is `ControlRecord-macos-9.2.2-ppc.txt` (CR line endings).

- The record is 296 bytes as a C structure: nextControl at 0, contrlOwner 4,
  contrlRect 8, contrlVis 16, contrlHilite 17, contrlValue 18, contrlMin 20,
  contrlMax 22, contrlDefProc 24, contrlData 28, contrlAction 32, contrlRfCon
  36, contrlTitle 40. Its handle held 40 bytes and the title with its length.
- The window's controlList was the newest control, linked by nextControl to
  older ones. `DisposeControl` unlinked its control.
- A visible control's contrlVis was 255. A new control had hilite 0, a
  defProc handle with a zero high byte, a data handle and no action.
- Changing the minimum or maximum moved the value into the range. With the
  maximum below the minimum, the value went to the maximum.
- `MoveControl` and `SizeControl` changed an invisible control's rectangle.
- A bar highlighted 254 or 255, or whose maximum did not exceed its minimum,
  had no part anywhere.
- Both arrows were at the bottom of the vertical bar, up above down: a 200
  pixel bar had page and thumb through its first 169 pixels, then 16 for the
  up arrow and 15 for the down arrow. Mac OS 9 lets the user choose where the
  arrows go, and `StandardControlDefinition` keeps one at each end.

`GuestControlRecord` is the record's bytes, and `GuestControlRecordTests`
replays the offsets, the values and the rectangles. Parts and drawing are not
replayed.

## Activate events

Three probes show which Window Manager calls bring activate events. Each has
BBEdit Lite 6.1's SIZE flags for the events it gets, ran from the Finder on Mac
OS 9.2.2 in UTM, and writes a line per step with the front window and each
window's hilited, then a line per event. Their outputs (CR line endings) are
`ActivateEvents-`, `FirstWindow-` and `LaunchSequence-macos-9.2.2-ppc.txt`.

`ActivateEventCapture.c` makes and orders two windows:

- `ShowWindow` or `NewWindow` of a new front window, `SelectWindow`,
  `HideWindow` of the front window and `DisposeWindow` of it brought activate
  events: the window going inactive first, then the one becoming active, both
  before update events. A disposed window got none.
- `ShowHide`, `HiliteWindow`, `SendBehind` of a window already behind and
  `BringToFront` brought none, and neither did `SelectWindow` of the highlighted
  front window.
- A window selected and deselected between two event calls was told nothing.
- `GetNextEvent` with `updateMask` left the activate events waiting.
- `SelectWindow` of a hidden window, with no other shown, highlighted it and
  brought its activate event.
- A window shown with `ShowHide` before the program's first event call was
  highlighted once the program asked for events, with no activate event.

`FirstWindowCapture.c` shows a window as BBEdit shows its untitled one
(invisible, `SendBehind` nil, `HiliteWindow` false, `ShowHide` true) after the
program has been in its event loop:

- It stayed unhighlighted, with only an update event.
- `SelectWindow` of the front window, unhighlighted, brought its activate event.

`LaunchSequenceCapture.c` makes the event calls BBEdit makes before that
window, with their masks and sleep, and `GetNextEvent` with `activMask` after
it, as BBEdit does. There was no activate event, and the window stayed
unhighlighted. BBEdit's window is active on the same system, so something of
BBEdit's launch is not reproduced here.

Graphite has no event queue, so nothing here replays these: swift-pef's
`GuestActivateEventTests` follows them.

## QuickDraw color, masks and pictures

Four programs share `ProbeLog.h`, which writes one line per case, ending in CR,
to a text file next to the application. Each refuses to run if its file is
already there.

| Program | File | What it records |
| --- | --- | --- |
| `MaskCapture.c` | `Mask.txt` | `SeedFill`, `CalcMask`, their color forms, `CopyDeepMask` and the mask table |
| `ColorManagerCapture.c` | `ColorManager.txt` | color tables and the Color Manager, color ports, pixel maps and patterns, graphics devices and palettes |
| `PictureRecordCapture.c` | `PictureRecord.txt` | what `OpenPicture` records, and what a port's procedures are called with |
| `PictInfoCapture.c` | `PictInfo.txt` | what the Picture Utilities report |

The checked-in `ColorManager` capture is of two runs: the screen was 32 bits
deep, and the lines from `main device` on come from a run of the device and
palette cases alone, after a run of the whole program stopped in them.
`libQuickDraw` has what differs from these in
`Tools/quickdraw-abi/README.md`.

## Memory, resources, aliases and collections

`ManagersCapture.c` is one program for two systems: built here (with
`PROBE_CLASSIC`) it makes the Memory, Resource, Alias and Collection Managers'
calls and writes `Managers.txt` on the startup volume; built for Mac OS X it
makes the same calls through Carbon, and the Folder and Scrap Managers' and the
resource chain's besides, and prints. Retro68's headers leave out the Collection
Manager and some of the Alias Manager, so the program declares what it calls,
and links `CollectionsLib`. It works on a file it makes in the temporary items
folder ("ManagersProbe") and deletes. It ran from the Finder on Mac OS 9.2.2 in
UTM; its output is `Managers-macos-9.2.2-ppc.txt` (CR line endings). Mac OS X
10.5.8's answers are `../Carbon/Managers-macos-10.5.8-ppc.txt`, and what differs
between the two is listed in [that folder's README](../Carbon/README.md).

- `EmptyHandle` and `ReallocateHandle` on a locked handle fail with -112
  (`memPurErr`). An emptied handle's size is 0, with -109 (`nilHandleErr`).
- A resource just added leaves its file's attributes 0x60 (map changed, compact
  needed), and `UpdateResFile` clears them.
- `ReadPartialResource` and `WritePartialResource` past a resource's end report
  no error. `SetResourceSize` reports none either, and
  `GetResourceSizeOnDisk` goes on answering the size before it, even after
  `UpdateResFile`; a byte written past the old end reads back.
- `SetResPurge` leaves `ResError` as it was.
- An alias's zone name is "*". `ResolveAlias` on an item that was renamed
  reports the alias changed and has brought it up to date: `UpdateAlias`
  afterwards reports no change. For an item that was deleted `ResolveAlias`
  fails with -43 and still gives the specification of where it was, and
  `MatchAlias` fails with -43 and a count of 1.
- `GetCollectionItem` copies as many bytes as the size passed in allows, none
  for a size of 0, and returns the item's size; with no size at all it copies
  them all.
- A locked item can't be replaced (-5750) but can be removed, by tag and ID or
  by index.
- A flattened collection is, big-endian: the version 0x00010000, the default
  attributes and the number of items; for each item its tag, ID, attributes and
  the offset of its bytes within the data; the length of the data; then for
  each item its size and its bytes, padded to an even count (the pad byte is
  whatever was there). Items that aren't persistent are left out.

## The Font Manager

`FontManagerCapture.c` is, like `ManagersCapture.c`, one program for two
systems: built here (with `PROBE_CLASSIC`) it makes the calls QuickDraw makes
of the Font Manager (`RealFont`, `FMSwapFont`, `FontMetrics`, `OutlineMetrics`,
`IsOutline` and the outline and fractional-width switches) in a window's port
and writes `FontManager.txt` on the startup volume; built for Mac OS X it makes
those and Carbon's own (the font iterators, tables, containers and
generations) and prints. Retro68's headers name some of `FMOutput`'s fields
otherwise and leave out `GetDefFontSize`, `GetAppFont` and `GetSysFont`, which
the program takes from the low-memory globals. It ran from the Finder on Mac OS
9.2.2 in UTM; its output is `FontManager-macos-9.2.2-ppc.txt` (CR line
endings). Mac OS X 10.5.8's answers are
`../Carbon/FontManager-macos-10.5.8-ppc.txt`, and what they show, and where
the two systems differ, is in [that folder's README](../Carbon/README.md).
