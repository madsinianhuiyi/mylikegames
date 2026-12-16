#!/usr/bin/env python3
"""Build the offline playable FC cartridge shelf from the supplied ROM collection."""
from hashlib import sha1
import json
from pathlib import Path
import re

root = Path(__file__).parent / "assets"
roms = sorted((root / "roms").glob("*.nes"))
assert len(roms) == 569, f"Expected 569 ROMs; found {len(roms)}"
unverified = set(json.loads((root / "boot-status.json").read_text())["unverified"])
assert unverified <= {rom.name for rom in roms}
cover_index = json.loads((root / "cover-index.json").read_text())
assert len(cover_index) == 545 and set(cover_index) <= {rom.name for rom in roms}
entries = []
profile_digests = {
    digest
    for profile in json.loads((root / "cheats.json").read_text())
    for digest in profile["hashes"]
}
# These are suggestions for translated versions, never fingerprint matches.
requested_names = {
    "松鼠大作战 (简)": "松鼠大战 · 日版",
    "松鼠大作战2 (简)": "松鼠大战Ⅱ · 日版",
    "高桥名人的冒险岛 (繁)": "冒险岛 · 日版",
    "高桥名人的冒险岛2 (修正版) (简)": "冒险岛Ⅱ · 美版",
    "高桥名人的冒险岛3 (简)": "冒险岛Ⅲ · 美版",
    "高桥名人的冒险岛4 (v3.0) (简)": None,
    "雪人兄弟 (简)": "雪人兄弟 · 美版",
    "忍者神龟2 (修正版) (简)": "忍者神龟Ⅱ 街机版 · 美版",
    "忍者龟2 (v20101223) (繁)": "忍者神龟Ⅱ 街机版 · 美版",
    "热血物语 (简)": "热血物语 · 美版",
    "热血！街头篮球 - 加油吧！灌篮高手们！ (简)": "热血篮球 · 日版",
    "淘金者 (简)": "淘金者 · 日版",
    "炸弹人 (简)": "炸弹人 · 日版",
    "绿色兵团 (简)": "绿色兵团 · 美版",
    "吞食天地 (简)": "吞食天地 · 美版",
    "吞食天地2 - 诸葛孔明传 (简)": "吞食天地Ⅱ · 日版",
}
for rom in roms:
    name = rom.stem
    title = re.sub(r"\s*\((?:简|繁)\)$", "", name)
    title = re.sub(r"\s*\((?:v[^()]*(?:\([^()]*\))?|修正版|小字版)[^)]*\)$", "", title).strip()
    if name == "影子传说 (简) (版本2)":
        title = "影子传说 · 汉化版②"
    image = f"previews/{rom.stem}.png"
    source_id = cover_index.get(rom.name)
    cover = f"img/{source_id}a.png" if source_id else image
    screenshot = f"img/{source_id}b.png" if source_id else image
    data = rom.read_bytes()
    digest = sha1(data).hexdigest().upper()
    offset = 528 if data[6] & 4 else 16
    bare = sha1(data[offset:offset + 16384*data[4] + 8192*data[5]]).hexdigest().upper()
    entries.append({
        "title": title or name,
        "file": f"roms/{rom.name}",
        "digest": digest,
        "cover": cover if (root / cover).is_file() else "",
        "preview": screenshot if (root / screenshot).is_file() else image if (root / image).is_file() else "",
        "bootable": rom.name not in unverified,
        "requested": rom.stem in requested_names,
        "suggestedProfile": requested_names.get(name),
        "exactCheatMatch": digest in profile_digests or bare in profile_digests,
    })

assert len({entry["digest"] for entry in entries}) == len(entries), "Duplicate ROM contents found"
assert sum(entry["cover"].startswith("img/") for entry in entries) == len(cover_index)
(root / "games.json").write_text(json.dumps(entries, ensure_ascii=False, indent=2) + "\n")
print(f"PASS: {len(entries)} unique FC cartridges; {sum(item['bootable'] for item in entries)} pass startup checks; {sum(bool(item['cover'].startswith('img/')) for item in entries)} have matched title/gameplay art; {sum(bool(item['preview']) for item in entries)} have gameplay images.")
