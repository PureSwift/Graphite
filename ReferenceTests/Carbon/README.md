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
output on the same Mac OS X 10.5.8 iBook is `PEFFragments-macos-10.5.8-ppc.txt`.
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
- Loading the same memory fragment twice, even under one name, produces two
  distinct connections; memory fragments are not shared by name.
- Real Retro68 output imports `InterfaceLib`, which does not exist on OS X, so
  such libraries fail with -2804 here. The Retro68 `MakePEF` writes no
  initializer or terminator, only exports and a main entry.
