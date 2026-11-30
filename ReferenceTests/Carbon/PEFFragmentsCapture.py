#!/usr/bin/env python
"""Probe Code Fragment Manager loading of hand-built PEF fragments.

Runs under the 32-bit Python 2.5 of PowerPC Mac OS X 10.5. The fragments are
assembled here (no compiler is needed) and loaded from memory with
GetMemFragment. Pass `dump` to write the fragments to the working directory
instead of loading them.
"""
import struct
import sys


def s32(value):
    value &= 0xFFFFFFFF
    if value & 0x80000000:
        return value - (1 << 32)
    return value


def hash_word(name):
    """PEFComputeHashWord, as implemented by PEFKit's CFMHash."""
    value = 0
    for char in name:
        value = s32(s32(s32(value << 1) - (value >> 16)) ^ ord(char))
    folded = value & 0xFFFFFFFF
    return (len(name) << 16) | ((folded ^ (folded >> 16)) & 0xFFFF)


def build_pef(init=None, term=False, imports=(), exports=(), arch='pwpc', tag='Joy!',
              import_class=2, main=False):
    """Builds a PEF container.

    init: None, or the OSErr the initializer returns (`li r3,N; blr`).
    imports: [(library, weak_library, [(symbol, weak_symbol)])].
    exports: [name], each a four-byte data symbol in the data section.
    """
    # Code: initializer at 0, terminator at 8.
    li = 0x38600000
    if init == 'trap':
        li = 0x00000000  # an illegal instruction: the process dies if it runs
    elif init:
        li |= init & 0xFFFF
    code = struct.pack('>IIII', li, 0x4E800020, 0x4E800020, 0x60000000)
    # Data: init and term transition vectors, one slot per import, export values.
    symbols = []
    for library in imports:
        symbols.extend(library[2])
    data = struct.pack('>IIII', 0, 0, 8, 0)
    data += '\0' * (4 * len(symbols))
    export_base = len(data)
    data += struct.pack('>I', 0xC0DE0000) * len(exports)
    data += '\0' * (-len(data) % 16)

    strings = ''
    def add_string(value):
        offset = len(strings_box[0])
        strings_box[0] += value + '\0'
        return offset
    strings_box = [strings]

    libraries = ''
    import_symbols = ''
    first = 0
    for name, weak_library, library_symbols in imports:
        options = 0x40 if weak_library else 0
        libraries += struct.pack('>IIIIIBBH', add_string(name), 0, 0,
                                 len(library_symbols), first, options, 0, 0)
        for symbol, weak_symbol in library_symbols:
            klass = import_class | (0x80 if weak_symbol else 0)
            import_symbols += struct.pack('>I', (klass << 24) | add_string(symbol))
        first += len(library_symbols)

    power = 2 if exports else 0
    entries = []
    for index, name in enumerate(exports):
        word = hash_word(name)
        slot = (word ^ (word >> power)) & ((1 << power) - 1)
        entries.append((slot, index, name, word))
    entries.sort()
    export_names = [(add_string(entry[2]), entry) for entry in entries]
    strings = strings_box[0]
    strings += '\0' * (-len(strings) % 4)

    slots = [0] * (1 << power)
    counts = {}
    firsts = {}
    for position, entry in enumerate(entries):
        counts[entry[0]] = counts.get(entry[0], 0) + 1
        firsts.setdefault(entry[0], position)
    for slot in counts:
        slots[slot] = (counts[slot] << 18) | firsts[slot]
    hash_table = ''.join([struct.pack('>I', value) for value in slots])
    keys = ''.join([struct.pack('>I', entry[3]) for entry in entries])
    exported = ''
    for name_offset, entry in export_names:
        exported += struct.pack('>IIh', (1 << 24) | name_offset,
                                export_base + 4 * entry[1], 1)

    relocations = [0x4600 | 1] + [0x6000 | index for index in range(len(symbols))]
    reloc_instructions = ''.join([struct.pack('>H', value) for value in relocations])
    reloc_header = struct.pack('>HHII', 1, 0, len(relocations), 0)

    fixed = 56
    import_offset = fixed
    reloc_header_offset = import_offset + len(libraries) + len(import_symbols)
    reloc_offset = reloc_header_offset + len(reloc_header)
    strings_offset = reloc_offset + len(reloc_instructions)
    hash_offset = strings_offset + len(strings)
    loader_header = struct.pack('>iIiIiIIIIIIIII',
        1 if main else -1, 0, 1 if init is not None else -1, 0, 1 if term else -1, 8,
        len(imports), len(symbols), 1, reloc_offset, strings_offset,
        hash_offset, power, len(exports))
    loader = (loader_header + libraries + import_symbols + reloc_header +
              reloc_instructions + strings + hash_table + keys + exported)

    code_offset = 40 + 3 * 28
    code_offset += -code_offset % 16
    data_offset = code_offset + len(code)
    loader_offset = data_offset + len(data)
    def section(kind, share, alignment, offset, size, in_memory):
        return struct.pack('>iIIIIIBBBB', -1, 0, in_memory, size, size, offset,
                           kind, share, alignment, 0)
    header = struct.pack('>4s4s4sIIIIIHHI', tag, 'peff', arch, 1, 0, 0, 0, 0, 3, 2, 0)
    body = header
    body += section(0, 4, 4, code_offset, len(code), len(code))
    body += section(1, 1, 4, data_offset, len(data), len(data))
    body += section(4, 4, 2, loader_offset, len(loader), len(loader))
    body += '\0' * (code_offset - len(body))
    return body + code + data + loader


