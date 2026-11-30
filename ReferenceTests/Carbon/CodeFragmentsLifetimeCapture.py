#!/usr/bin/env python
"""Probe Code Fragment Manager load flags, private copies and stale connections."""
import ctypes
import sys

if ctypes.sizeof(ctypes.c_void_p) != 4:
    raise RuntimeError('This probe requires a 32-bit Carbon process')
carbon = ctypes.CDLL('/System/Library/Frameworks/CoreServices.framework/'
                     'Frameworks/CarbonCore.framework/CarbonCore')
ptr = ctypes.c_void_p
short = ctypes.c_int16
long = ctypes.c_int32


def function(name, args):
    value = getattr(carbon, name)
    value.argtypes = args
    value.restype = short
    return value

load = function('GetSharedLibrary', [ctypes.c_char_p, ctypes.c_uint32, ctypes.c_uint32,
                                    ctypes.POINTER(ptr), ctypes.POINTER(ptr), ptr])
count_symbols = function('CountSymbols', [ptr, ctypes.POINTER(long)])
close = function('CloseConnection', [ctypes.POINTER(ptr)])


def pascal(value):
    return chr(len(value)) + value


def open_library(name, flag):
    conn, main = ptr(), ptr()
    message = ctypes.create_string_buffer(256)
    status = load(pascal(name), 0x70777063, flag, ctypes.byref(conn), ctypes.byref(main), message)
    return status, conn


def count(conn):
    value = long()
    return count_symbols(conn, ctypes.byref(value))


def release(conn):
    return close(ctypes.byref(conn))

for flag in range(0, 9):
    status, conn = open_library('CarbonLib', flag)
    print 'flag', flag, status
    if status == 0:
        release(conn)

shared_a, shared_b = open_library('CarbonLib', 1)[1], None
print 'shared_open', int(bool(shared_a.value))
status, private_a = open_library('CarbonLib', 5)
print 'private_after_shared', status, 'distinct', int(private_a.value != shared_a.value)
status, private_b = open_library('CarbonLib', 5)
print 'private_again', status, 'distinct_from_private', int(private_b.value != private_a.value)
status, shared_again = open_library('CarbonLib', 1)
print 'shared_again', status, 'same_as_shared', int(shared_again.value == shared_a.value)
print 'private_count', count(private_a)
stale = ptr(private_a.value)
print 'close_private', release(private_a)
print 'private_cleared', int(not private_a.value)
if 'stale' in sys.argv[1:]:
    # Using a closed connection kills the process on 10.5.8; run by name.
    print 'count_stale_private', count(stale)
    print 'close_stale_private', release(stale)
print 'shared_after_private_close', count(shared_a)
print 'other_private_after_close', count(private_b)
print 'close_shared_first', release(shared_a)
print 'shared_again_after_first_close', count(shared_again)
print 'other_private_still', count(private_b)
print 'close_shared_second', release(shared_again)
print 'close_other_private', release(private_b)

status, private_first = open_library('CarbonLib', 5)
print 'private_first', status
status, shared_after = open_library('CarbonLib', 1)
print 'shared_after_private_first', status, 'distinct', int(shared_after.value != private_first.value)
release(private_first)
release(shared_after)

if 'garbage' in sys.argv[1:]:
    print 'null_connection_count', count(ptr(0))
    print 'garbage_connection_count', count(ptr(0x12345678))


def ids(sequence):
    held = []
    names = {}
    out = []
    for flag in sequence:
        status, conn = open_library('CarbonLib', flag)
        key = conn.value
        label = names.setdefault(key, 'c' + str(len(names)))
        out.append('%d:%s' % (flag, label if status == 0 else str(status)))
        held.append(conn)
    for conn in held:
        release(conn)
    print ' '.join(out)

for seq in ([1, 1], [1, 1, 1], [1, 5, 1], [1, 5, 5, 1], [5, 1, 1], [5, 5], [5, 1, 5, 1], [1, 5, 1, 1]):
    ids(seq)


def shared_after_original_closed():
    """A flag-1 load after the shared connection that a private copy was made
    from has closed, while that copy is still open."""
    shared = open_library('CarbonLib', 1)[1]
    status, copy = open_library('CarbonLib', 5)
    copy_value = copy.value
    print 'original_closed_copy', status
    print 'original_closed_close', release(shared)
    status, again = open_library('CarbonLib', 1)
    print 'original_closed_shared', status, 'same_as_copy', int(again.value == copy_value)
    if status == 0:
        release(again)
    release(copy)

shared_after_original_closed()
