#!/usr/bin/env python3
"""Build a disk image that Mac OS 9 mounts as a second IDE drive under QEMU.

Mac OS 9 in QEMU's mac99 machine did not mount USB disk images, and it does
not mount an IDE disk that has no driver partitions. This copies the
partition map and driver partitions from the VM's own system disk (a qcow2
image made by Drive Setup), adds one HFS partition after them, formats it
with Retro68's hformat and copies MacBinary applications onto it with hcopy.

    MakeIDEDisk.py SYSTEM.qcow2 OUTPUT.img VOLUME_NAME APP.bin...

Retro68's toolchain `bin` folder must be on PATH. Read results back with
`hmount OUTPUT.img 1` and `hcopy -r :File.txt out.txt` after shutting the
VM down.
"""
import struct
import subprocess
import sys

BLOCK = 512


class Qcow2:
    """Reads a guest range of an uncompressed, unencrypted qcow2 image."""

    def __init__(self, path):
        self.file = open(path, 'rb')
        header = self.file.read(48)
        if header[:4] != b'QFI\xfb':
            raise ValueError('not a qcow2 image')
        self.cluster_size = 1 << struct.unpack('>I', header[20:24])[0]
        encryption, l1_size, l1_offset = struct.unpack('>IIQ', header[32:48])
        if encryption:
            raise ValueError('encrypted qcow2 images are not supported')
        self.file.seek(l1_offset)
        self.l1 = struct.unpack('>%dQ' % l1_size, self.file.read(8 * l1_size))
        self.l2_entries = self.cluster_size // 8

    def read(self, offset, length):
        out = bytearray()
        while length > 0:
            cluster, within = divmod(offset, self.cluster_size)
            count = min(length, self.cluster_size - within)
            data = bytes(count)
            l2_table = self.l1[cluster // self.l2_entries] & 0x00FFFFFFFFFFFE00
            if l2_table:
                self.file.seek(l2_table + 8 * (cluster % self.l2_entries))
                entry = struct.unpack('>Q', self.file.read(8))[0]
                if (entry >> 62) & 1:
                    raise ValueError('compressed qcow2 clusters are not supported')
                host = entry & 0x00FFFFFFFFFFFE00
                if host:
                    self.file.seek(host + within)
                    data = self.file.read(count)
            out += data
            offset += count
            length -= count
        return bytes(out)


def driver_blocks(system):
    """Blocks up to the first HFS partition, and the map entries before it."""
    entries = []
    for index in range(1, 64):
        entry = system.read(BLOCK * index, BLOCK)
        if entry[:2] != b'PM':
            break
        start = struct.unpack('>I', entry[8:12])[0]
        kind = entry[48:80].split(b'\0')[0]
        if kind == b'Apple_HFS':
            return start, entries
        entries.append(index)
    raise ValueError('no Apple_HFS partition in the system disk')


def main(arguments):
    if len(arguments) < 4:
        sys.exit(__doc__)
    system_path, output, volume, apps = arguments[0], arguments[1], arguments[2], arguments[3:]
    system = Qcow2(system_path)
    if system.read(0, 2) != b'ER':
        raise ValueError('the system disk has no Apple partition map')
    hfs_start, kept = driver_blocks(system)
    hfs_count = 16384  # 8 MiB
    total = hfs_start + hfs_count
    image = bytearray(system.read(0, hfs_start * BLOCK))
    struct.pack_into('>I', image, 4, total)
    count = len(kept) + 1
    for index in kept:
        struct.pack_into('>I', image, BLOCK * index + 4, count)
    for index in range(count, 64):
        image[BLOCK * index:BLOCK * (index + 1)] = bytes(BLOCK)
    entry = bytearray(BLOCK)
    struct.pack_into('>2sHIII32s32sIII', entry, 0, b'PM', 0, count, hfs_start, hfs_count,
                     volume.encode('mac_roman'), b'Apple_HFS', 0, hfs_count, 0x4000037F)
    image[BLOCK * count:BLOCK * (count + 1)] = entry
    image += bytes(hfs_count * BLOCK)
    with open(output, 'wb') as file:
        file.write(image)
    subprocess.check_call(['hformat', '-l', volume, output, '1'])
    try:
        for app in apps:
            subprocess.check_call(['hcopy', '-m', app, ':'])
        subprocess.check_call(['hls', '-l'])
    finally:
        subprocess.call(['humount'])


if __name__ == '__main__':
    main(sys.argv[1:])
