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
