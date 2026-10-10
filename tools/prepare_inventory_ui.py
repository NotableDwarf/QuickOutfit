"""Generate isolated KCD 1.9.8 UI patch inputs from original game resources."""
import argparse
import hashlib
from pathlib import Path
import zipfile

root = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser()
parser.add_argument("game_pak", type=Path)
args = parser.parse_args()
original = root / "build/ui/original"
output = root / "src/Libs/UI"
paths = ("Libs/UI/Inventory.gfx", "Libs/UI/UIElements/Inventory.xml", "Libs/UI/UIActions/IGM_Inventory.xml")
expected_hashes = {
    "Inventory.gfx": "6722aaeba66d7218205f32f9a3191960a9d3559e880d1778a150263d32f59543",
    "Inventory.xml": "7923cea15b7384f79cffbd1a1580c5bd38a2d9230a906e8741764cb483ca4977",
    "IGM_Inventory.xml": "12ddfb3b0f5e22759dbad3b34457e834d1de3b78daf7d5948b6b78e1d2ed6764",
}
with zipfile.ZipFile(args.game_pak) as pak:
    resources = {name: pak.read(name) for name in paths}
    for name, data in resources.items():
        if hashlib.sha256(data).hexdigest() != expected_hashes[Path(name).name]:
            raise SystemExit("Unsupported original UI resource (expected KCD 1.9.8): " + name)
    for name in paths:
        target = original / Path(name).name
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(resources[name])

xml = (original / "Inventory.xml").read_text(encoding="utf-8")
assert xml.count('<array name="items"') == 1
xml = xml.replace('<array name="items"', '<array name="outfitTags" varname="m_FG_OutfitTags" />\n      <array name="items"', 1)
assert xml.count("<variables>") == 1
xml = xml.replace("<variables>", '<variables>\n      <variable name="qoHookState" varname="qoHookState" />', 1)
target = output / "UIElements/Inventory.xml"
target.parent.mkdir(parents=True, exist_ok=True)
target.write_text(xml, encoding="utf-8")

xml = (original / "IGM_Inventory.xml").read_text(encoding="utf-8")
assert 'Id="10001"' not in xml and 'Id="10002"' not in xml
nodes = '''    <Node Id="10001" Class="UI:Variable:Array" pos="920,700,0" flags="0">
      <Inputs uiArrays_Array="Inventory:outfitTags" instanceID="-1" Value="" />
    </Node>
'''
edges = '''    <Edge nodeIn="10001" nodeOut="609" portIn="Get" portOut="onEvent" enabled="1" />
'''
assert xml.count("</Nodes>") == 1 and xml.count("</Edges>") == 1
xml = xml.replace("</Nodes>", nodes + "  </Nodes>").replace("</Edges>", edges + "  </Edges>")
target = output / "UIActions/IGM_Inventory.xml"
target.parent.mkdir(parents=True, exist_ok=True)
target.write_text(xml, encoding="utf-8")
for name in paths:
    data = (original / Path(name).name).read_bytes()
    print(Path(name).name, hashlib.sha256(data).hexdigest())
print("Prepared original resources and XML; run tools/patch_inventory_renderer.py to append renderer extensions.")
