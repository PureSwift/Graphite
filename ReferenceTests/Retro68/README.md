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

Set `GRAPHITE_EQUALSTRING_CAPTURE` to the absolute path of the captured data
fork and run `TextUtilitiesTests/capturedClassicMacResults()` in Xcode, or:

```sh
GRAPHITE_EQUALSTRING_CAPTURE=/absolute/path/EqualString.bin swift test --filter capturedClassicMacResults
```

The test rejects truncated or unknown files and reports each differing byte
pair. Without the environment variable it does not perform a reference check.
The capture covers all one-byte pairs, including NUL, with each combination of
case and diacritic sensitivity. Multi-byte length behavior has local tests but
still needs an independently captured reference.

Format `GEQ1` is four ASCII magic bytes followed by four matrices in mode order
`caseSensitive * 2 + diacriticSensitive`. Each matrix contains 256 rows in
first-byte order, each row 32 bytes. The bit `secondByte % 8` in byte
`secondByte / 8` is one when EqualString returned true.
