"""DGA4331-only cards and priority bug fixes must not affect other models."""
from pathlib import Path
import shlex
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
GUI = ROOT / 'decompressed/gui_file'
LUA = shutil.which('luajit') or shutil.which('lua') or shutil.which('lua5.1')


class StaticChecks(unittest.TestCase):
    def test_wpa3_password_field_and_validation(self):
        modal = (GUI / 'www/docroot/modals/wireless-modal.lp').read_text()
        self.assertIn('"wpa3-psk", "wpa2-wpa3-psk"', modal)
        self.assertIn('monitor-wpa3-psk monitor-wpa2-wpa3-psk', modal)

    def test_wifi_nsc_switch_and_stale_standard_minimum(self):
        eco = (GUI / 'www/docroot/modals/eco-modal.lp').read_text()
        self.assertIn('match("4331")', eco[eco.index('WiFi NSC') - 300:eco.index('WiFi NSC')])
        radio = (GUI / 'usr/share/transformer/mappings/rpc/wireless.radio.map').read_text()
        self.assertIn('staModeMap[value] or "none"', radio)

    def test_empty_model_never_matches_and_cards_registered(self):
        for name in ('02_specific.sh', '03_various.sh', '05_app.sh'):
            source = (GUI / 'etc/modgui_scripts' / name).read_text()
            self.assertEqual(source.count('[ -z "${device_type##'),
                             source.count('[ -n "$device_type" ] && [ -z "${device_type##'), name)
        unlock = (GUI / 'usr/share/transformer/scripts/unlock_and_refresh_web_config.lua').read_text()
        self.assertIn("name = 'wifi6modal'", unlock)
        self.assertIn("card = '019_wifi6.lp', modal = 'wifi6modal'", unlock)
        self.assertIn("card = '022_ledmap.lp', modal = 'diagnosticsledsmodal'", unlock)

    def test_opkg_19_reinstall_is_idempotent_and_probe_has_timeout(self):
        source = (GUI / 'etc/modgui_scripts/02_specific.sh').read_text()
        self.assertIn('--connect-timeout 5 --max-time 15', source)
        functions = source[source.index('append_missing_opkg_feeds()'):source.index('ledfw_extract()')]
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / 'opkg').mkdir()
            conf = root / 'opkg.conf'
            conf.write_text('arch all 100\narch all 100\narch arm_cortex-a9_neon 300\n'
                            'arch arm_cortex-a9_neon 300\nsrc/gz keep https://example.invalid/x\n')
            private = functions.replace('/etc/opkg', str(root / 'opkg'))
            for directory in ('/var/opkg-lists', '/tmp/opkg-lists', '/usr/lib/opkg/lists'):
                private = private.replace(directory, str(root / 'cache'))
            script = private + '''
logecho() { :; }
cpu_type=armv7l
marketing_version=19.4
uname() { echo 4.1.38; }
uci() { echo VCNT-3; }
curl() { return 1; }
opkg() { echo 'arch brcm963xx 100'; }
apply_right_opkg_repo
apply_right_opkg_repo
:
'''
            subprocess.run(['sh', '-c', script], check=True, capture_output=True, text=True)
            lines = conf.read_text().splitlines()
            for line in ('arch all 100', 'arch arm_cortex-a9 200', 'arch arm_cortex-a9_neon 300'):
                self.assertEqual(lines.count(line), 1, line)
            for feed in ('chaos_calmer_base', 'chaos_calmer_packages', 'chaos_calmer_luci',
                         'chaos_calmer_routing', 'chaos_calmer_telephony'):
                self.assertEqual(sum(1 for line in lines if line.startswith(f'src/gz {feed} ')), 1, feed)
            self.assertIn('src/gz keep https://example.invalid/x', lines)


