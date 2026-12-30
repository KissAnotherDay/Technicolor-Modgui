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

    def test_vendor_response_before_modal_output(self):
        modal = (GUI / "www/docroot/modals/modgui-modal.lp").read_text()
        handler = modal.index('post_args.action == "getVendor"')
        self.assertLess(handler, modal.index('require("web.lp")'))
        self.assertLess(handler, modal.index("createHeader"))
        block = modal[handler:modal.index('local lp = require("web.lp")')]
        self.assertLess(block.index("ngx.status"), block.index("ngx.print"))
        self.assertLess(block.index("ngx.header.content_type"), block.index("ngx.print"))
        self.assertIn("return ngx.exit(ngx.OK)", block)
        self.assertNotIn("ngx.exit(ngx.HTTP_NOT_FOUND)", modal)

    def test_vendor_guard_only_parses_urlencoded_post(self):
        # get_post_args() at the top must not touch multipart file uploads
        # (or any non-urlencoded POST): those fall through to the handlers
        # below, while the vendor answer stays before any modal output.
        lua = shutil.which("lua") or shutil.which("luajit")
        if not lua:
            self.skipTest("lua not available")
        modal = (GUI / "www/docroot/modals/modgui-modal.lp").read_text()
        head = modal[modal.index("-- Vendor lookup"):
                     modal.index('local lp = require("web.lp")')]
        self.assertLess(head.index("ngx.var.content_type"),
                        head.index("ngx.req.get_post_args()"))
        self.assertEqual(head.count("ngx.req.get_post_args()"), 1)
        for content_type, expected in [
            ("application/x-www-form-urlencoded; charset=UTF-8",
             ["true", "0", "200", "VendorX"]),
            ("multipart/form-data; boundary=----x",
             ["false", "nil", "nil", ""]),
            ("application/json", ["false", "nil", "nil", ""]),
            (None, ["false", "nil", "nil", ""]),
        ]:
            ct = "nil" if content_type is None else repr(content_type)
            script = f"""
local parsed, exited, out = false, nil, {{}}
ngx = {{ OK = 0, HTTP_OK = 200, HTTP_NOT_FOUND = 404, header = {{}},
  req = {{ get_method = function() return "POST" end,
    get_post_args = function() parsed = true
      return {{ action = "getVendor", mac = "5c:3c:27:11:22:33" }} end }},
  var = {{ content_type = {ct} }},
  print = function(s) out[#out + 1] = s end,
  exit = function(code) exited = code return code end }}
string.untaint = function(value) return value end
package.loaded["vendor_helper"] =
  {{ lookup = function(mac) return "VendorX" end }}
local function run()
""" + head + """
end
run()
print(tostring(parsed), tostring(exited), tostring(ngx.status),
  table.concat(out))
"""
            result = subprocess.run([lua, "-e", script], check=True,
                                    capture_output=True, text=True)
            self.assertEqual(result.stdout.rstrip("\n").split("\t"), expected,
                             content_type)


if __name__ == "__main__":
    unittest.main()
