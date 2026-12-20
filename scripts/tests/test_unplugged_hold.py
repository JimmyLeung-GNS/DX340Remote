"""Synthetic recorder directories only. No physical or Bluetooth acceptance."""
import hashlib
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest

SCRIPTS = Path(__file__).parents[1]
spec = importlib.util.spec_from_file_location('review', SCRIPTS / 'summarize-unplugged-hold.py')
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)

POWER = """Power Manager State:
  mWakefulness=Asleep
  mIsPowered=false
  mPlugType=0
  mLastWakeTime=1000 (old)
  mLastSleepTime=8000 (old)

Battery saver state:
  mIsPowered=true
"""
DISPLAY = """  DisplayDeviceInfo{"Internal", type INTERNAL, state OFF, FLAG_ALLOWED_TO_BE_DEFAULT_DISPLAY}
  mScreenState=OFF
"""
SERVICE = """  * ServiceRecord{ff u0 org.dx340.remote.host/.HostService}
    app=ProcessRecord{ff 2400:org.dx340.remote.host/u0a111}
    isForeground=true foregroundId=340 foregroundNoti=Notification()
  * ServiceRecord{cc u0 org.dx340.remote.host/.Other}
    isForeground=true foregroundId=340 foregroundNoti=Notification()
"""
MEDIA = ''.join(f'  package={package}\n    state=PlaybackState {{state=2, position={at}, speed=0.0}}\n'
                f'    metadata: size=7, description=private title {at}\n'
                for package, at in [('com.apple.android.music', 23), ('com.ibasso.music', 56)])
AUDIO = '- STREAM_MUSIC:\n   streamVolume:34\n   Devices: headset(4)\n- STREAM_OTHER:\n  streamVolume:50\n'
EVENT = '  35.471  1200  1300 I DisplayDeviceRepository: Display device changed state: "Private name", OFF\n'


def checksum(data):
    return hashlib.sha256(data).hexdigest()


