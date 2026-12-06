#!/usr/bin/env python3
"""m65sd: create and edit SD card images (.vhd) for the MEGA65 MiSTer core.

No dependencies beyond Python 3. Works on the images it creates and on
images of real MEGA65 SD cards (the first FAT32 partition is used; the
MEGA65 system partition, if any, is left alone). Only the root directory
is handled, which is where the MEGA65 looks for its files.

  m65sd.py create IMAGE [--size MB] [SOURCE ...]
        New image (default 512 MB) with the files of each SOURCE in its
        root directory. A SOURCE is a file, a folder (its files) or a .zip
        (its files), e.g. the "sdcard-files" of a MEGA65 release plus your
        MEGA65.ROM.
  m65sd.py ls IMAGE                     list the root directory
  m65sd.py add IMAGE SOURCE ...         add files (replacing same names)
  m65sd.py rm IMAGE NAME ...            delete files
  m65sd.py get IMAGE NAME [DEST]        copy a file out of the image
  m65sd.py footer IMAGE                 add a VHD footer if it is missing,
                                        so Windows can attach the image
  m65sd.py copy IMAGE NEW [--size MB]   new image (default 512 MB) with all
                                        the files of IMAGE (and its settings,
                                        sector 1), e.g. to shrink an 8 GB card
                                        image to 2 GB
  m65sd.py syspart IMAGE                add a MEGA65 system partition to an
                                        image that has none (images made by
                                        older versions of this tool)
  m65sd.py syspart IMAGE --slots N      add a system partition with N freeze
                                        slots (1 MB each), which the Freezer
                                        needs, at the end of the image

New images have a minimal MEGA65 system partition (type $41, the
"MEGA65SYS00" header and nothing else) in the gap before the FAT32
partition, as on a card set up by the MEGA65: the hypervisor of the
original MEGA65 only applies the settings of the configuration utility
(sector 1: PAL/NTSC and the rest) when it finds one.

Files are always stored in one contiguous block, which the MEGA65 needs to
mount D81 images. Names must fit 8.3 (they are upper-cased); longer names
are shortened (NAME~1.EXT) and the new name is printed.

The images get a fixed-disk VHD footer, so Windows can also attach them
(double click, or Disk Management > Action > Attach VHD).
"""
import io
import os
import struct
import sys
import time
import zipfile

SECTOR = 512
START = 2048        # first sector of the partition in new images
SYSPART = 2         # first sector of the system partition (after the MBR
                    # and the configuration sector, sector 1)
RESERVED = 32
NFATS = 2
EOC = 0x0FFFFFFF


# ---------------------------------------------------------------- names

def split_name(fname):
    base, dot, ext = fname.upper().rpartition('.')
    if not dot:
        base, ext = ext, ''
    return base, ext


def valid83(fname):
    base, ext = split_name(fname)
    ok = set('ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789$%\'-_@~`!(){}^#&')
    return (0 < len(base) <= 8 and len(ext) <= 3 and
            all(c in ok for c in base + ext))


def make83(fname, taken):
    """8.3 name for fname, shortened with ~N if needed (taken: set of names)."""
    if valid83(fname):
        return fname.upper()
    base, ext = split_name(fname)
    keep = lambda s: ''.join(c for c in s if c.isalnum() or c in '$%-_@!#&')
    base, ext = keep(base) or 'FILE', keep(ext)[:3]
    for n in range(1, 100):
        tail = '~%d' % n
        cand = base[:8 - len(tail)] + tail + ('.' + ext if ext else '')
        if cand not in taken:
            return cand
    raise SystemExit('Cannot make an 8.3 name for ' + fname)


def name11(name83):
    base, ext = split_name(name83)
    return base.ljust(8).encode('ascii') + ext.ljust(3).encode('ascii')


def name_from11(raw):
    base = raw[:8].decode('ascii', 'replace').rstrip()
    ext = raw[8:11].decode('ascii', 'replace').rstrip()
    if base and base[0] == '\x05':
        base = '\xe5' + base[1:]
    return base + ('.' + ext if ext else '')


