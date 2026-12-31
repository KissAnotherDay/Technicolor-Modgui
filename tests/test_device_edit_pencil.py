"""Device list: edit fields stay hidden until the pencil is clicked."""
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
MODAL = ROOT / 'decompressed/gui_file/www/docroot/modals/device-modal.lp'
FA_CSS = (ROOT / 'decompressed/gui_file/www/docroot/css'
          / 'font-awesome-all-5.7.2.css')


class DeviceEditPencil(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.source = MODAL.read_text()

    def test_edit_fields_hidden_by_default(self):
        self.assertIn('.dev-edit{display:none', self.source)
        self.assertIn('.dev-edit.open{display:block}', self.source)
        # Boxed button, not a bare icon: clear click target, and
        # type="button" so it never submits the surrounding form.
        self.assertIn('<button type="button" class="dev-pencil"', self.source)
        self.assertIn('<i class="fa fa-pencil-alt"></i></button>', self.source)
        pencil_css = self.source[self.source.index('.dev-pencil{'):]
        pencil_css = pencil_css[:pencil_css.index('}')]
        self.assertIn('border:1px solid', pencil_css)
        self.assertIn('border-radius:', pencil_css)
        self.assertIn('min-width:30px', pencil_css)

    def test_modal_icons_exist_in_bundled_fontawesome(self):
        # FA5 renamed fa-pencil to fa-pencil-alt; a missing class renders
        # an invisible glyph, so every icon used here must exist in the CSS.
        css = FA_CSS.read_text()
        icons = set(re.findall(r'\bfa (fa-[a-z0-9-]+)', self.source))
        self.assertIn('fa-pencil-alt', icons)
        for icon in sorted(icons):
            self.assertIn('.%s:before' % icon, css, icon)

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

    def test_save_exits_edit_mode_but_error_stays(self):
        save = self.source[self.source.index('$(".dev-save")'):]
        save = save[:save.index('var cache')]
        # No-change and success both show the check, then close editing.
        self.assertEqual(save.count('box.removeClass("open")'), 2)
        error = save[save.index('error: function'):]
        self.assertNotIn('removeClass', error)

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
