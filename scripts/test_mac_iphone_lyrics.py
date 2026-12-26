"""Isolated checks for simulator evidence. No paired devices are involved."""
import base64
import hashlib
import json
from pathlib import Path
import runpy
import tempfile
import unittest
from unittest.mock import patch
from uuid import uuid4
import zlib


restart = runpy.run_path(str(Path(__file__).with_name('check-lyric-restart.py')))
watch = runpy.run_path(str(Path(__file__).with_name('check-watch-reader.py')))


class RestartChecks(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        (self.root / 'artifacts').mkdir()
        (self.root / 'work').mkdir()
        self.data = self.root / ('dx340-lyrics-' + str(uuid4()))
        self.data.mkdir()
        key = 'a' * 64
        self.document = self.data / (key + '.json')
        self.message = self.data / 'offer.bin'
        rows = restart['ROWS'].copy()
        self.document.write_text(json.dumps(dict(version=1, key=key, offset=0, source='import',
                                                 lines=rows)), encoding='utf-8')
        rows[3] = dict(ms=410000, text='Saved version\n燈火')
        self.payload = dict(key='d' * 64, offset=0, lines=rows)

    def verify(self, mode):
        restart['verify'](self.data, mode, self.root)

    def test_same_recording_new_handle_and_translation(self):
        self.verify('lyrics-save')
        data = json.dumps(self.payload, ensure_ascii=False).encode()
        self.message.write_bytes(data)
        self.verify('lyrics-reopen')
        result = json.loads((self.root / 'artifacts/flutter-lyric-restart.json').read_text())
        self.assertEqual(result['status'], 'reopened')
        self.assertEqual(result['watchConnectivity'], 'not tested')
        self.assertEqual(result['offerSha256'], hashlib.sha256(data).hexdigest())
        self.assertEqual((self.root / 'work/lyric-offer.bin').read_bytes(), data)

    def test_no_automatic_send_or_second_file(self):
        self.message.write_bytes(b'{}')
        with self.assertRaisesRegex(ValueError, 'must not send'):
            self.verify('lyrics-save')
        self.message.unlink()
        (self.data / ('b' * 64 + '.json')).write_bytes(self.document.read_bytes())
        with self.assertRaisesRegex(ValueError, 'ambiguous'):
            self.verify('lyrics-save')

    def test_changed_saved_copy_does_not_pass(self):
        self.verify('lyrics-save')
        self.message.write_bytes(json.dumps(self.payload).encode())
        self.document.write_bytes(self.document.read_bytes() + b' ')
        with self.assertRaisesRegex(ValueError, 'changed the saved document'):
            self.verify('lyrics-reopen')

    def test_reject_old_clock_missing_translation_offset_and_unexpected_data(self):
        self.verify('lyrics-save')
        lines = self.payload['lines'].copy()
        lines[3] = dict(ms=410000, text='Saved version')
        for changes in [dict(key='a' * 64), dict(offset=1500), dict(lines=lines), dict(extra=1)]:
            self.message.write_bytes(json.dumps({**self.payload, **changes}).encode())
            with self.assertRaisesRegex(ValueError, 'Wrong version'):
                self.verify('lyrics-reopen')
        self.assertFalse((self.root / 'work/lyric-offer.bin').exists())


class WatchChecks(unittest.TestCase):
    def test_do_not_restore_the_song_until_the_waiting_screen_has_cleared(self):
        follow = watch['follow_songs']
        with tempfile.TemporaryDirectory() as temp:
            folder = Path(temp)
            seen = []

            def check(_, stage):
                if stage == 'waiting':
                    self.assertTrue((folder / 'drop').is_file())
                    self.assertFalse((folder / 'resume').exists())
                if stage == 'recovered':
                    self.assertTrue((folder / 'resume').is_file())
                    self.assertFalse((folder / 'dim').exists())
                if stage == 'dimmed':
                    self.assertTrue((folder / 'dim').is_file())
                    self.assertFalse((folder / 'raise').exists())
                if stage == 'raised':
                    self.assertTrue((folder / 'raise').is_file())
                seen.append(stage)

            def marker(_, folder, name):
                seen.append(name)

            with patch.dict(follow.__globals__, wait_for=marker, capture=check):
                follow('simulator', folder)
            self.assertEqual(seen[-10:], ['rejected-late', 'next', 'disconnected',
                                          'waiting', 'recovered', 'recovered',
                                          'dimmed', 'dimmed', 'raised', 'raised'])

    def test_missing_screen_is_required_before_loading_the_next_song(self):
        follow = watch['follow_songs']
        with tempfile.TemporaryDirectory() as temp:
            folder = Path(temp)
            seen = []

            def check(_, stage):
                seen.append(stage)
                if stage == 'missing':
                    self.assertTrue((folder / 'missing').is_file())
                    self.assertFalse((folder / 'next').exists())
                    raise RuntimeError('old words still visible')

            def marker(_, folder, name):
                seen.append(name)

            with patch.dict(follow.__globals__, wait_for=marker, capture=check):
                with self.assertRaisesRegex(RuntimeError, 'old words still visible'):
                    follow('simulator', folder)
            self.assertEqual(seen, ['loaded-0', 'start', 'loaded-1', 'file-before-clock', 'expired', 'changed',
                                    'accepted', 'offer', 'missing-rejected-late', 'missing'])
            self.assertFalse((folder / 'next').exists())

    def test_newest_regular_watch_with_an_available_runtime(self):
        def model(name, available=True):
            return dict(name=name, isAvailable=available, deviceTypeIdentifier='type-' + name)
        preferred = 'Apple Watch Series 11 (46mm)'
        latest = 'com.apple.CoreSimulator.SimRuntime.watchOS-26-10'
        devices = {
            'com.apple.CoreSimulator.SimRuntime.iOS-30-0': [model('iPhone')],
            'com.apple.CoreSimulator.SimRuntime.watchOS-26-9': [model('Old (46mm)')],
            latest: [model('Apple Watch Ultra'), model(preferred), model('Series X (46mm)', False)],
        }
        self.assertEqual(watch['choose'](devices), (preferred, 'type-' + preferred, latest))
        with self.assertRaisesRegex(RuntimeError, 'watchOS'):
            watch['choose']({latest: [model(preferred, False)]})

    def test_long_recording_contains_distinct_expiry_and_end_cues(self):
        rows = zlib.decompress(base64.b64decode(watch['long_file'](), validate=True)).splitlines()
        self.assertEqual(len(rows), 135)
        self.assertEqual(rows[-3], b'[06:50]Signal fires')
        self.assertEqual(rows[-1], b'[09:53]Last marker')
