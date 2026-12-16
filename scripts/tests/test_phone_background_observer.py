import importlib.util
from pathlib import Path
import unittest
import json
import tempfile
from unittest.mock import patch
spec = importlib.util.spec_from_file_location('observer', Path(__file__).parents[1] / 'observe-android-phone-background.py')
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)


class BackgroundTests(unittest.TestCase):
    def check(self, top='', wake='Awake', service='isForeground=true', pid='123'):
        activities = 'topResumedActivity=ActivityRecord{abc u0 ' + top + ' t21}' if top else ''
        return m.condition(service, activities, 'mWakefulness=' + wake, '123', pid)

    def test_actual_foreground_remote_rejected(self):
        self.assertFalse(self.check(m.PACKAGE + '/.MainActivity')['phoneAppBackground'])

    def test_settings_background_accepted(self):
        self.assertTrue(self.check('com.android.settings/.Settings')['phoneAppBackground'])

    def test_unknown_awake_activity_is_not_assumed_background(self):
        self.assertFalse(self.check()['phoneAppBackground'])

    def test_screen_off_without_resumed_activity(self):
        for wake in ['Asleep', 'Dozing']: self.assertTrue(self.check(wake=wake)['phoneAppBackground'])

    def test_missing_foreground_or_changed_process_not_accepted(self):
        self.assertFalse(self.check(service='startRequested=true')['phoneForegroundService'])
        self.assertFalse(self.check(pid='456')['phoneProcessUnchanged'])


class SleepEvidenceTests(unittest.TestCase):
    def power(self, wake=100, sleep=800, state='Dozing', age=200):
        return (f'Power Manager State:\n  mWakefulness={state}\n'
                f'  mLastWakeTime={wake} ({age} ms ago)\n  mLastSleepTime={sleep} (2 ms ago)\n'
                'Battery saver state:\n  mLastWakeTime=999\nmWakefulness=1\n')

    def test_stable_uptime_despite_age_and_sleep_phase_changes(self):
        first = m.same_sleep(self.power(), None)
        self.assertEqual(first['phoneSleepMarker'], [100, 800])
        later = self.power(age=31000, state='Asleep').replace('\n', '\r\n')
        self.assertTrue(m.same_sleep(later, first)['phoneSameSleep'])

    def test_phone_woke_then_went_back_to_sleep_between_samples(self):
        first = m.same_sleep(self.power(), None)
        after = self.power(wake=1200, sleep=1400)
        self.assertFalse(m.same_sleep(after, first)['phoneSameSleep'])

    def test_missing_ambiguous_or_older_sleep_cannot_count_as_sleep(self):
        for sample in ('', self.power(wake=800), self.power(wake=901), self.power(state='Awake'),
                       self.power(wake='unknown'), self.power().replace('mLastWakeTime=100', 'other=100'),
                       self.power() + self.power(), self.power().replace('  mLastSleepTime=',
                                                                        '  mLastSleepTime=400\n  mLastSleepTime=')):
            with self.subTest(sample=sample):
                self.assertFalse(m.same_sleep(sample, None)['phoneSameSleep'])

    def test_missing_initial_marker_is_not_replaced_by_later_valid_sample(self):
        first = m.same_sleep('No power data', None)
        self.assertFalse(m.same_sleep(self.power(), first)['phoneSameSleep'])


class PhoneObserverRunTests(unittest.TestCase):
    def observe(self, folder, second_wake, strict):
        power = iter([100, second_wake])

        def read(command, **kwargs):
            self.assertEqual(command[:4], ['adb', '-s', 'fake', 'shell'])
            if command[-1] == 'power':
                return (f'Power Manager State:\n  mWakefulness=Dozing\n'
                        f'  mLastWakeTime={next(power)}\n  mLastSleepTime=800\n').encode()
            if command[4] == 'pidof':
                return b'123'
            if command[-1] == 'activities':
                return b'mSleeping=true'
            self.assertEqual(command[-1], m.PACKAGE)
            return b'isForeground=true foregroundId=341'

        args = ['observer', '--serial', 'fake', '--out', str(folder), '--duration', '15']
        if strict:
            args.append('--require-sleep')
        with patch('sys.argv', args), patch.object(m.subprocess, 'check_output', side_effect=read), \
                patch.object(m.time, 'monotonic', side_effect=[0, 17, 32, 33]), \
                patch.object(m.time, 'sleep') as sleep, patch('builtins.print'):
            if strict and second_wake != 100:
                with self.assertRaisesRegex(RuntimeError, 'Phone woke'):
                    m.main()
            else:
                m.main()
            sleep.assert_called_once_with(15)
        return json.loads((folder / 'summary.json').read_text(encoding='utf-8'))

    def test_slow_first_snapshot_does_not_complete_duration(self):
        with tempfile.TemporaryDirectory() as temp:
            summary = self.observe(Path(temp) / 'hold', 100, True)
            self.assertTrue(summary['observationComplete'])
            self.assertEqual(summary['observedSpanSeconds'], 15)
            self.assertEqual(summary['samples'], 2)

    def test_wake_fails_only_the_strict_hold_and_keeps_both_samples(self):
        with tempfile.TemporaryDirectory() as temp:
            for strict in (True, False):
                folder = Path(temp) / str(strict)
                summary = self.observe(folder, 120, strict)
                self.assertEqual(summary['observationComplete'], not strict)
                self.assertEqual(summary['requiredUnchangedSleepTimestamps'], strict)
                rows = (folder / 'samples.jsonl').read_text(encoding='utf-8').splitlines()
                self.assertEqual(len(rows), 2)
                self.assertFalse(json.loads(rows[-1])['phoneSameSleep'])


if __name__ == '__main__': unittest.main()
