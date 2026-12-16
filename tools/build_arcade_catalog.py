"""Run with Python 3 on macOS after editing arcade_titles.txt.

Read only driver metadata from the packaged MAME 2003-Plus and FBNeo cores.
The structures and flags mirror src/driver.h and src/common.h in
https://github.com/libretro/mame2003-plus-libretro for the bundled revision.
Do not use this layout against binaries with a different driver ABI.
"""
import ctypes as c
import json
import re
from collections import Counter, defaultdict
from functools import lru_cache
from pathlib import Path

if __package__:
    from .fbneo_drivers import add_fbneo
else:
    from fbneo_drivers import add_fbneo

ROOT = Path(__file__).resolve().parents[1]
CORES = ROOT / 'assets/cores'
MAC = CORES / 'mac/mame2003_plus_libretro.dylib'
WINDOWS = CORES / 'windows/mame2003_plus_libretro.dll'
text, u32, ptr = c.c_char_p, c.c_uint32, c.c_void_p


class Driver(c.Structure):
    pass


Driver._fields_ = [
    ('file', text), ('parent', c.POINTER(Driver)), ('name', text),
    ('bios', ptr), ('title', text), ('year', text), ('maker', text),
    ('drv', ptr), ('input', ptr), ('init', ptr), ('rom', ptr), ('flags', u32),
]


class Rom(c.Structure):
    _fields_ = [('name', text), ('offset', u32), ('size', u32),
                ('flags', u32), ('hash', text)]


def load_drivers(core):
    for fun in (core.rom_first_file, core.rom_next_file,
                core.rom_first_region, core.rom_next_region):
        fun.restype = c.POINTER(Rom)
        fun.argtypes = [ptr]
    drivers = {}
    for address in (c.POINTER(Driver) * 10000).in_dll(core, 'drivers'):
        if not address:
            break
        driver = address.contents
        key = driver.name.decode()
        assert re.fullmatch(r'[a-z0-9_]+', key), key
        if driver.flags & 0x4018 or b'bootleg' in driver.maker.lower():
            continue
        if (any(token in driver.title.lower() for token in (b'bootleg', b'hack', b'test rom'))
                or b'hack' in driver.maker.lower()
                or driver.maker in (b'GoodLuckTrying', b'Zero800')):
            continue
        drivers[key] = driver
    return drivers


def parent(driver):
    return driver.parent.contents.name.decode() if driver.parent else ''


def read_titles():
    for line in (ROOT / 'tools/arcade_titles.txt').read_text().splitlines():
        if not line or line.startswith('#'):
            continue
        maker, keys, title, genre, steam, aliases, original, year = (
            line.split('|') + [''] * 4
        )[:8]
        data = dict(maker=maker, title=title, genre=genre,
                    aliases=list(filter(None, aliases.split(','))), sets={})
        if steam:
            app, _, dlc = steam.partition('/')
            data['steam'] = int(app)
            if dlc:
                data['dlc'] = int(dlc)
        if keys.startswith('+'):
            data['fbOnly'] = keys[1:]
            yield [], data
        elif keys.startswith('@'):
            assert steam and original and year
            data.update(storeId=keys[1:], original=original, year=year)
            yield [], data
        else:
            yield keys.split(), data


def build():
    core = c.CDLL(str(MAC))
    drivers = load_drivers(core)
    win = WINDOWS.read_bytes()
    win_crcs = {s.decode().lower() for s in re.findall(rb'c:([a-fA-F0-9]{8})', win)}

    @lru_cache(None)
    def crcs(key):
        driver = Driver.in_dll(core, 'driver_' + key)
        result = set()
        region = core.rom_first_region(c.byref(driver))
        while region:
            item = core.rom_first_file(region)
            while item:
                rom = item.contents
                # Exclude optional devices and non-default BIOS choices.
                if not rom.flags & 0x800 and rom.flags >> 28 <= 1:
                    match = re.search(rb'c:([0-9a-fA-F]{8})', rom.hash or b'')
                    if match:
                        result.add(match[1].decode().lower())
                item = core.rom_next_file(item)
            region = core.rom_next_region(region)
        return result

    def parts(key):
        chain = []
        current = parent(drivers[key])
        while current:
            assert current not in chain
            chain.append(current)
            current = parent(Driver.in_dll(core, 'driver_' + current))
        needed = crcs(key).copy()
        assert needed and needed <= win_crcs, (key, needed - win_crcs)
        result = {}
        for pack in reversed(chain):
            shared = needed & crcs(pack)
            if shared:
                result[pack] = sorted(shared)
                needed -= shared
        # Identical ROM sets can have distinct input or board configurations.
        result[key] = sorted(needed) if needed else sorted(crcs(key))
        return result if needed else {key: result[key]}

    titles = list(read_titles())
    reserved = [key for keys, _ in titles for key in keys]
    assert len(reserved) == len(set(reserved))
    assert set(reserved) <= set(drivers), set(reserved) - set(drivers)
    variants = defaultdict(list)
    for key in sorted(drivers):
        if key not in reserved:
            variants[parent(drivers[key])].append(key)
    assigned = set()
    for keys, data in titles:
        if not keys:
            continue
        primary = drivers[keys[0]]
        data['original'] = primary.title.decode().split(' (')[0]
        data['year'] = primary.year.decode()
        flags = 0
        for key in keys + [v for k in keys for v in variants[k]]:
            assert key not in assigned, key
            assert key.encode() + b'\0' in win, key
            assigned.add(key)
            flags |= drivers[key].flags
            data['sets'][key] = parts(key)
        if flags & 0x600:
            data['soundNote'] = True
        if flags & 0xe0:
            data['graphicsNote'] = True
    capcom = {k for k, v in drivers.items() if b'capcom' in v.maker.lower()}
    assert capcom == {k for _, g in titles if g['maker'] == '卡普空' for k in g['sets']}
    assert len({g['title'] for _, g in titles}) == len(titles)
    games = [g for _, g in titles]
    fb_count = add_fbneo(games, CORES)
    print(fb_count, 'FBNeo drivers')
    lines = [json.dumps(g, ensure_ascii=False, separators=(',', ':')) for g in games]
    (ROOT / 'assets/arcade_classics.json').write_text('[\n' + ',\n'.join(lines) + '\n]\n')
    print(len(games), 'games,', len(assigned), 'ZIPs,',
          sum('steam' in g for g in games), 'Steam,', len(capcom), 'Capcom drivers')
    print(Counter(g['maker'] for g in games))


if __name__ == '__main__':
    build()