@unittest.skipUnless(LUA, 'Lua required')
class LuaChecks(unittest.TestCase):
    def run_lua(self, script):
        result = subprocess.run([LUA, '-'], input=script, text=True, capture_output=True)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_helper_classification_stats_and_led_order(self):
        script = r'''
local values = {
  ['uci.env.var.prod_friendly_name'] = 'MediaAccess DGA4331',
}
local fields = {
  radio_2G = {supported_frequency_bands='2.4GHz', supported_standards='bgnax', standard='bgnax',
    admin_state='1', channel='6', channel_width='20', phy_rate='286800', max_phy_rate='286800'},
  radio_5G = {supported_frequency_bands='5GHz', supported_standards='anacax', standard='anac',
    admin_state='1', channel='36', used_channels='36 40 44 48', channel_width='80',
    phy_rate='1201000', max_phy_rate='2402000', max_target_power_adjusted='23'},
}
local stats = {tx_bytes='1048576', rx_bytes='2097152', tx_packets='100', rx_packets='100',
  tx_errors='1', rx_errors='1', tx_discards='0', rx_discards='0'}
local tables = {
  ['rpc.wireless.ssid.'] = {{paramindex='@wl0', radio='radio_2G'}, {paramindex='@wl1', radio='radio_5G'}},
  ['rpc.wireless.ap.'] = {{paramindex='@ap0', ssid='wl0'}, {paramindex='@ap1', ssid='wl1'},
    {paramindex='@ap2', ssid='wl1'}},
  ['rpc.wireless.ap.@ap0.station.'] = {
    {paramindex='@aa', state='Authenticated Associated', capabilities='802.11n 2x2', rssi='-60', flags='x'}},
  ['rpc.wireless.ap.@ap1.station.'] = {
    {paramindex='@bb', state='Authenticated Associated', capabilities='802.11ax 2x2 80MHz', rssi='-50', flags='x'},
    {paramindex='@cc', state='Authenticated Associated', capabilities='802.11ac 2x2', rssi='-55', flags='x'}},
  -- Same ax client on a second 5 GHz AP must not be counted twice.
  ['rpc.wireless.ap.@ap2.station.'] = {
    {paramindex='@bb', state='Authenticated Associated', capabilities='802.11ax', rssi='-51', flags='x'}},
  ['rpc.Leds.Led.'] = {
    {Name='voip', Status='Off', Color='None'}, {Name='power', Status='On', Color='Orange'},
    {Name='wireless', Status='Blinking', Color='Green'}, {Name='broadband', Status='On', Color='Green'}},
}
package.preload.datamodel = function() return {
  get = function(path)
    if values[path] then return {{value = values[path]}} end
    local radio, field = path:match('^rpc%.wireless%.radio%.@([^%.]+)%.stats%.(.+)$')
    if radio then return stats[field] and {{value = stats[field]}} or nil end
    radio, field = path:match('^rpc%.wireless%.radio%.@([^%.]+)%.(.+)$')
    if radio then return fields[radio][field] and {{value = fields[radio][field]}} or nil end
    return tables[path] and {} or nil
  end,
  getPN = function() return {{path='rpc.wireless.radio.@radio_5G.'},
    {path='rpc.wireless.radio.@radio_2G.'}} end,
} end
package.preload['web.content_helper'] = function() return {
  convertResultToObject = function(path) return tables[path] or {} end,
  getExactContent = function() end,
} end
'''
        script += f'local helper = assert(loadfile({str(GUI / "www/lua/dga4331_helper.lua")!r}))()\n'
        script += r'''
assert(helper.is_dga4331())
assert(helper.classify('802.11ax 2x2') == 'ax')
assert(helper.classify('802.11ac') == 'ac')
assert(helper.classify('802.11n HT') == 'n')
assert(helper.classify('802.11g') == 'other')
assert(helper.format_bytes('1048576') == '1.0 MB')
assert(helper.format_phy('1201000') == '1201 Mbps')
local radios, totals = helper.wifi6()
assert(#radios == 2 and radios[1].supported_frequency_bands == '2.4GHz')
assert(radios[1].ax_active and not radios[2].ax_active and radios[2].ax_supported)
assert(radios[2].clients.ax == 1 and radios[2].clients.ac == 1 and radios[2].clients.total == 2)
assert(totals.total == 3 and totals.ax == 1 and totals.n == 1)
assert(radios[1].error_pct == 1)
local leds = helper.leds()
assert(leds[1].name == 'power' and leds[2].name == 'broadband' and leds[4].name == 'voip')
'''
        self.run_lua(script)

    def test_limiter_hides_new_cards_on_other_models(self):
        script = r'''
package.preload.datamodel = function() return {get = function() return nil end} end
package.preload['web.content_helper'] = function() return {getExactContent = function() end} end
'''
        script += f'local limiter = assert(loadfile({str(GUI / "www/lua/cards_limiter.lua")!r}))()\n'
        script += r'''
assert(limiter.card_limited({isDGA4331=false}, 'wifi6.lp'))
assert(limiter.card_limited({isDGA4331=false}, '022_ledmap.lp'))
assert(not limiter.card_limited({isDGA4331=true}, 'wifi6.lp'))
assert(not limiter.card_limited({isDGA4331=false}, 'wireless.lp'))
'''
        self.run_lua(script)

    def test_cards_render_only_on_dga4331(self):
        for card, marker in (('019_wifi6.lp', 'ax 2'), ('022_ledmap.lp', 'power')):
            script = r'''
local is4331 = IS4331
local output = ''
T = function(s) return s end
gettext = {textdomain = function() end}
ngx = {print = function(...) for i = 1, select('#', ...) do
    local v = select(i, ...); output = output .. (type(v) == 'table' and table.concat(v) or tostring(v))
  end end,
  ctx = {session = {hasAccess = function() return true end}}}
package.preload['web.ui_helper'] = function() return {
  createCardHeader = function(title) return '<h>' .. title .. '</h>' end,
  createSimpleLight = function(_, text) return '<p>' .. text .. '</p>' end,
} end
package.preload.dga4331_helper = function() return {
  is_dga4331 = function() return is4331 end,
  wifi6 = function() return {{supported_frequency_bands='5GHz', name='radio_5G', standard='anacax',
    ax_supported=true, ax_active=true, channel='36', requested_channel='', channel_width='80',
    requested_channel_width='', admin_state='1', clients={ax=2, ac=1, n=0, other=0, total=3}}},
    {ax=2, ac=1, n=0, other=0, total=3} end,
  leds = function() return {{name='power', label='power', status='On', color='Green', brightness='100'}} end,
} end
'''
            script += f'assert(loadfile({str(GUI / "www/cards" / card)!r}))()\n'
            self.run_lua(script.replace('IS4331', 'true') +
                         f"assert(output:find({marker!r}, 1, true), output)\n")
            self.run_lua(script.replace('IS4331', 'false') + "assert(output == '', output)\n")


if __name__ == '__main__':
    unittest.main()
