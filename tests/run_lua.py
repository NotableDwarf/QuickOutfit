"""Run real Lua 5.1 tests using either installed or locally bundled Lupa."""
from pathlib import Path
import sys

root = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(root / "build/tools/python"))
from lupa.lua51 import LuaRuntime

lua = LuaRuntime(unpack_returned_tuples=True)
source = Path(sys.argv[1]) if len(sys.argv) > 1 else root / "src/Scripts/Startup/quick_outfit.lua"
lua.globals().arg = lua.table_from({1: str(source)})
lua.execute((root / "tests/outfit_tags.lua").read_text(encoding="utf-8"))
