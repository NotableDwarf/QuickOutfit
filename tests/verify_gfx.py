"""Verify separate bridge/hook actions surround the byte-identical original root."""
from pathlib import Path
import argparse
import struct
import sys
import zlib

root = Path(__file__).resolve().parents[1]

def tags(path):
    data = Path(path).read_bytes()
    assert data[:3] == b"CFX", "KCD compressed GFX signature must be preserved"
    size = struct.unpack_from("<I", data, 4)[0]
    body = zlib.decompress(data[8:])
    assert len(body) + 8 == size, "invalid SWF uncompressed length"
    rect_size = (5 + (body[0] >> 3) * 4 + 7) // 8
    pos = rect_size + 4
    result = []
    while pos < len(body):
        start = pos
        header = struct.unpack_from("<H", body, pos)[0]
        kind, length = header >> 6, header & 63
        pos += 2
        if length == 63:
            length = struct.unpack_from("<I", body, pos)[0]
            pos += 4
        payload = body[pos:pos + length]
        assert len(payload) == length, "truncated SWF tag"
        pos += length
        result.append((kind, payload, body[start:pos]))
        if kind == 0:
            assert pos == len(body), "unexpected trailing SWF bytes"
            break
    return body[:rect_size + 4], result

original = root / "build/ui/original/Inventory.gfx"
parser = argparse.ArgumentParser()
parser.add_argument("candidate", nargs="?", type=Path, default=root / "src/Libs/UI/Inventory.gfx")
args = parser.parse_args()
candidate = args.candidate
old_header, old = tags(original)
new_header, new = tags(candidate)
assert old_header == new_header and len(new) == len(old) + 2, "expected only two inserted root actions"
root_indices = [i for i, (kind, payload, _) in enumerate(old)
                if kind == 12 and b"m_FG_ItemInfo" in payload and b"fc_initInventory" in payload]
assert len(root_indices) == 1
index = root_indices[0]
assert new[:index] + new[index + 1:index + 2] + new[index + 3:] == old, "original SWF tag bytes changed"
init_kind, init_code, _ = new[index]
hook_kind, new_code, _ = new[index + 2]
assert init_kind == hook_kind == 12, "insertions must be root DoAction tags"
assert original.read_bytes()[:4] == candidate.read_bytes()[:4], "GFX signature/version changed"
assert b"m_FG_OutfitTags" in init_code and b"Array" in init_code and b"QO5 bridge-initialized" in init_code
assert b"m_FG_OutfitWarnings" not in init_code and b"qoWarningState" not in init_code, "custom warning bridge must be removed"
assert init_code[-1:] == new_code[-1:] == b"\x00", "action streams must end normally"
for value in (b"qoRefreshOutfitName", b"m_FG_OutfitTags", b"qoInstallWatcher", b"qoOriginalSetData", b"qoHookState", b"createTextField", b"qoTryInstallHook", b"qoAttachTagWatchers"):
    assert value in new_code, f"candidate missing compiled method: {value!r}"
assert b"ApplyItemRenderer" in new_code and b"qoApplyRenderer" in new_code, "repair-kit renderer hook missing"
assert b"qoWarningBanner" not in new_code and b"qoWarningWatcher" not in new_code, "custom warning overlay must be removed"
assert b"[QO5:A=" not in new_code, "fixed diagnostic marker leaked into actual-label build"
print(f"GFX verified: two separate root actions inserted; all {len(old)} original tags byte-identical.")