FRAGMENTS = [
    ('ok', build_pef(init=0, term=True, exports=['Zeta', 'Alpha', 'Mid'])),
    ('no_init', build_pef(exports=['Only'])),
    ('init_nonzero', build_pef(init=0x1234, term=True, exports=['Only'])),
    ('init_negative', build_pef(init=-1, term=True, exports=['Only'])),
    ('strong_missing_library', build_pef(imports=[('GraphiteNoSuchLibrary', False, [('Foo', False)])])),
    ('strong_missing_symbol', build_pef(imports=[('CarbonLib', False, [('GraphiteMissingSymbol', False)])])),
    ('strong_present_symbol', build_pef(imports=[('CarbonLib', False, [('EqualString', False)])])),
    ('weak_missing_library', build_pef(imports=[('GraphiteNoSuchLibrary', True, [('Foo', False)])])),
    ('weak_missing_symbol', build_pef(imports=[('CarbonLib', False, [('GraphiteMissingSymbol', True)])])),
    ('init_trap', build_pef(init='trap', exports=['Only'])),
    ('missing_symbol_data_class', build_pef(
        imports=[('CarbonLib', False, [('GraphiteMissingSymbol', False)])], import_class=1)),
    ('missing_symbol_interfacelib', build_pef(
        imports=[('InterfaceLib', False, [('GraphiteMissingSymbol', False)])])),
    ('missing_symbol_system', build_pef(
        imports=[('System', False, [('GraphiteMissingSymbol', False)])])),
    ('with_main', build_pef(main=True, exports=['Only'])),
    ('bad_architecture', build_pef(arch='m68k')),
    ('bad_tag', build_pef(tag='Nope')),
]


def dump():
    for name, blob in FRAGMENTS:
        out = open(name + '.pef', 'wb')
        out.write(blob)
        out.close()


def pascal(value):
    return chr(len(value)) + value