class Hold(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.raw = self.root / 'raw'
        self.raw.mkdir()
        script = (SCRIPTS / 'device-hold-recorder.sh').read_text(encoding='utf8')
        self.manifest = dict(serial='privateSerial', pid=234, remoteRoot='/data/local/tmp/dx340-hold-' + 'a' * 32,
                             durationSeconds=1800, sampleSeconds=30, requireUnpluggedDisplayOff=True,
                             scriptSha256=checksum(script.encode()))
        self.summary = dict(status='COMPLETED', reason='DURATION_REACHED', samples='61',
                            startedUptime='40.65', endedUptime='1841.92', deadlineUptime='1841')
        self.files = {'pid': '234\n', 'record.sh': script, 'logger-pid': '891', 'logger.txt': '',
                      'error.txt': '', 'launcher.txt': '', 'power-events.log': EVENT,
                      'arming.tsv': '29.01\tfalse\tOFF\t1\n34.55\tfalse\tOFF\t2\n40.34\tfalse\tOFF\t3\n',
                      'arming-power.txt': POWER, 'arming-display.txt': DISPLAY, 'started-uptime': '40.65\n'}
        for i in range(61):
            for key, text in dict(pid='2400', service=SERVICE, power=POWER, display=DISPLAY,
                                  clock=f'{41 + i * 30 - int(i == 60)}.05', audio=AUDIO, media=MEDIA).items():
                self.files[f'{i:03d}-{key}.txt'] = text

    def write(self):
        self.files['state'] = self.summary['status']
        self.files['summary.tsv'] = ''.join(f'{k}\t{v}\n' for k, v in self.summary.items())
        receipts = []
        for name, value in self.files.items():
            data = value.encode()
            (self.raw / name).write_bytes(data)
            receipts.append({'file': name, 'sha256': checksum(data)})
        record = dict(state=self.summary['status'], manifest=self.manifest, summary=self.summary, files=receipts)
        (self.root / 'manifest.json').write_text(json.dumps(self.manifest), encoding='utf8')
        (self.raw / 'collection.json').write_text(json.dumps(record), encoding='utf8')

    def review(self):
        self.write()
        result = m.review(self.root)
        for text in ('privateSerial', 'private title', 'Private name', '/data/local/tmp/', 'headset(4)'):
            self.assertNotIn(text, json.dumps(result))
        self.assertEqual(result['physicalAcceptance'], 'not assessed')
        return result

    def test_stable_sample_series_is_only_candidate_evidence(self):
        result = self.review()
        self.assertEqual(result['review'], 'consistent samples')
        self.assertEqual(result['issues'], [])
        self.assertEqual(result['samples'], 61)
        self.assertEqual(result['largestGapSeconds'], 30)
        self.assertAlmostEqual(result['recorderSeconds'], 1801.27)

    def test_named_paused_state_keeps_private_track_comparison(self):
        named = MEDIA.replace('state=2', 'state=PAUSED(2)')
        self.assertEqual(m.sources(named), m.sources(MEDIA))
        with self.assertRaises(m.PLAYER['CheckFailed']):
            m.sources(named.replace('state=PAUSED(2)', 'state=PLAYING(2)', 1))

    def test_arming_failure_kept_with_no_samples(self):
        self.files = {k: v for k, v in self.files.items() if not k[0].isdigit() and k != 'started-uptime'}
        self.files['arming.tsv'] = '70.00\ttrue\tON\t0\n'
        self.summary.update(status='FAILED', reason='ARMING_TIMEOUT', samples='0',
                            startedUptime='', deadlineUptime='')
        result = self.review()
        self.assertEqual((result['review'], result['reason'], result['samples']), ('failed', 'ARMING_TIMEOUT', 0))

    def test_stopped_and_powered_are_separate(self):
        self.summary.update(status='STOPPED', reason='OPERATOR_STOP')
        self.assertEqual(self.review()['review'], 'interrupted')
        self.summary.update(status='COMPLETED', reason='DURATION_REACHED')
        self.manifest['requireUnpluggedDisplayOff'] = False
        self.assertEqual(self.review()['review'], 'out of scope')

    def test_integrity_precedes_analysis(self):
        self.write()
        (self.raw / '030-pid.txt').write_bytes(b'999')
        with self.assertRaises(m.Invalid):
            m.review(self.root)
        self.write()
        (self.root / 'manifest.json').write_text('{}', encoding='utf8')
        with self.assertRaises(m.Invalid):
            m.review(self.root)

    def test_rejects_traversal_unlisted_and_duplicate_files(self):
        self.write()
        path = self.raw / 'collection.json'
        orig = json.loads(path.read_text(encoding='utf8'))
        for item in (dict(file='../manifest.json', sha256='e' * 64), orig['files'][0]):
            path.write_text(json.dumps(dict(orig, files=orig['files'] + [item])), encoding='utf8')
            with self.assertRaises(m.Invalid):
                m.review(self.root)
        path.write_text(json.dumps(orig), encoding='utf8')
        (self.raw / '061-media.txt').write_text('not part of this run', encoding='utf8')
        with self.assertRaises(m.Invalid):
            m.review(self.root)

    def test_display_wakes_between_samples_and_duplicate_power_field(self):
        self.files['010-power.txt'] = POWER.replace('Time=1000', 'Time=5000')
        self.files['011-power.txt'] = POWER.replace('mPlugType=0', 'mPlugType=0\n  mIsPowered=false')
        self.files['012-power.txt'] = POWER.replace('mPlugType=0', 'mPlugType=2')
        self.files['013-display.txt'] = DISPLAY.replace('mScreenState=OFF', 'mScreenState=ON')
        result = self.review()
        self.assertEqual(result['review'], 'needs review')
        for issue in ('sleep markers changed', 'power unreadable', 'external power', 'display not verified off'):
            self.assertIn(issue, result['issues'])

    def test_wake_events_or_logger_failure_prevent_clean_result(self):
        self.files['power-events.log'] += EVENT.replace(', OFF', ', ON')
        self.files['logger.txt'] = 'privateSerial\n'
        self.files['power-events.log.1'] = 'old rotated log'
        issues = self.review()['issues']
        for issue in ('possible wake in log', 'logger errors', 'rotated log'):
            self.assertIn(issue, issues)

    def test_ambiguous_or_unavailable_events_not_proof(self):
        self.files['power-events.log'] = '--------- beginning of system\n'
        self.assertIn('no power event records', self.review()['issues'])
        self.files['power-events.log'] = 'Unexpected private text'
        self.assertIn('unrecognized power event', self.review()['issues'])

    def test_clock_checks_include_time_suspended_at_the_end(self):
        self.files['033-clock.txt'] = '81.03'
        self.files['060-clock.txt'] = '1811.52'
        self.files['059-clock.txt'] = '1811.40'
        self.summary.update(endedUptime='2054.63')
        result = self.review()
        self.assertIn('clock sequence', result['issues'])
        self.assertIn('sampling gap', result['issues'])
        self.assertGreater(result['largestGapSeconds'], 240)

    def test_end_gap_without_intermediate_errors(self):
        self.summary.update(endedUptime='1941.72')
        result = self.review()
        self.assertEqual(result['issues'], ['sampling gap'])
        self.assertAlmostEqual(result['largestGapSeconds'], 101.67)

    def test_requires_three_unplugged_off_arming_reads(self):
        self.files['arming.tsv'] = '10.00\tfalse\tOFF\t3\n'
        self.assertIn('arming unverified', self.review()['issues'])

    def test_host_and_source_checks_do_not_borrow_another_service_or_session(self):
        self.files['005-service.txt'] = SERVICE.replace('foregroundId=340', 'foregroundId=0', 1)
        self.files['006-media.txt'] = MEDIA.replace('state=2', 'state=3', 1)
        self.files['007-media.txt'] = MEDIA.replace('position=23', 'position=25')
        self.files['008-media.txt'] = MEDIA.replace('private title', 'unrelated title')
        self.files['009-audio.txt'] = AUDIO.replace('headset(4)', 'different')
        self.files['010-pid.txt'] = '2401'
        result = self.review()
        for issue in ('host service', 'source not verified paused', 'source changed', 'output changed', 'host PID changed'):
            self.assertIn(issue, result['issues'])

    def test_controls_cannot_mask_incomplete_collection(self):
        self.files.pop('044-audio.txt')
        self.summary.update(endedUptime='1840.00')
        result = self.review()
        self.assertIn('incomplete samples', result['issues'])
        self.assertIn('duration not met', result['issues'])
        self.assertNotEqual(result['review'], 'consistent samples')

    def test_modified_script_or_receipt_disagreement_rejected(self):
        self.files['record.sh'] = 'different'
        with self.assertRaises(m.Invalid):
            self.review()


if __name__ == '__main__':
    unittest.main()
