#!/usr/bin/env python3
"""Check the pinned FC cheat catalogue's shape before packaging it."""
from hashlib import sha1
import json
import re
import struct
from pathlib import Path

assets = Path(__file__).with_name("assets")
items = json.loads((assets / "cheats.json").read_text())
assert len(items) == 34, f"expected 34 version records; found {len(items)}"
assert len({item["family"] for item in items}) == 14, "expected 14 game families"
assert sum(len(item["cheats"]) for item in items) == 154, "cheat count changed"
assert len({digest for item in items for digest in item["hashes"]}) == 68, "ROM fingerprint count changed"
for item in items:
    assert item["family"] and item["title"] and item["rom"]
    assert item["hashes"] and all(re.fullmatch(r"[A-F0-9]{40}", h) for h in item["hashes"])
    assert item["cheats"]
    for cheat in item["cheats"]:
        assert cheat["title"] and cheat["code"]
        for code in re.split(r"[+,;._ ]+", cheat["code"]):
            assert re.fullmatch(r"(?:[0-9A-F]{4}:[0-9A-F]{2}|[A-Z0-9]{6,10})", code), (item["title"], cheat)
print("PASS: 14 game families, 34 ROM versions, 68 fingerprints and 154 cheat choices.")

games = json.loads((assets / "games.json").read_text())
roms = list((assets / "roms").glob("*.nes"))
assert len(roms) == len(games) == 569
assert len({game["digest"] for game in games}) == len(games)
assert {game["file"] for game in games} == {f"roms/{rom.name}" for rom in roms}
assert {Path(g["file"]).name for g in games if not g["bootable"]} == set(json.loads((assets / "boot-status.json").read_text())["unverified"])
assert sum(game["requested"] for game in games) == 16
assert sum(bool(game["suggestedProfile"]) for game in games) == 15
assert {g["suggestedProfile"] for g in games if g["suggestedProfile"]} <= {p["title"] for p in items}
cover_index = json.loads((assets / "cover-index.json").read_text())
assert len(cover_index) == 545
assert sum(game["cover"].startswith("img/") for game in games) == len(cover_index)
contents = set()
for game in games:
    rom = assets / game["file"]
    data = rom.read_bytes()
    assert len(data) >= 16 and data[:4] == b"NES\x1a", game["file"]
    assert sha1(data).hexdigest().upper() == game["digest"], game["file"]
    start = 528 if data[6] & 4 else 16
    end = start + 16384 * data[4] + 8192 * data[5]
    assert end <= len(data), game["file"]
    fingerprint = sha1(data[start:end]).digest()
    assert fingerprint not in contents, game["file"]
    contents.add(fingerprint)
    assert game["cover"] and game["preview"], game["file"]
    for image in {game["cover"], game["preview"]} - {""}:
        path = assets / image
        header = path.read_bytes()[:24]
        assert header[:8] == b"\x89PNG\r\n\x1a\n", image
        width, height = struct.unpack(">II", header[16:24])
        assert 0 < width <= 2048 and 0 < height <= 2048, image
print(f"PASS: {len(games)} valid cartridges, 16 requested variants, 15 profile suggestions and {len(cover_index)} matched image pairs.")
