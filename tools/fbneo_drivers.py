"""Read FBNeo driver metadata. No game files are used by this generator."""
import ctypes as c
import struct

# Extra supported editions appear under the parent title, never as another
# purchase. The published version of the driver uses the ID kovshxas.
EXTRA = {
    'kof97': 'kof97pla kof97pls kog',
    'kof2002': 'kf2k2mp kf2k2mp2 kf2k2pla kf2k2pls kof10th',
    'kov2nl': 'kov2nl_302cn kov2nl_301cn kov2nl_300cn',
}
BOTH = set(('2020bb alpham2 aof aof2 aof3 baddudes bstars2 btime2 burningf cawing '
            'doubledr fatfursp fatfury1 fatfury3 garou gpilots kizuna kof94 kof95 '
            'kof96 kungfum lastblad lastbld2 lresort lwings magdrop2 magdrop3 maglord '
            'megaman msword mutnat nam1975 nemo ninjamas pbobbl2n pbobblen pnickj '
            'rbff1 rbff2 rbffspec roboarmy s1945p samsh5sp samsho samsho2 samsho3 '
            'samsho4 samsho5 savagere savgbees sectionz sengoku sengoku2 sf2ce '
            'shocktr2 slammast ssideki ssideki2 ssideki3 ssideki4 svc tophuntr '
            'twinspri varth wh1 wh2 whp wjammers '
            '1941 3wonders captcomm ffight knights kod mercs mtwins sf2 strider unsquad wof '
            'dino kof97 kof98 kof99 kof2000 kof2001 kof2002 kof2003 kov kov2 '
            'kov2p kovplus kovsh mslug mslug2 mslug3 mslug4 mslug5 mslugx '
            'neobombe punisher sfiii3').split())


class RomInfo(c.Structure):
    # libretro/FBNeo src/burn/burn.h, BurnRomInfo
    _fields_ = [('name', c.c_char_p), ('size', c.c_uint32),
                ('crc', c.c_uint32), ('flags', c.c_uint32)]


def add_fbneo(games, cores):
    mac = cores / 'mac/fbneo_libretro.dylib'
    win = (cores / 'windows/fbneo_libretro.dll').read_bytes()
    lib = c.CDLL(str(mac))
    lib.BurnDrvGetTextA.restype = c.c_char_p
    lib.BurnDrvGetRomInfo.argtypes = [c.POINTER(RomInfo), c.c_uint]
    lib.BurnLibInit()
    active = c.c_uint.in_dll(lib, 'nBurnDrvActive')
    count = c.c_uint.in_dll(lib, 'nBurnDrvCount').value
    assert 1000 < count < 100000

    def field(index):
        return (lib.BurnDrvGetTextA(index) or b'').decode(errors='replace')

    targets = {}
    for game in games:
        primary = game.pop('fbOnly', None)
        selected = [primary] if primary else [key for key in game['sets'] if key in BOTH]
        for key in selected:
            for name in [key] + EXTRA.get(key, '').split():
                assert name not in targets
                targets[name] = game
    assert BOTH <= set(targets)
    # Preserve the declared order, including the primary driver before clones.
    indices = {}
    for i in range(count):
        active.value = i
        key = field(0)
        if key in targets and lib.BurnDrvGetFlags() & 1:
            assert key not in indices, key
            indices[key] = i
    assert targets.keys() == indices.keys(), targets.keys() - indices.keys()

    def required(key):
        active.value = indices[key]
        board = field(8)
        chips, firmware = set(), set()
        for index in range(512):
            item = RomInfo()
            if lib.BurnDrvGetRomInfo(c.byref(item), index):
                break
            # Ignore empty slots, BRF_OPT and BRF_NODUMP as the core does.
            if not (item.crc and item.size and item.flags) or item.flags & 0x18000000:
                continue
            assert struct.pack('<II', item.size, item.crc) in win, (key, index)
            group = firmware if board and item.flags & 0x2000000 else chips
            group.add(f'{item.crc:08x}')
        assert chips
        return chips, firmware

    try:
        for key, game in targets.items():
            assert key.encode() + b'\0' in win
            chips, bios = required(key)
            parent, board = field(7), field(8)
            if not game['sets'] and 'original' not in game:
                game.update(original=field(2).split(' (')[0], year=field(1))
            parts = {}
            if bios:
                parts[board] = sorted(bios)
            if parent in indices:
                shared = chips & required(parent)[0]
                if shared and shared != chips:
                    parts[parent] = sorted(shared)
                    chips -= shared
            parts[key] = sorted(chips)
            game.setdefault('fbneo', {})[key] = parts
    finally:
        lib.BurnLibExit()
    return len(indices)
