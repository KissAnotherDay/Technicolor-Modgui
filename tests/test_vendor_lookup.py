import shutil
import subprocess
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
GUI = ROOT / "decompressed/gui_file"


class VendorLookupTest(unittest.TestCase):
    def test_helper_normalizes_cache_and_fetch(self):
        lua = shutil.which("lua") or shutil.which("luajit")
        if not lua:
            self.skipTest("lua not available")
        script = f"""
package.path = {str(GUI / 'www/lua/?.lua')!r} .. ";" .. package.path
local v = require("vendor_helper")
assert(v.normalize("5C-3C-27-11-22-33") == "5c:3c:27:11:22:33")
assert(v.normalize("5c:3c:27:11:22:33;id") == nil)
local cache = os.tmpname()
local f = io.open(cache, "w")
f:write("Samsung Electronics Co.,Ltd|5C:3C:27:11:22:33\\n"); f:close()
assert(v.lookup("5c:3c:27:11:22:33", cache,
  function() error("cache miss") end) == "Samsung Electronics Co.,Ltd")
os.remove(cache)
assert(v.lookup("5C:3C:27:AA:BB:CC", cache,
  function() return "Samsung Electronics Co.,Ltd" end)
  == "Samsung Electronics Co.,Ltd")
os.remove(cache)
"""
        subprocess.run([lua, "-e", script], check=True)

    def test_modal_uses_helper_without_shell_grep(self):
        modal = (GUI / "www/docroot/modals/modgui-modal.lp").read_text()
        self.assertIn('require("vendor_helper").lookup', modal)
        self.assertNotIn("grep -qi", modal)


if __name__ == "__main__":
    unittest.main()