def probe():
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

    load = function('GetMemFragment', [ptr, ctypes.c_uint32, ctypes.c_char_p, ctypes.c_uint32,
                                       ctypes.POINTER(ptr), ctypes.POINTER(ptr), ctypes.c_char_p])
    count_symbols = function('CountSymbols', [ptr, ctypes.POINTER(long)])
    indexed = function('GetIndSymbol', [ptr, long, ptr, ctypes.POINTER(ptr), ctypes.POINTER(ubyte)])
    find = function('FindSymbol', [ptr, ctypes.c_char_p, ctypes.POINTER(ptr), ctypes.POINTER(ubyte)])
    close = function('CloseConnection', [ctypes.POINTER(ptr)])
    shared = function('GetSharedLibrary', [ctypes.c_char_p, ctypes.c_uint32, ctypes.c_uint32,
                                          ctypes.POINTER(ptr), ctypes.POINTER(ptr), ctypes.c_char_p])
    keep = []
    disk = 'disk' in sys.argv[1:]
    if disk:
        import os
        import tempfile
        make_ref = function('FSPathMakeRef', [ctypes.c_char_p, ctypes.c_char_p, ctypes.c_void_p])
        catalog = function('FSGetCatalogInfo', [ctypes.c_char_p, ctypes.c_uint32, ctypes.c_void_p,
                                                ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p])
        load_disk = function('GetDiskFragment', [ctypes.c_char_p, ctypes.c_uint32, ctypes.c_uint32,
                                                 ctypes.c_char_p, ctypes.c_uint32,
                                                 ctypes.POINTER(ptr), ctypes.POINTER(ptr),
                                                 ctypes.c_char_p])
        scratch = tempfile.mkdtemp()

    def open_disk(blob, name):
        path = os.path.join(scratch, name + str(len(keep)) + '.pef')
        out = open(path, 'wb')
        out.write(blob)
        out.close()
        keep.append(path)
        ref = ctypes.create_string_buffer(80)
        spec = ctypes.create_string_buffer(70)
        if make_ref(path, ref, None) != 0:
            raise RuntimeError('FSPathMakeRef failed')
        if catalog(ref, 0, None, None, spec, None) != 0:
            raise RuntimeError('FSGetCatalogInfo failed')
        conn, main = ptr(), ptr()
        message = ctypes.create_string_buffer(256)
        status = load_disk(spec, 0, 0, pascal(name), 1,
                           ctypes.byref(conn), ctypes.byref(main), message)
        return status, conn, main, message

    def open_fragment(blob, name='GraphiteProbe'):
        if disk:
            return open_disk(blob, name)
        buffer = ctypes.create_string_buffer(blob, len(blob))
        keep.append(buffer)
        conn, main = ptr(), ptr()
        message = ctypes.create_string_buffer(256)
        status = load(ctypes.addressof(buffer), len(blob), pascal(name), 1,
                      ctypes.byref(conn), ctypes.byref(main), message)
        return status, conn, main, message

    import os
    for path in [a for a in sys.argv[1:] if a.startswith('/')]:
        extra = open(path, 'rb')
        FRAGMENTS.append((os.path.basename(path), extra.read()))
        extra.close()
    only = [a for a in sys.argv[1:] if a not in ('dump', 'disk') and not a.startswith('/')]
    if not only:
        only = [a for a in sys.argv[1:] if a.startswith('/')]
        only = [os.path.basename(a) for a in only]
    for label, blob in FRAGMENTS:
        if only and label not in only:
            continue
        if not only and label == 'init_trap':
            continue  # kills the process; request it by name
        status, conn, main, message = open_fragment(blob)
        print label, status, 'message', repr(message.raw[1:1 + ord(message.raw[0])])
        if status != 0:
            continue
        print label, 'main_null', int(not main.value)
        count = long()
        print label, 'count', count_symbols(conn, ctypes.byref(count)), count.value
        for index in range(count.value):
            name, address, klass = ctypes.create_string_buffer(256), ptr(), ubyte()
            result = indexed(conn, index, name, ctypes.byref(address), ctypes.byref(klass))
            print label, 'index', index, result, repr(name.raw[1:1 + ord(name.raw[0])]), klass.value
        for symbol in ('Zeta', 'Alpha', 'Mid', 'Only', 'alpha', 'Function'):
            address, klass = ptr(), ubyte()
            result = find(conn, pascal(symbol), ctypes.byref(address), ctypes.byref(klass))
            print label, 'find', symbol, result
        if label == 'ok':
            original = keep[-1]  # the buffer (or disk path) `conn` was loaded from
            status2, conn2, main2, message2 = open_fragment(blob)
            print label, 'duplicate_load', status2
            if status2 == 0:
                print label, 'duplicate_same_connection', int(conn.value == conn2.value)
                print label, 'duplicate_close', close(ctypes.byref(conn2))
            status3, conn3, main3, message3 = open_fragment(blob, 'GraphiteOther')
            print label, 'second_name_load', status3
            if status3 == 0:
                print label, 'second_name_same_connection', int(conn.value == conn3.value)
                print label, 'second_name_close', close(ctypes.byref(conn3))
            if not disk:
                # The same buffer again, rather than a copy of its bytes.
                same, main4 = ptr(), ptr()
                message4 = ctypes.create_string_buffer(256)
                status4 = load(ctypes.addressof(original), len(blob), pascal('GraphiteProbe'), 1,
                               ctypes.byref(same), ctypes.byref(main4), message4)
                print label, 'same_buffer_load', status4
                if status4 == 0:
                    print label, 'same_buffer_same_connection', int(conn.value == same.value)
                    print label, 'same_buffer_close', close(ctypes.byref(same))
            # Whether a loaded fragment's name is visible to GetSharedLibrary.
            found, main5 = ptr(), ptr()
            message5 = ctypes.create_string_buffer(256)
            status5 = shared(pascal('GraphiteProbe'), 0x70777063, 1,
                             ctypes.byref(found), ctypes.byref(main5), message5)
            print label, 'shared_lookup', status5
            if status5 == 0:
                print label, 'shared_lookup_same_connection', int(conn.value == found.value)
                print label, 'shared_lookup_close', close(ctypes.byref(found))
        print label, 'close', close(ctypes.byref(conn))
        print label, 'close_cleared', int(not conn.value)


if __name__ == '__main__':
    if 'dump' in sys.argv[1:]:
        dump()
    else:
        probe()