def dir_entry(n11, attr, cluster, size):
    t = time.localtime()
    ftime = (t.tm_hour << 11) | (t.tm_min << 5) | (t.tm_sec // 2)
    fdate = ((t.tm_year - 1980) << 9) | (t.tm_mon << 5) | t.tm_mday
    return struct.pack('<11sBBBHHHHHHHI', n11, attr, 0, 0, ftime, fdate, fdate,
                       cluster >> 16, ftime, fdate, cluster & 0xFFFF, size)


# ---------------------------------------------------------------- sources

def read_sources(sources):
    """[(name, data)] from files, folders and zips (top level files)."""
    out = []
    for src in sources:
        if os.path.isdir(src):
            for f in sorted(os.listdir(src)):
                p = os.path.join(src, f)
                if os.path.isfile(p):
                    out.append((f, open(p, 'rb').read()))
        elif src.lower().endswith('.zip'):
            with zipfile.ZipFile(src) as z:
                infos = [i for i in z.infolist() if not i.is_dir()]
                # use the folder holding most files (e.g. "sdcard-files/")
                dirs = {}
                for i in infos:
                    d = os.path.dirname(i.filename)
                    dirs[d] = dirs.get(d, 0) + 1
                top = max(dirs, key=lambda d: (dirs[d], -d.count('/')))
                for i in infos:
                    if os.path.dirname(i.filename) == top:
                        out.append((os.path.basename(i.filename), z.read(i)))
        elif os.path.isfile(src):
            out.append((os.path.basename(src), open(src, 'rb').read()))
        else:
            raise SystemExit('Not found: ' + src)
    return out


# ---------------------------------------------------------------- system partition

def syspart_entry(start, sectors):
    return struct.pack('<B3sB3sII', 0x00, b'\xfe\xff\xff', 0x41, b'\xfe\xff\xff',
                       start, sectors)


def syspart_header():
    # Only the magic: no frozen program or service slots (all sizes 0)
    h = bytearray(SECTOR)
    h[0:11] = b'MEGA65SYS00'
    return bytes(h)


SLOT_SECTORS = 2048     # 1 MB per freeze slot: hyppo saves ~910 sectors
                        # (384 KB RAM, 32 KB colour RAM, I/O, thumbnail...)
FREEZE_AREA = 2048      # freeze area after the first MB of the partition
                        # (header, settings, reserved), as MEGA65-FDISK does


def syspart_header_slots(slots):
    dir_sectors = (slots + 3) // 4          # 128-byte entries, 4 per sector
    h = bytearray(syspart_header())
    struct.pack_into('<IIIHH', h, 0x10, FREEZE_AREA,
                     dir_sectors + slots * SLOT_SECTORS, SLOT_SECTORS,
                     slots, dir_sectors)
    return bytes(h), FREEZE_AREA + dir_sectors + slots * SLOT_SECTORS


def syspart_slots(image, slots):
    """System partition with freeze slots, appended after the last partition
    (the gap before the FAT32 partition is too small for them)."""
    if not 1 <= slots <= 1024:
        raise SystemExit('--slots must be 1-1024')
    footer_ = has_footer(image)
    size = os.path.getsize(image) - (SECTOR if footer_ else 0)
    with open(image, 'r+b') as f:
        mbr = bytearray(f.read(SECTOR))
        if mbr[510:512] != b'\x55\xaa':
            raise SystemExit(image + ': no partition table')
        old, free, end = None, None, 0
        for i in range(4):
            e = 446 + 16 * i
            ptype, start, count = mbr[e + 4], *struct.unpack_from('<II', mbr, e + 8)
            if ptype == 0x41:
                old = (e, start)
            elif ptype and count:
                end = max(end, start + count)
            elif free is None:
                free = e
        if old:
            f.seek(old[1] * SECTOR)
            if struct.unpack_from('<H', f.read(SECTOR), 0x1C)[0]:
                raise SystemExit(image + ': the system partition already has freeze slots')
            entry = old[0]
        elif free is None:
            raise SystemExit(image + ': no free entry in the partition table')
        else:
            entry = free
        header, sectors = syspart_header_slots(slots)
        start = max(end, -(-size // SECTOR))
        start = -(-start // 2048) * 2048          # 1 MB aligned
        f.truncate(size)                          # drop the VHD footer
        f.truncate((start + sectors) * SECTOR)    # new sectors read as zeros
        f.seek(start * SECTOR); f.write(header)
        if old:                                   # retire the header-only one
            f.seek(old[1] * SECTOR); f.write(bytes(SECTOR))
        mbr[entry:entry + 16] = syspart_entry(start, sectors)
        f.seek(0); f.write(mbr)
        if footer_:
            f.seek(0, 2); f.write(vhd_footer((start + sectors) * SECTOR))
    print(image + ': system partition with %d freeze slots at sectors %d-%d (+%d MB)'
          % (slots, start, start + sectors - 1, (start + sectors) * SECTOR // 2**20 - size // 2**20))


def syspart(image):
    with open(image, 'r+b') as f:
        mbr = bytearray(f.read(SECTOR))
        if mbr[510:512] != b'\x55\xaa':
            raise SystemExit(image + ': no partition table')
        used, free = [], None
        for i in range(4):
            e = 446 + 16 * i
            ptype, start, count = mbr[e + 4], *struct.unpack_from('<II', mbr, e + 8)
            if ptype == 0x41:
                print(image + ': already has a system partition')
                return
            if ptype and count:
                used.append(start)
            elif free is None:
                free = e
        if free is None:
            raise SystemExit(image + ': no free entry in the partition table')
        end = min(used) if used else 0
        if end < SYSPART + 1:
            raise SystemExit(image + ': no room before the first partition')
        f.seek(SYSPART * SECTOR)
        if any(f.read((end - SYSPART) * SECTOR)):
            raise SystemExit(image + ': sectors %d-%d are not empty, left alone'
                             % (SYSPART, end - 1))
        mbr[free:free + 16] = syspart_entry(SYSPART, end - SYSPART)
        f.seek(0); f.write(mbr)
        f.seek(SYSPART * SECTOR); f.write(syspart_header())
    print(image + ': system partition added (sectors %d-%d)' % (SYSPART, end - 1))


# ---------------------------------------------------------------- VHD

def vhd_footer(size):
    # Microsoft VHD fixed-disk footer (all fields big-endian).
    sectors = min(size // SECTOR, 65535 * 16 * 255)
    if sectors >= 65535 * 16 * 63:
        spt, heads = 255, 16
        cth = sectors // spt
    else:
        spt = 17
        cth = sectors // spt
        heads = max((cth + 1023) // 1024, 4)
        if cth >= heads * 1024 or heads > 16:
            spt, heads = 31, 16
            cth = sectors // spt
        if cth >= heads * 1024:
            spt, heads = 63, 16
            cth = sectors // spt
    cyl = cth // heads
    f = bytearray(512)
    struct.pack_into('>8sIIQI4sI4sQQHBBI', f, 0, b'conectix', 2, 0x00010000,
                     0xFFFFFFFFFFFFFFFF, int(time.time()) - 946684800, b'm65 ',
                     0x00010000, b'Wi2k', size, size, cyl, heads, spt, 2)
    f[68:84] = os.urandom(16)
    struct.pack_into('>I', f, 64, ~sum(f) & 0xFFFFFFFF)
    return bytes(f)


def has_footer(path):
    size = os.path.getsize(path)
    if size % SECTOR != 0 or size < 2 * SECTOR:
        return False
    with open(path, 'rb') as f:
        f.seek(size - SECTOR)
        return f.read(8) == b'conectix'


# ---------------------------------------------------------------- create

def create(image, size_mb, sources):
    part_sectors = size_mb * 2048 - START
    spc = 8 if size_mb >= 512 else 1
    cluster_bytes = spc * SECTOR
    fat_sectors = 1
    while True:
        data_sectors = part_sectors - RESERVED - NFATS * fat_sectors
        clusters = data_sectors // spc
        need = ((clusters + 2) * 4 + SECTOR - 1) // SECTOR
        if need <= fat_sectors:
            break
        fat_sectors = need
    if clusters < 65525:
        raise SystemExit('Image too small for FAT32 (use at least 64 MB)')

    bs = bytearray(SECTOR)
    bs[0:3] = b'\xeb\x58\x90'
    bs[3:11] = b'MSWIN4.1'
    struct.pack_into('<HBHBHHBHHHII', bs, 11, SECTOR, spc, RESERVED, NFATS, 0, 0, 0xF8,
                     0, 63, 255, START, part_sectors)
    struct.pack_into('<IHHIHH12xBBBI11s8s', bs, 36, fat_sectors, 0, 0, 2, 1, 6,
                     0x80, 0, 0x29, 0x4D363521, b'MEGA65     ', b'FAT32   ')
    bs[510:512] = b'\x55\xaa'
    fsinfo = bytearray(SECTOR)
    struct.pack_into('<I', fsinfo, 0, 0x41615252)
    struct.pack_into('<II', fsinfo, 484, 0x61417272, 0xFFFFFFFF)
    struct.pack_into('<I', fsinfo, 492, 0xFFFFFFFF)
    fsinfo[510:512] = b'\x55\xaa'
    mbr = bytearray(SECTOR)
    mbr[446:462] = struct.pack('<B3sB3sII', 0x00, b'\xfe\xff\xff', 0x0C, b'\xfe\xff\xff',
                               START, part_sectors)
    mbr[462:478] = syspart_entry(SYSPART, START - SYSPART)
    mbr[510:512] = b'\x55\xaa'
    fat0 = struct.pack('<III', 0x0FFFFFF8, EOC, EOC)   # media, reserved, root dir
    root = struct.pack('<11sB20x', b'MEGA65     ', 0x08)

    size = size_mb * 1024 * 1024
    with open(image, 'wb') as out:
        out.truncate(size)
        out.seek(0); out.write(mbr)
        out.seek(SYSPART * SECTOR); out.write(syspart_header())
        base = START * SECTOR
        out.seek(base); out.write(bs)
        out.seek(base + SECTOR); out.write(fsinfo)
        out.seek(base + 6 * SECTOR); out.write(bs)
        out.seek(base + 7 * SECTOR); out.write(fsinfo)
        for n in range(NFATS):
            out.seek(base + (RESERVED + n * fat_sectors) * SECTOR)
            out.write(fat0)
        out.seek((START + RESERVED + NFATS * fat_sectors) * SECTOR)
        out.write(root)
        out.seek(size)
        out.write(vhd_footer(size))
    print('%s: %d MB, FAT32' % (image, size_mb))
    if sources:
        add(image, sources)


# ---------------------------------------------------------------- FAT32 volume

class Volume:
    def __init__(self, path):
        self.f = open(path, 'r+b')
        mbr = self.read(0, SECTOR)
        if mbr[510:512] != b'\x55\xaa':
            raise SystemExit('No MBR in ' + path)
        self.part = None
        for i in range(4):
            e = mbr[446 + 16 * i: 462 + 16 * i]
            if e[4] in (0x0B, 0x0C):
                self.part = struct.unpack_from('<I', e, 8)[0]
                break
        if self.part is None:
            raise SystemExit('No FAT32 partition in ' + path)
        bs = self.read(self.part * SECTOR, SECTOR)
        (bps, self.spc, res, nfats) = struct.unpack_from('<HBHB', bs, 11)
        self.fat_sectors = struct.unpack_from('<I', bs, 36)[0]
        self.root_cluster = struct.unpack_from('<I', bs, 44)[0]
        total = struct.unpack_from('<I', bs, 32)[0]
        if bps != SECTOR or self.fat_sectors == 0:
            raise SystemExit('Unsupported FAT32 layout')
        self.nfats = nfats
        self.fat_start = (self.part + res) * SECTOR
        self.data_start = self.fat_start + nfats * self.fat_sectors * SECTOR
        self.cbytes = self.spc * SECTOR
        self.clusters = (total - res - nfats * self.fat_sectors) // self.spc
        raw = self.read(self.fat_start, self.fat_sectors * SECTOR)
        n = min(self.clusters + 2, len(raw) // 4)
        self.fat = list(struct.unpack_from('<%dI' % n, raw))
        self.fat = [v & 0x0FFFFFFF for v in self.fat]
        self.dirty = set()

    def read(self, pos, n):
        self.f.seek(pos)
        return self.f.read(n)

    def write(self, pos, data):
        self.f.seek(pos)
        self.f.write(data)

    def cpos(self, c):
        return self.data_start + (c - 2) * self.cbytes

    def chain(self, c):
        out = []
        while 2 <= c < 0x0FFFFFF8 and len(out) <= self.clusters:
            out.append(c)
            c = self.fat[c]
        return out

    def setfat(self, c, v):
        self.fat[c] = v
        self.dirty.add(c)

    def flush(self):
        for c in sorted(self.dirty):
            for n in range(self.nfats):
                self.write(self.fat_start + n * self.fat_sectors * SECTOR + c * 4,
                           struct.pack('<I', self.fat[c]))
        self.dirty.clear()
        self.f.flush()

    def find_free_run(self, n):
        run, start = 0, 2
        for c in range(2, self.clusters + 2):
            if self.fat[c] == 0:
                if run == 0:
                    start = c
                run += 1
                if run == n:
                    return start
            else:
                run = 0
        return None

    # directory: list of (offset_in_file, raw32)
    def dir_slots(self):
        slots = []
        for c in self.chain(self.root_cluster):
            base = self.cpos(c)
            data = self.read(base, self.cbytes)
            for i in range(0, self.cbytes, 32):
                slots.append((base + i, data[i:i + 32]))
        return slots

    def entries(self):
        """[(name, attr, cluster, size, pos, lfn_positions)] of the root dir."""
        out, lfn = [], []
        for pos, e in self.dir_slots():
            if e[0] == 0x00:
                break
            if e[0] == 0xE5:
                lfn = []
                continue
            attr = e[11]
            if attr == 0x0F:
                lfn.append(pos)
                continue
            cl = (struct.unpack_from('<H', e, 20)[0] << 16) | struct.unpack_from('<H', e, 26)[0]
            out.append((name_from11(e[:11]), attr, cl, struct.unpack_from('<I', e, 28)[0],
                        pos, lfn))
            lfn = []
        return out

    def free_slot(self):
        slots = self.dir_slots()
        for pos, e in slots:
            if e[0] in (0x00, 0xE5):
                return pos
        # extend the root directory by one cluster
        c = self.find_free_run(1)
        if c is None:
            raise SystemExit('Image full')
        last = self.chain(self.root_cluster)[-1]
        self.setfat(last, c)
        self.setfat(c, EOC)
        self.write(self.cpos(c), bytes(self.cbytes))
        return self.cpos(c)

    def remove(self, name):
        for (n, attr, cl, size, pos, lfn) in self.entries():
            if n == name.upper() and not attr & 0x18:
                for c in self.chain(cl):
                    self.setfat(c, 0)
                for p in lfn + [pos]:
                    self.write(p, b'\xe5')
                return True
        return False

    def add_file(self, name, data):
        self.remove(name)
        n = max(1, (len(data) + self.cbytes - 1) // self.cbytes)
        first = 0
        if data:
            first = self.find_free_run(n)
            if first is None:
                raise SystemExit('No contiguous free space for %s (%d bytes)' %
                                 (name, len(data)))
            for c in range(first, first + n):
                self.setfat(c, c + 1 if c < first + n - 1 else EOC)
            self.write(self.cpos(first), data)
        pos = self.free_slot()
        self.write(pos, dir_entry(name11(name), 0x20, first, len(data)))


# ---------------------------------------------------------------- commands

def add(image, sources):
    v = Volume(image)
    taken = {e[0] for e in v.entries()}
    for fname, data in read_sources(sources):
        name = make83(fname, taken - {fname.upper()})
        taken.add(name)
        v.add_file(name, data)
        note = '' if name == fname.upper() else '   (from %s)' % fname
        print('  + %-12s %9d bytes%s' % (name, len(data), note))
    v.flush()


def ls(image):
    v = Volume(image)
    used = sum(1 for c in range(2, v.clusters + 2) if v.fat[c])
    for (n, attr, cl, size, pos, lfn) in v.entries():
        if attr & 0x08:
            print('  [%s]' % n)
        elif attr & 0x10:
            print('  %-12s   <DIR>' % n)
        else:
            frag = len(v.chain(cl))
            contiguous = all(b == a + 1 for a, b in zip(v.chain(cl), v.chain(cl)[1:]))
            print('  %-12s %9d%s' % (n, size, '' if contiguous or not frag else
                                       '  (fragmented: the MEGA65 cannot mount it)'))
    print('  free: %d MB' % ((v.clusters - used) * v.cbytes // (1024 * 1024)))


def rm(image, names):
    v = Volume(image)
    for n in names:
        print(('  - %s' if v.remove(n) else '  %s: not found') % n.upper())
    v.flush()


def get(image, name, dest=None):
    v = Volume(image)
    for (n, attr, cl, size, pos, lfn) in v.entries():
        if n == name.upper():
            data = b''.join(v.read(v.cpos(c), v.cbytes) for c in v.chain(cl))[:size]
            dest = dest or n
            if os.path.isdir(dest):
                dest = os.path.join(dest, n)
            open(dest, 'wb').write(data)
            print('  %s -> %s (%d bytes)' % (n, dest, size))
            return
    raise SystemExit(name + ': not found')


def copy(image, new, size_mb):
    if os.path.exists(new):
        raise SystemExit(new + ': already exists')
    v = Volume(image)
    files, total = [], 0
    for (n, attr, cl, size, pos, lfn) in v.entries():
        if attr & 0x18:            # volume label, directories
            if attr & 0x10:
                print('  %s: folder, not copied (the MEGA65 uses the root)' % n)
            continue
        data = b''.join(v.read(v.cpos(c), v.cbytes) for c in v.chain(cl))[:size] if size else b''
        files.append((n, data))
        total += -(-max(size, 1) // 4096) * 4096
    if total > (size_mb - 16) * 1024 * 1024:
        raise SystemExit('%d MB of files do not fit in %d MB' % (total >> 20, size_mb))
    create(new, size_mb, [])
    # settings of the configuration utility (sector 1)
    with open(image, 'rb') as f:
        f.seek(SECTOR)
        config = f.read(SECTOR)
    with open(new, 'r+b') as f:
        f.seek(SECTOR)
        f.write(config)
    w = Volume(new)
    for n, data in files:
        w.add_file(n, data)
        print('  + %-12s %9d bytes' % (n, len(data)))
    w.flush()


def footer(image):
    if has_footer(image):
        print(image + ': already has a VHD footer')
        return
    size = os.path.getsize(image)
    pad = (-size) % SECTOR
    with open(image, 'ab') as f:
        f.write(bytes(pad))
        f.write(vhd_footer(size + pad))
    print(image + ': VHD footer added')


def main(argv):
    if len(argv) < 3 or argv[1] not in ('create', 'ls', 'add', 'rm', 'get', 'footer', 'copy',
                                         'syspart'):
        print(__doc__)
        return 1
    cmd, image, rest = argv[1], argv[2], argv[3:]
    if image.startswith('-'):
        print(__doc__)
        return 1
    if cmd == 'create':
        size = 512
        if '--size' in rest:
            i = rest.index('--size')
            size = int(rest[i + 1])
            rest = rest[:i] + rest[i + 2:]
        create(image, size, rest)
    elif cmd == 'ls':
        ls(image)
    elif cmd == 'add':
        add(image, rest)
    elif cmd == 'rm':
        rm(image, rest)
    elif cmd == 'get':
        get(image, rest[0], rest[1] if len(rest) > 1 else None)
    elif cmd == 'footer':
        footer(image)
    elif cmd == 'syspart':
        if '--slots' in rest:
            syspart_slots(image, int(rest[rest.index('--slots') + 1]))
        else:
            syspart(image)
    elif cmd == 'copy':
        size = 512
        if '--size' in rest:
            i = rest.index('--size')
            size = int(rest[i + 1])
            del rest[i:i + 2]
        copy(image, rest[0], size)
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
