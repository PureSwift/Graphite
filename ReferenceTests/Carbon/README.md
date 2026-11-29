# CarbonCore reference capture

`EqualString-macos-10.5.8-ppc.bin` was captured on a PowerPC iBook G4 running
Mac OS X 10.5.8 (build 9L31a), using the system's 32-bit Python 2.5.1 and
CarbonCore's `EqualString` through ctypes. It contains the `GEQ1` matrix
described in the [Retro68 reference workflow](../Retro68/README.md). It is an
OS X Carbon reference, not a capture from Classic Mac OS 9.

SHA-256: `81cfed0c4bc3deb1d4bc2d02f82ef9ecb32e781fefa42344c73b1dcc4af91559`

To reproduce on a 32-bit-capable PowerPC Mac, run
`/usr/bin/python EqualStringCapture.py > EqualString.bin`. Record the OS build,
architecture, and Python version with any new capture. The Graphite test
`TextUtilitiesTests/capturedCarbonResults()` uses the checked-in capture by
default. Set `GRAPHITE_EQUALSTRING_CAPTURE` to compare another capture.

`EqualStringLengths.py` captures the multi-byte and length cases checked by
`TextUtilitiesTests/carbonLengthReference()`; its output is ordered by the
cases in that script and the same four sensitivity modes.
