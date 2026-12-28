"""Wi-Fi analyzer falls back to driver scan results when bsslist is empty."""
from pathlib import Path
import os
import shutil
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]
GUI = ROOT / 'decompressed/gui_file'
LUA = shutil.which('luajit') or shutil.which('lua') or shutil.which('lua5.1')


class WifiAnalyzer(unittest.TestCase):
    def test_modal_uses_driver_scan_fallback(self):
        modal = (GUI / 'www/docroot/modals/wireless-modal.lp').read_text()
        self.assertIn('driverScanRows(scanIface)', modal)
        self.assertIn('scanresults', modal)
        self.assertIn('getAcsData(cradio, true, ngx.req.get_post_args().iface)', modal)

    @unittest.skipUnless(LUA, 'lua not available')
    def test_parse_scanresults(self):
        script = r'''
local helper = dofile(os.getenv("HELPER_PATH"))
local rows = helper.parse_scanresults(table.concat({
  'SSID: "Neighbour"',
  'Mode: Managed   RSSI: -82 dBm   SNR: 7 dB       noise: -89 dBm  Flags: RSSI on-channel  Channel: 112/80',
  'BSSID: 00:11:22:33:44:55',
  '',
  'SSID: ""',
  'Mode: Managed   RSSI: -70 dBm   SNR: 20 dB  Channel: 36',
  'SSID: "Broken"',
}, "\n"))
assert(#rows == 2)
assert(rows[1].ssid == "Neighbour" and rows[1].channel == "112")
assert(rows[1].chan_descr == "112/80" and rows[1].rssi == "-82")
assert(rows[2].ssid == "" and rows[2].channel == "36" and rows[2].rssi == "-70")
print("ok")
'''
        env = dict(os.environ, HELPER_PATH=str(GUI / 'www/lua/wifi_analyzer_helper.lua'))
        result = subprocess.run([LUA, '-e', script], capture_output=True, text=True, env=env)
        self.assertEqual(result.returncode, 0, result.stderr)


if __name__ == '__main__':
    unittest.main()
