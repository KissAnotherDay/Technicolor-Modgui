"""Ethernet speed card is available on every model with Ethernet ports."""
from pathlib import Path
import shutil
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]
GUI = ROOT / 'decompressed/gui_file'
LUA = shutil.which('luajit') or shutil.which('lua') or shutil.which('lua5.1')


class EthernetCard(unittest.TestCase):
    def test_card_modal_registered_and_sorted_after_lan(self):
        unlock = (GUI / 'usr/share/transformer/scripts/unlock_and_refresh_web_config.lua').read_text()
        self.assertIn("name = 'ethernetspeedmodal'", unlock)
        self.assertIn("card = '023_ethernet.lp', modal = 'ethernetspeedmodal'", unlock)
        cards = (GUI / 'www/lua/cards.lua').read_text()
        self.assertIn('card == "023_ethernet.lp" then return "005_LAN~"', cards)
        self.assertIn('{card = "023_ethernet.lp", modal = "/modals/ethernet-speed-modal.lp"}', cards)
        limiter = (GUI / 'www/lua/cards_limiter.lua').read_text()
        self.assertNotIn('023_ethernet', limiter)

    def test_modal_writes_speed_and_duplex_with_enum_validation(self):
        modal = (GUI / 'www/docroot/modals/ethernet-speed-modal.lp').read_text()
        self.assertIn('"uci.ethernet.port.@" .. port.name .. ".speed"', modal)
        self.assertIn('"uci.ethernet.port.@" .. port.name .. ".duplex"', modal)
        self.assertIn('getValidateInEnumSelect', modal)
        self.assertNotIn('"1000"', modal)
        self.assertIn('/etc/init.d/ethernet reload', modal)
        for value in ('"auto"', '"10"', '"100"', '"full"', '"half"'):
            self.assertIn(value, modal)


    @unittest.skipUnless(LUA, 'lua not available')
    def test_helper_ports(self):
        script = r'''
package.preload["datamodel"] = function()
  return { get = function(path)
    if path == "uci.ethernet.port." then return {} end
    local values = {
      ["sys.eth.port.@eth0.status"] = "up", ["sys.eth.port.@eth0.speed"] = "1000",
      ["sys.eth.port.@eth4.status"] = "down", ["sys.eth.port.@eth4.speed"] = "0",
    }
    if values[path] then return {{value = values[path]}} end
    return nil
  end }
end
package.preload["web.content_helper"] = function()
  return { convertResultToObject = function()
    return {
      {paramindex = "eth4", enable = "1", speed = "auto", duplex = "full", wan = "1"},
      {paramindex = "@eth0", enable = "1", speed = "100", duplex = "half", wan = ""},
    }
  end }
end
local real_open = io.open
io.open = function(path)
  local files = {
    ["/sys/class/net/eth0/carrier"] = "1", ["/sys/class/net/eth0/speed"] = "1000",
    ["/sys/class/net/eth4/carrier"] = "0", ["/sys/class/net/eth4/speed"] = "0",
  }
  if files[path] then
    return { read = function() return files[path] end, close = function() end }
  end
  return real_open(path)
end
local helper = dofile(os.getenv("HELPER_PATH"))
local ports = helper.ports()
assert(#ports == 2 and ports[1].name == "eth0" and ports[1].speed == "100")
assert(ports[1].link_speed == "1000" and ports[1].status == "up" and not ports[1].wan)
assert(ports[2].name == "eth4" and ports[2].wan and ports[2].status == "down")
print("ok")
'''
        import os
        env = dict(os.environ, HELPER_PATH=str(GUI / 'www/lua/ethernet_helper.lua'))
        result = subprocess.run([LUA, '-e', script], capture_output=True, text=True, env=env)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn('ok', result.stdout)


if __name__ == '__main__':
    unittest.main()
