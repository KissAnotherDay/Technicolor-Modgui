"""Render storage availability and architecture-specific USB requirements."""
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

MODAL = Path(__file__).resolve().parents[1] / 'decompressed/gui_file/www/docroot/modals/applications-modal.lp'


class InstallerStorage(unittest.TestCase):
    def test_unlimited_tmpfs_uses_ram_without_overriding_full_filesystems(self):
        source = (MODAL.parents[3] / "usr/share/transformer/scripts/appInstallRemoveUtility.sh").read_text()
        function = source[source.index("require_free_space() {"):source.index("\nadblock_cleanup_dns()")]
        cases = (
            ("tmpfs", 0, 0, "MemAvailable: 70000 kB\n", True),
            ("tmpfs", 0, 0, "MemAvailable: 30000 kB\n", False),
            ("tmpfs", 65536, 0, "MemAvailable: 70000 kB\n", False),
            ("ext4", 0, 0, "MemAvailable: 70000 kB\n", False),
            ("tmpfs", 0, 0, "MemFree: 10000 kB\nBuffers: 10000 kB\nCached: 30000 kB\n", True),
        )
        for filesystem, total, free, memory, expected in cases:
            with self.subTest(filesystem=filesystem, total=total, memory=memory), tempfile.TemporaryDirectory() as directory:
                root = Path(directory)
                (root / "mounts").write_text(f"tmpfs /tmp {filesystem} rw 0 0\n")
                (root / "meminfo").write_text(memory)
                private = function.replace("/proc/mounts", str(root / "mounts")).replace("/proc/meminfo", str(root / "meminfo"))
                script = private + '\ndf() { echo "Filesystem 1024-blocks Used Available Capacity Mounted"; echo "tmpfs DFTOTAL 0 DFFREE 0% /tmp"; }\nrequire_free_space 40960 /tmp/staging\n'
                script = script.replace("DFTOTAL", str(total)).replace("DFFREE", str(free))
                result = subprocess.run(["sh", "-c", script], capture_output=True, text=True)
                self.assertEqual(result.returncode == 0, expected, result.stdout + result.stderr)


@unittest.skipUnless(shutil.which('lua'), 'Lua interpreter required')
class ExtensionsStorage(unittest.TestCase):
    def render(self, cpu, mode):
        harness = r'''
T = function(text) return text end
gettext = {textdomain = function() end}
ngx = {var = {host = 'gateway.test'}, req = {get_method = function() return 'GET' end},
    print = function(value) io.write(type(value) == 'table' and table.concat(value) or value) end}
package.preload.datamodel = function() return {get = function(path)
    return {{value = path:find('Supported$') and '1' or (path:find('CPUtype') and arg[2] or '19.4')}}
end} end
package.preload['web.content_helper'] = function() return {getExactContent = function(params)
    for key in pairs(params) do params[key] = '0' end
end} end
package.preload['web.ui_helper'] = function() return setmetatable({}, {__index = function()
    return function() return '' end
end}) end
package.preload['tch.posix'] = function()
    if arg[3] == 'missing' then error('module unavailable') end
    return {statvfs = function(path)
        if arg[3] == 'failed' then error('device removed') end
        -- A much larger inactive bank must never be used as app capacity.
        assert(path ~= '/overlay', 'must measure active application filesystem')
        local blocks = ({['/usr'] = 1800, ['/tmp'] = 8192,
            ['/tmp/run/mountd/sda'] = 2097152, ['/tmp/run/mountd/sdb1'] = 256})[path]
        assert(blocks, path)
        return {f_bavail = arg[3] == 'zero' and 0 or blocks, f_bfree = 9999999,
            f_bsize = 4096, f_frsize = 4096}
    end}
end
io.popen = function() return {read = function() return '0' end, close = function() end} end
io.open = function(path)
    if path ~= '/proc/mounts' or arg[3] == 'missing' then return nil end
    local mounts = '/dev/root / squashfs ro 0 0\n/dev/sda /tmp/run/mountd/sda vfat rw,noatime 0 0\n' ..
        '/dev/sdb1 /tmp/run/mountd/sdb1 ext4 ro 0 0\n'
    return {lines = function() return mounts:gmatch('[^\n]+') end, close = function() end}
end
dofile(arg[1])
'''
        result = subprocess.run(['lua', '-', str(MODAL), cpu, mode], input=harness,
                                text=True, capture_output=True, timeout=10)
        self.assertEqual(result.returncode, 0, result.stderr)
        return result.stdout

    def test_usb_requirement_is_shown_on_the_usb_applications(self):
        # The available space moved to the Memory card/modal (www/lua/resource_usage.lua)
        html = self.render('mips', 'normal')
        self.assertNotIn('Internal storage', html)
        self.assertEqual(html.count('>USB required</span>'), 3)
        for title in ('aMule', 'Aria2 GUI', 'Transmission GUI'):
            card = html.split('<legend>' + title + '</legend>', 1)[1].split('</fieldset>', 1)[0]
            self.assertIn('>USB required</span>', card)

    def test_arm_downloaders_and_amule_report_usb_requirement(self):
        html = self.render('armv7l', 'normal')
        self.assertEqual(html.count('>USB required</span>'), 3)
        self.assertIn('<legend>aMule</legend>', html)


