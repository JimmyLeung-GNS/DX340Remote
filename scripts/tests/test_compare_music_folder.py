"""Offline checks using invented labels. No Android or Bluetooth dependency."""
from contextlib import redirect_stderr, redirect_stdout
import importlib.util
import io
import json
from pathlib import Path
import tempfile
import unittest
import xml.etree.ElementTree as ET


spec = importlib.util.spec_from_file_location(
    'music_compare', Path(__file__).parents[1] / 'compare-music-folder.py')
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)


def capture(wait=False, folder='Private folder', names=('Private.flac', '私の曲.wav'), offset=0):
    root = ET.Element('hierarchy', rotation='0')

    def node(parent, label, y, enabled=True, clickable=False, selected=False, height=40):
        return ET.SubElement(parent, 'node', {
            'package': m.PACKAGE, 'content-desc': label,
            'enabled': str(enabled).lower(), 'clickable': str(clickable).lower(),
            'selected': str(selected).lower(), 'bounds': f'[0,{y}][360,{y + height}]'})

    app = node(root, '', 0, height=810)
    node(app, folder, 20)
    if wait:
        node(app, 'Cancel connection', 70, clickable=True)
        node(app, 'Reconnecting…', 70)
    else:
        for control in m.TOOLS:
            node(app, control, 20, clickable=True)
        node(app, 'Music', 70, clickable=True, selected=True)
    listing = node(app, '', 160, height=470)
    for i, name in enumerate(names):
        node(listing, ('Unavailable' if wait else 'Play') + '\n' + name,
             160 + 40 * i + offset, enabled=not wait, clickable=not wait)
    node(app, 'Open Player, Private.flac', 640, clickable=True)
    node(app, 'Play', 640, clickable=True)
    node(app, 'Library\nTab 2 of 4', 700, selected=True, clickable=True)
    return ET.tostring(root, encoding='utf-8', xml_declaration=True)


class FolderComparisonTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        self.before = self.save('before', capture())
        self.retry = self.save('during', capture(True))
        self.after = self.save('after', capture())

    def save(self, name, content):
        path = self.root / ('Private-' + name + '.xml')
        path.write_bytes(content)
        return str(path)

    def review(self, expected, *options):
        stream = io.StringIO()
        with redirect_stderr(stream), redirect_stdout(stream):
            code = m.main([self.before, self.after, *options])
        output = stream.getvalue()
        self.assertEqual(code, expected, output)
        for marker in ('Private', '私の曲', str(self.root), 'Traceback'):
            self.assertNotIn(marker, output)
        return output

    def test_accepts_matching_enabled_songs_with_multiple_unavailable_frames(self):
        self.save('before', b'\xef\xbb\xbf' + capture() + b'\nUI hierchary dumped to: /dev/tty')
        data = json.loads(self.review(0, '--during', self.retry, '--during', self.retry))
        self.assertEqual(data['visibleTracks'], 2)
        self.assertEqual(data['disabledRetrySamples'], 2)
        self.assertTrue(data['matchingRowsAndBounds'] and data['controlsRestored'])

    def test_no_retry_capture_makes_no_disabled_claim(self):
        self.assertEqual(json.loads(self.review(0))['disabledRetrySamples'], 0)
        self.save('before', capture(folder='Music'))
        self.save('after', capture(folder='Music'))
        self.review(0)

    def test_rejects_intermediate_movement_even_if_return_is_perfect(self):
        self.save('during', capture(True, offset=1))
        self.assertIn('positions changed', self.review(1, '--during', self.retry))
        self.review(0)

    def test_accepts_waiting_phase_with_the_same_disabled_list(self):
        status = 'Reconnecting…'.encode()
        wait = 'Waiting for player…'.encode()
        other = self.save('waiting', capture(True).replace(status, wait))
        self.review(0, '--during', self.retry, '--during', other)
        self.save('waiting', capture(True).replace(status, b'Connect'))
        self.review(1, '--during', other)

    def test_rejects_disabled_or_offscreen_source_or_navigation_controls(self):
        for control in ('Library\nTab 2 of 4', 'Music', *m.TOOLS):
            for key, value in [('enabled', 'false'), ('bounds', '[0,850][360,910]')]:
                root = ET.fromstring(capture())
                node = next(n for n in root.iter('node') if n.get('content-desc') == control)
                node.set(key, value)
                self.save('after', ET.tostring(root))
                self.review(1)

    def test_rejects_identical_rows_overlapping_toolbar_or_outside_list(self):
        for offset in (-80, -1, 410):
            for name in ('before', 'after'):
                self.save(name, capture(offset=offset))
            self.review(1)

    def test_changed_heading_track_order_or_target_fails(self):
        for data in [capture(folder='Other'), capture(names=('私の曲.wav', 'Private.flac')),
                     capture(names=('Private.flac', 'Private.flac')), capture(names=('One',)),
                     capture(names=()), capture(offset=1), capture(offset=-120), capture(offset=500)]:
            self.save('after', data)
            self.review(1)

    def test_missing_controls_wrong_application_or_tab_fails(self):
        for source, target in [(b'Reload folder', b'Show entire folder'), (b'Library', b'Player'),
                               (b'Search this folder', b'Private'), (b'Back to parent', b''),
                               (m.PACKAGE.encode(), b'Private'), (b'rotation="0"', b'rotation="1"'),
                               (b'Play&#10;', b'Browse&#10;'), (b'Play&#10;', b'Private&#10;'),
                               (b'[0,160][360,200]', b'[0,160][0,160]')]:
            self.assertIn(source, capture())
            self.save('after', capture().replace(source, target, 1))
            self.review(1)

    def test_enabled_songs_or_inactive_cancel_during_wait_fail(self):
        for source, target in [(b'enabled="false"', b'enabled="true"'),
                               (b'clickable="true"', b'clickable="false"'),
                               (b'Cancel connection', b'Private'), (b'Unavailable', b'Play')]:
            self.save('during', capture(True).replace(source, target, 1))
            self.review(1, '--during', self.retry)
        self.review(1, '--during', self.before)

    def test_bounds_and_parser_errors_do_not_leak_paths_or_names(self):
        for payload in [capture() * 2, b'<hierarchy><!--Private--></hierarchy>',
                        b'<!DOCTYPE x>' + capture(), b'x' * (m.LIMIT + 1)]:
            self.save('after', payload)
            self.review(1)
        for payload in [b'<hierarchy><Private></hierarchy>', b'\xffPrivate']:
            self.save('after', payload)
            self.review(2)
        Path(self.after).unlink()
        self.review(2)


if __name__ == '__main__':
    unittest.main()
