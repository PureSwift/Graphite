#!/usr/bin/env python
"""Capture EqualString length and embedded-zero cases on 32-bit Carbon."""
import ctypes
import sys

if ctypes.sizeof(ctypes.c_void_p) != 4:
    raise RuntimeError('EqualString requires a 32-bit Carbon process')
carbon = ctypes.CDLL('/System/Library/Frameworks/CoreServices.framework/'
                     'Frameworks/CarbonCore.framework/CarbonCore')
equal = carbon.EqualString
equal.argtypes = (ctypes.POINTER(ctypes.c_ubyte), ctypes.POINTER(ctypes.c_ubyte),
                  ctypes.c_ubyte, ctypes.c_ubyte)
equal.restype = ctypes.c_ubyte

def pascal(data):
    return (ctypes.c_ubyte * (len(data) + 1))(*([len(data)] + data))

cases = [([], []), ([], [0]), ([65, 0, 66], [65, 0, 67]),
         ([65, 0, 66], [97, 0, 98]), ([0, 65], [0, 97]),
         ([0, 65], [0]), ([0xAE], [65, 69]), ([0xA7], [115, 115]),
         ([65] * 255, [97] * 255), ([65] * 255, [65] * 254),
         ([65] * 254 + [0], [65] * 254 + [1]),
         ([0] * 255, [0] * 255)]
for a, b in cases:
    first, second = pascal(a), pascal(b)
    results = [str(int(bool(equal(first, second, bool(mode & 2), bool(mode & 1)))))
               for mode in range(4)]
    sys.stdout.write(''.join(results) + '\n')