RESOURCE_USAGE = MODAL.parents[2] / 'lua/resource_usage.lua'


@unittest.skipUnless(shutil.which('lua'), 'Lua interpreter required')
class ResourceUsageStorage(unittest.TestCase):
    """Available space shown by the Memory card/modal: active filesystem plus every mounted USB drive."""

    def run_storage(self, mode, checks):
        harness = r'''
MODE = arg[2]
package.preload['tch.posix'] = function()
    if MODE == 'missing' then error('module unavailable') end
    return {statvfs = function(path)
        if MODE == 'failed' then error('device removed') end
        -- A much larger inactive bank must never be used as app capacity.
        assert(path ~= '/overlay', 'must measure active application filesystem')
        local blocks = ({['/usr'] = 1800, ['/tmp/run/mountd/sda'] = 2097152,
            ['/tmp/run/mountd/sdb1'] = 256})[path]
        assert(blocks, path)
        return {f_bavail = MODE == 'zero' and 0 or blocks, f_blocks = blocks * 2,
            f_bfree = 9999999, f_bsize = 4096, f_frsize = 4096}
    end}
end
io.open = function(path)
    if path ~= '/proc/mounts' or MODE == 'missing' then return nil end
    local mounts = '/dev/root / squashfs ro 0 0\n/dev/sda /tmp/run/mountd/sda vfat rw,noatime 0 0\n' ..
        '/dev/sdb1 /tmp/run/mountd/sdb1 ext4 ro 0 0\n/dev/sdc /mnt/other ext4 rw 0 0\n'
    return {lines = function() return mounts:gmatch('[^\n]+') end, close = function() end}
end
local usage = dofile(arg[1])
local internal, usb = usage.storage()
'''
        result = subprocess.run(['lua', '-', str(RESOURCE_USAGE), mode], input=harness + checks,
                                text=True, capture_output=True, timeout=10)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_active_filesystem_and_every_mounted_usb_drive(self):
        self.run_storage('normal', r'''
assert(internal.available == 1800 * 4096 and internal.total == 3600 * 4096)
assert(usage.format_storage(internal.available) == '7.0 MiB')
assert(usage.format_capacity(internal) == '7.0/14.1 MiB')
-- only the USB drives mounted by mountd are listed
assert(#usb == 2, #usb)
assert(usb[1].device == 'sda' and usage.format_storage(usb[1].available) == '8.00 GiB')
assert(usage.format_capacity(usb[1]) == '8.00/16.00 GiB')
assert(usb[2].device == 'sdb1' and usage.format_storage(usb[2].available) == '1.0 MiB')
''')

    def test_full_filesystem_shows_zero_instead_of_unknown(self):
        self.run_storage('zero', r'''
assert(internal.available == 0 and usage.format_storage(internal.available) == '0.0 MiB')
assert(usb[1].available == 0)
''')

    def test_failed_stats_render_unavailable(self):
        self.run_storage('failed', r'''
assert(internal.available == nil and usage.format_storage(internal.available) == '-')
assert(#usb == 2 and usb[1].device == 'sda' and usb[1].available == nil)
assert(usage.format_capacity(usb[1]) == '-')
''')

    def test_missing_posix_or_mounts_return_nothing(self):
        self.run_storage('missing', r'''
assert(next(internal) == nil and #usb == 0)
assert(usage.format_storage(internal.available) == '-')
''')


if __name__ == '__main__':
    unittest.main()