"""Device list: edit fields stay hidden until the pencil is clicked."""
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import unittest

MODAL = (Path(__file__).resolve().parents[1]
         / 'decompressed/gui_file/www/docroot/modals/device-modal.lp')


class DeviceEditPencil(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.source = MODAL.read_text()

    def test_edit_fields_hidden_by_default(self):
        self.assertIn('.dev-edit{display:none', self.source)
        self.assertIn('.dev-edit.open{display:block}', self.source)
        self.assertIn('fa fa-pencil dev-pencil', self.source)

    def test_values_shown_as_text(self):
        self.assertIn('dev-hostname-text', self.source)
        self.assertIn('dev-priority-text', self.source)

    def test_pencil_toggles_edit_without_collapsing(self):
        handler = self.source[self.source.index('$(".dev-pencil")'):]
        handler = handler[:handler.index('$(".dev-save")')]
        self.assertIn('event.preventDefault()', handler)
        self.assertIn('event.stopPropagation()', handler)
        self.assertIn('item.prop("open", true)', handler)
        self.assertIn('toggleClass("open")', handler)

    def test_no_new_line_comments_in_script(self):
        script = self.source[self.source.index('<script>'):]
        added = [line for line in script.splitlines()
                 if 'dev-pencil' in line or 'dev-hostname-text' in line
                 or 'dev-priority-text' in line]
        for line in added:
            self.assertNotIn('//', line.replace('https://', ''))

    @unittest.skipUnless(shutil.which('node'), 'Node.js required')
    def test_script_syntax_and_minified_join(self):
        script = self.source[self.source.index('<script>') + len('<script>'):]
        script = script[:script.index('</script>')]
        # The .lp escapes line ends; the browser sees the unescaped text.
        script = script.replace('\\\n', '\n')
        # The CI JS minifier strips line comments before joining lines.
        stripped = re.sub(r'(?m)^\s*//.*$', '', script)
        for label, text in (('plain', script),
                            ('joined', re.sub(r'\n\s*', ' ', stripped))):
            with tempfile.NamedTemporaryFile('w', suffix='.js') as handle:
                handle.write(text)
                handle.flush()
                result = subprocess.run(['node', '--check', handle.name],
                                        text=True, capture_output=True)
            self.assertEqual(result.returncode, 0, label + ': ' + result.stderr)


if __name__ == '__main__':
    unittest.main()
