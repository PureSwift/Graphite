#!/usr/bin/env python
"""Probe Code Fragment Manager results on 32-bit PowerPC CarbonCore."""
import ctypes

if ctypes.sizeof(ctypes.c_void_p) != 4:
    raise RuntimeError('This probe requires a 32-bit Carbon process')
carbon = ctypes.CDLL('/System/Library/Frameworks/CoreServices.framework/'
                     'Frameworks/CarbonCore.framework/CarbonCore')
ptr = ctypes.c_void_p
short = ctypes.c_int16
long = ctypes.c_int32
ubyte = ctypes.c_ubyte

def function(name, args):
    value = getattr(carbon, name)
    value.argtypes = args
    value.restype = short
    return value

load = function('GetSharedLibrary', [ctypes.c_char_p, ctypes.c_uint32, ctypes.c_uint32,
                                    ctypes.POINTER(ptr), ctypes.POINTER(ptr), ptr])
count_symbols = function('CountSymbols', [ptr, ctypes.POINTER(long)])
indexed = function('GetIndSymbol', [ptr, long, ptr, ctypes.POINTER(ptr), ctypes.POINTER(ubyte)])
find = function('FindSymbol', [ptr, ctypes.c_char_p, ctypes.POINTER(ptr), ctypes.POINTER(ubyte)])
close = function('CloseConnection', [ctypes.POINTER(ptr)])

def pascal(value):
    return chr(len(value)) + value

def open_library(name, flag):
    conn, main = ptr(), ptr()
    error_name = ctypes.create_string_buffer(256)
    status = load(pascal(name), 0x70777063, flag, ctypes.byref(conn),
                  ctypes.byref(main), error_name)
    return status, conn

status, connection = open_library('GraphiteMissingLibrary', 1)
print 'missing_library', status
status, connection = open_library('carbonlib', 1)
print 'lowercase_library', status
status, connection = open_library('CarbonLib', 2)
print 'find_flag', status
status, connection = open_library('CarbonLib', 99)
print 'invalid_flag', status
status, connection = open_library('CarbonLib', 1)
print 'carbon_library', status
if status != 0:
    raise RuntimeError('Cannot open CarbonLib')
count = long()
print 'count_status', count_symbols(connection, ctypes.byref(count))
print 'count_positive', int(count.value > 0)
for index in (0, 1, count.value, count.value + 1):
    name, address, symbol_class = ctypes.create_string_buffer(256), ptr(), ubyte()
    status = indexed(connection, index, name, ctypes.byref(address), ctypes.byref(symbol_class))
    label = {0: 'zero', 1: 'first', count.value: 'last', count.value + 1: 'past_last'}[index]
    print 'index_' + label, status
for symbol in ('EqualString', 'equalstring', 'GraphiteMissingSymbol'):
    address, symbol_class = ptr(), ubyte()
    status = find(connection, pascal(symbol), ctypes.byref(address), ctypes.byref(symbol_class))
    print 'find_' + symbol, status
second_status, second_connection = open_library('CarbonLib', 1)
print 'second_reference', second_status
print 'same_connection', int(connection.value == second_connection.value)
print 'close', close(ctypes.byref(connection))
print 'close_cleared', int(not connection.value)
print 'second_still_valid', count_symbols(second_connection, ctypes.byref(count))
print 'close_second', close(ctypes.byref(second_connection))
