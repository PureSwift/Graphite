#!/usr/bin/env python
"""Capture 32-bit CarbonCore EqualString results as a GEQ1 byte matrix.

Compatible with the Python 2.5 supplied with Mac OS X 10.5. Write stdout to a
binary file and record the host system version and architecture separately.
"""
import ctypes
import sys

if ctypes.sizeof(ctypes.c_void_p) != 4:
    raise RuntimeError("EqualString requires a 32-bit Carbon process")

carbon = ctypes.CDLL('/System/Library/Frameworks/CoreServices.framework/'
                     'Frameworks/CarbonCore.framework/CarbonCore')
equal_string = carbon.EqualString
equal_string.argtypes = (ctypes.POINTER(ctypes.c_ubyte),
                         ctypes.POINTER(ctypes.c_ubyte),
                         ctypes.c_ubyte, ctypes.c_ubyte)
equal_string.restype = ctypes.c_ubyte

first = (ctypes.c_ubyte * 2)(1, 0)
second = (ctypes.c_ubyte * 2)(1, 0)
sys.stdout.write('GEQ1')
for mode in range(4):
    for a in range(256):
        first[1] = a
        row = [0] * 32
        for b in range(256):
            second[1] = b
            if equal_string(first, second, (mode & 2) != 0, (mode & 1) != 0):
                row[b // 8] |= 1 << (b % 8)
        sys.stdout.write(''.join(map(chr, row)))
