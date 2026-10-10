"""Insert bridge/init hooks while preserving every original SWF tag byte-for-byte."""
from pathlib import Path
import argparse
import hashlib
import struct
import subprocess
import zlib

parser = argparse.ArgumentParser()
parser.add_argument('--java', default='java', help='Java executable (use an absolute path if the system shim fails)')
args = parser.parse_args()
root = Path(__file__).resolve().parents[1]
work = root / 'build/ui/hook'
work.mkdir(parents=True, exist_ok=True)
original = (root / 'build/ui/original/Inventory.gfx').read_bytes()
assert hashlib.sha256(original).hexdigest() == '6722aaeba66d7218205f32f9a3191960a9d3559e880d1778a150263d32f59543'
body = zlib.decompress(original[8:])
header_length = (5 + (body[0] >> 3) * 4 + 7) // 8 + 4

def tag(kind, payload):
    return struct.pack('<HI', (kind << 6) | 63, len(payload)) + payload

def tags(data):
    pos = header_length
    while pos < len(data):
        start = pos
        value = struct.unpack_from('<H', data, pos)[0]
        pos += 2
        kind, length = value >> 6, value & 63
        if length == 63:
            length = struct.unpack_from('<I', data, pos)[0]
            pos += 4
        payload = data[pos:pos + length]
        pos += length
        yield kind, payload, data[start:pos]

# A separate, otherwise empty movie is used only as an ActionScript compiler.
# No original renderer method is decompiled and recompiled.
base_body = body[:header_length] + tag(12, b'\x00') + b'\x40\x00\x00\x00'
base = work / 'base.swf'
base.write_bytes(b'FWS' + original[3:4] + struct.pack('<I', len(base_body) + 8) + base_body)
fragment = (root / 'src/UI/OutfitTags.as.inc').read_text(encoding='utf-8')
starts = []
import re
for match in re.finditer(r'^   function (\w+)\(', fragment, re.M):
    starts.append((match.start(), match.group(1)))
methods = []
for i, (start, name) in enumerate(starts):
    end = starts[i + 1][0] if i + 1 < len(starts) else len(fragment)
    method = fragment[start:end].strip()
    method = method.replace('function ' + name + '(', 'qoPrototype.' + name + ' = function(', 1)
    methods.append(method + ';')
script = '''_root.qoInstallRenderer = function(renderer, isApply)
{
   if(renderer == undefined || typeof(renderer.prototype.setData) != "function")
   {
      _root.qoHookState = "QO5 waiting-for-renderer";
      return false;
   }
   var qoPrototype = renderer.prototype;
   if(qoPrototype.qoOriginalSetData != undefined) { return true; }
   qoPrototype.qoApplyRenderer = isApply;
''' + '\n'.join(methods) + '''
qoPrototype.qoOriginalSetData = qoPrototype.setData;
qoPrototype.setData = function(data)
{
   _root.qoHookState = "QO5 row-entered";
   this.qoOriginalSetData(data);
   if(this.qoTagWatcher == undefined) { this.qoInstallWatcher(); }
   this.qoRefreshOutfitName(true);
};
_root.qoHookState = "QO5 installed; original=" + typeof(qoPrototype.qoOriginalSetData);
'''
script += '''
   return true;
};
_root.qoTryInstallHook = function()
{
   var inventoryReady = _root.qoInstallRenderer(_global.InventoryItemRenderer,false);
   var applyReady = _root.qoInstallRenderer(_global.ApplyItemRenderer,true);
   // Install available rows immediately while waiting for either lazy class.
   _root.qoAttachTagWatchers(_root,0);
   return inventoryReady && applyReady;
};
// A class may be initialized lazily when its first library clip is attached.
// Use a separate child watcher; leave the game's root.onEnterFrame intact.
_root.qoAttachTagWatchers = function(clip, depth)
{
   if(depth > 20 || clip == undefined) { return; }
   if(typeof(clip.qoRefreshOutfitName) == "function")
   {
      if(clip.qoTagWatcher == undefined) { clip.qoInstallWatcher(); }
      clip.qoRefreshOutfitName(true);
      return;
   }
   for(var key in clip)
   {
      var child = clip[key];
      if(child != undefined && child != clip && child._parent == clip)
      {
         _root.qoAttachTagWatchers(child,depth + 1);
      }
   }
};
if(_root.qoTryInstallHook())
{
   _root.qoAttachTagWatchers(_root,0);
}
else
{
   var qoBoot = _root.createEmptyMovieClip("qoBootWatcher",_root.getNextHighestDepth());
   qoBoot.onEnterFrame = function()
   {
      if(this.qoLastTick == undefined || getTimer() - this.qoLastTick >= 150)
      {
         this.qoLastTick = getTimer();
         if(_root.qoTryInstallHook())
         {
            _root.qoAttachTagWatchers(_root,0);
            this.removeMovieClip();
         }
      }
   };
}
'''
script_dir = work / 'scripts/frame_1'
script_dir.mkdir(parents=True, exist_ok=True)
(script_dir / 'DoAction.as').write_text(script, encoding='utf-8')
compiled = work / 'compiled.swf'
subprocess.run([args.java, '-Djava.awt.headless=true', '-jar', str(root / 'build/tools/ffdec/ffdec-cli.jar'), '-importScript', str(base), str(compiled), str(work / 'scripts')], check=True)
data = compiled.read_bytes()
compiled_body = zlib.decompress(data[8:]) if data[:3] == b'CWS' else data[8:]
actions = [payload for kind, payload, _ in tags(compiled_body) if kind == 12]
assert len(actions) == 1 and actions[0][-1:] == b'\x00'
new_body = body[:header_length]
changed = 0

def push(*values):
    data = b''
    for value in values:
        data += b'\x00' + value.encode('utf-8') + b'\x00' if isinstance(value, str) else b'\x07' + struct.pack('<i', value)
    return b'\x96' + struct.pack('<H', len(data)) + data

# Same explicit array construction and separate DoAction as the native QO4 POC.
init_actions = (push('_root') + b'\x1c' + push('m_FG_OutfitTags', 0, 'Array')
                + b'\x40\x4f' + push('_root') + b'\x1c'
                + push('qoHookState', 'QO5 bridge-initialized') + b'\x4f\x00')
(work / 'InitBridge.as').write_text('_root.m_FG_OutfitTags = new Array();\n_root.qoHookState = "QO5 bridge-initialized";\n', encoding='utf-8')
for kind, payload, raw in tags(body):
    if kind == 12 and b'm_FG_ItemInfo' in payload and b'fc_initInventory' in payload:
        assert payload[-1:] == b'\x00'
        new_body += tag(12, init_actions) + raw + tag(12, actions[0])
        changed += 1
    else:
        new_body += raw
assert changed == 1
output = root / 'src/Libs/UI/Inventory.gfx'
output.write_bytes(original[:4] + struct.pack('<I', len(new_body) + 8) + zlib.compress(new_body))
print('Inserted QO5 bridge and guarded renderer hook; every original tag retained byte-for-byte.')
