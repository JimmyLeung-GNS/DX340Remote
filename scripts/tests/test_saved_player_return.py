import importlib.util
from pathlib import Path
import unittest
from unittest.mock import Mock, call, patch


spec = importlib.util.spec_from_file_location(
    'saved_return', Path(__file__).parents[1] / 'verify-saved-player-return.py')
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)

TAG = 'DX340RemoteClient'
WRITE = 'WRITE_SUBMITTED'
COLD = [(WRITE, 'HELLO'), (WRITE, 'AUTHORIZE')]
WARM = [(WRITE, 'GET_STATE')]
PLAYER = [('CONNECTED', ''), ('ENCRYPTED_SUBSCRIPTION', ''), ('CONTROLLER_CONNECTED', '')]
SOURCE = 'package={}\n  state=PlaybackState {{state=2, position={}, speed=0.0}}\n'
MEDIA = SOURCE.format(m.SOURCES[0], 102) + SOURCE.format(m.SOURCES[1], 207)
AUDIO = ('- STREAM_MUSIC:\r\n  streamVolume:33\r\n  Devices: headset(4)\r\n'
         '- STREAM_ALARM:\r\n  streamVolume:7\r\n  Devices: speaker\r\n')
NODE = '<node content-desc="{}" package="{}" enabled="true" clickable="true"/>'
UI = '<hierarchy>' + NODE.format('Play', m.REMOTE) + NODE.format('Refresh player', m.REMOTE) + '</hierarchy>'


class Parsers(unittest.TestCase):
    def test_log_boundaries_and_private_arguments(self):
        log = ('  112.000 123 4 I DX340RemoteClient: WRITE_SUBMITTED:SET_PLAYING:ignore\n'
               '  112.009 1234 5 I DX340RemoteClient: WRITE_SUBMITTED:GET_STATE:ignore\n'
               '  112.011 123 6 I DX340Remote: WRITE_SUBMITTED:GET_STATE:ignore\n'
               '  112.019 123 7 I DX340RemoteClient: WRITE_SUBMITTED:HELLO:private\r\n'
               '  112.021 123 8 I DX340RemoteClient: WRITE_SUBMITTED:AUTHORIZE:private\r\n')
        self.assertEqual(m.events(log, TAG, '123', '112.019'), COLD)

    def test_ordinary_advertising_is_not_evidence_of_a_disconnect(self):
        log = ('  100.026 17 36 I DX340Remote: ADVERTISING: ready\n'
               '  100.102 17 36 I DX340Remote: ADVERTISING: controller disconnected, playback unchanged\n')
        self.assertEqual(m.events(log, 'DX340Remote', '17'),
                         [('ADVERTISING', ''), ('ADVERTISING', 'DISCONNECTED')])

    def test_unrecognized_command_is_not_silently_ignored_or_truncated(self):
        for command in ('HELLO2', 'HELLO-extra', '', 'HELLOlower'):
            log = '  100.000 3 4 I DX340RemoteClient: WRITE_SUBMITTED:' + command + ':private'
            with self.subTest(command=command), self.assertRaises(m.CheckFailed):
                m.verify_exchange(True, m.events(log, TAG, '3') + COLD[1:], PLAYER)

    def test_live_controls_must_belong_to_remote(self):
        self.assertTrue(m.controls('<?xml version="1.0"?>' + UI + '\nDumped'))
        for bad in ('', UI[:-2], '<hierarchy><node></hierarchy>', UI.replace('Play', 'Pause'),
                    UI.replace('true', 'false', 1), UI.replace(m.REMOTE, 'some.other.app', 1),
                    UI.replace('</hierarchy>', NODE.format('Cancel connection', m.REMOTE) + '</hierarchy>')):
            with self.subTest(xml=bad):
                self.assertFalse(m.controls(bad))

    def test_both_paused_sessions_with_known_positions(self):
        self.assertEqual(m.source_positions(MEDIA), dict(zip(m.SOURCES, (102, 207))))
        for bad in (MEDIA.replace('state=2', 'state=3', 1), MEDIA.replace('102', '-1'),
                    MEDIA.replace(m.SOURCES[1], 'other'), MEDIA + MEDIA,
                    MEDIA.replace('  state=', 'package=other\n  state=', 1)):
            with self.subTest(sessions=bad), self.assertRaises(m.CheckFailed):
                m.source_positions(bad)

    def test_music_route_stops_at_next_stream(self):
        self.assertEqual(m.audio_output(AUDIO), (33, 'headset(4)'))
        for bad in (AUDIO + AUDIO, AUDIO.replace('headset(4)', ''),
                    AUDIO.replace('streamVolume:33', ''), AUDIO.replace('33', '33\nstreamVolume:34')):
            with self.subTest(audio=bad), self.assertRaises(m.CheckFailed):
                m.audio_output(bad)

    def test_display_state_fails_closed_on_ambiguity(self):
        device = m.Device('adb', 'player', False)
        for display, expected in [('OFF', 'OFF'), ('ON', 'ON'), ('DOZE', 'unknown'),
                                  ('OFF\nmScreenState=ON', 'unknown'), ('', 'unknown')]:
            device.shell = Mock(return_value=' mScreenState=' + display)
            self.assertEqual(device.screen(), expected)

    def test_never_start_automation_on_player_or_phone_with_accessibility(self):
        player = m.Device('adb', 'player', False)
        player.shell = Mock()
        with self.assertRaises(m.CheckFailed):
            player.check_phone()
        player.shell.assert_not_called()
        phone = m.Device('adb', 'phone', True)
        phone.activity = Mock(return_value=True)
        phone.shell = Mock(side_effect=['showing=false', '1'])
        with self.assertRaises(m.CheckFailed):
            phone.check_phone()
        self.assertEqual(phone.shell.call_count, 2)


SERVER = ('GATT Client Map\n  Entries: 1\n  Connections: 1\nGATT Server Map\n  Entries: 1\n'
          '  Application\n    ' + m.COMPANION + ' (Registered)\n    Connections: 0\nGATT Handle Map\n')


class IdleReturn(unittest.TestCase):
    def setUp(self):
        self.phone = Mock()
        self.phone.pid.return_value = ''
        self.phone.service.return_value = False
        self.player = Mock()
        self.player.pid.return_value = '17'
        self.player.service.return_value = True
        self.player.activity.return_value = False
        self.player.media.return_value = 'paused'
        self.player.shell.return_value = SERVER
        self.player.screen.return_value = 'OFF'
        self.report = {}

    def test_gatt_counts_must_belong_to_the_only_registered_server(self):
        self.assertTrue(m.idle_server(SERVER))
        for bad in ('', SERVER + SERVER, SERVER.replace('Connections: 0', 'Connections: 1'),
                    SERVER.replace('Entries: 1', 'Entries: 10'), SERVER.replace('(Registered)', '(Pending)'),
                    SERVER.replace(m.COMPANION, 'other.' + m.COMPANION),
                    SERVER.replace('GATT Handle Map', ''), SERVER.replace('Connections: 0', ''),
                    SERVER.replace('Connections: 0', 'Connections: 0\n    Connections: 0')):
            with self.subTest(text=bad):
                self.assertFalse(m.idle_server(bad))

    def test_full_interval_excludes_first_collection_and_keeps_display_wakes(self):
        self.player.screen.side_effect = ['OFF', 'ON', 'OFF']
        save = Mock()
        with patch.object(m.time, 'monotonic', side_effect=[9, 40.5, 65]), patch.object(m.time, 'sleep') as sleep:
            m.observe_idle(self.phone, self.player, '17', 'paused', 56, self.report, save)
        self.assertEqual(sleep.call_args_list, [call(30), call(24.5)])
        self.assertEqual(self.report['idle'], dict(
            requestedSeconds=56, completed=True,
            samples=[dict(elapsedMs=0, display='OFF'), dict(elapsedMs=31500, display='ON'),
                     dict(elapsedMs=56000, display='OFF')]))
        self.assertEqual(save.call_count, 3)
        self.phone.shell.assert_not_called()
        self.assertEqual(self.player.shell.call_args_list, [call('dumpsys', 'bluetooth_manager')] * 3)

    def test_large_sampling_gap_never_counts_as_a_completed_hold(self):
        with patch.object(m.time, 'monotonic', side_effect=[8, 80]), patch.object(m.time, 'sleep'), \
                self.assertRaisesRegex(m.CheckFailed, 'gap'):
            m.observe_idle(self.phone, self.player, '17', 'paused', 60, self.report, Mock())
        self.assertFalse(self.report['idle']['completed'])
        self.assertEqual(self.report['idle']['samples'][-1]['elapsedMs'], 72000)

    def test_restarts_windows_other_clients_and_media_changes_interrupt_idle(self):
        for method, value in [(self.phone.pid, '17'), (self.phone.service, True), (self.player.pid, '18'),
                              (self.player.activity, True), (self.player.service, False),
                              (self.player.shell, 'unavailable'), (self.player.media, 'playing')]:
            with self.subTest(method=method), patch.object(method, 'return_value', value), \
                    self.assertRaises(m.CheckFailed):
                m.observe_idle(self.phone, self.player, '17', 'paused', 30, self.report, Mock())
            self.assertFalse(self.report['idle']['completed'])
            self.assertFalse(self.report['idle']['samples'])

    def test_invalid_idle_bounds_fail_before_touching_devices(self):
        for count, seconds in [(2, 1), (1, -1), (1, 3601)]:
            with self.subTest(count=count, seconds=seconds), self.assertRaises(m.CheckFailed):
                m.run(self.phone, self.player, count, self.report, Mock(), seconds)
        self.phone.shell.assert_not_called()
        self.player.shell.assert_not_called()

    def test_failed_idle_observation_still_restores_phone_without_touching_player(self):
        self.phone.shell.side_effect = ['a' * 36, '37', 'showing=false', '', '']
        self.player.shell.side_effect = ['b' * 36, 'missing server']
        self.phone.pid.side_effect = ['11', '11', '11', '', '']
        self.phone.service.side_effect = [True, True, False, False]
        self.player.events.return_value = [('ADVERTISING', 'DISCONNECTED')]
        self.report['trials'] = []
        with self.assertRaisesRegex(m.CheckFailed, 'GATT server'):
            m.run(self.phone, self.player, 1, self.report, Mock(), 1800)
        self.assertFalse(self.report['idle']['completed'])
        self.assertFalse(self.report['trials'][0]['verified'])
        self.assertEqual(self.phone.shell.call_args.args[:3], ('am', 'start', '-W'))
        self.assertEqual(self.player.shell.call_args_list, [
            call('cat', '/proc/sys/kernel/random/boot_id'), call('dumpsys', 'bluetooth_manager')])


class Exchanges(unittest.TestCase):
    def test_slow_return_with_retries_keeps_the_recovery_count(self):
        retry = [('LINK_RECOVERY', 'FIND_SAVED'), ('GATT_RETIRED', ''), ('LINK_RECOVERY', 'FINAL')]
        self.assertEqual(m.verify_exchange(True, retry + COLD, PLAYER),
                         dict(writes=['HELLO', 'AUTHORIZE'], recoverySteps=2, firstAttempt=False))
        self.assertTrue(m.verify_exchange(True, COLD, PLAYER)['firstAttempt'])
        self.assertTrue(m.verify_exchange(False, WARM, [])['firstAttempt'])

    def test_repeated_and_unexpected_writes_fail(self):
        for extra in (COLD, [(WRITE, 'SET_PLAYING')], [(WRITE, 'SET_VOLUME')], WARM):
            with self.subTest(extra=extra), self.assertRaises(m.CheckFailed):
                m.verify_exchange(True, COLD + extra, PLAYER)

    def test_missing_or_duplicate_authorization_fails(self):
        for bad in ([], PLAYER[1:], PLAYER[::-1], PLAYER[:-1], PLAYER + PLAYER,
                    PLAYER + [('ADVERTISING', 'DISCONNECTED')]):
            with self.subTest(events=bad), self.assertRaises(m.CheckFailed):
                m.verify_exchange(True, COLD, bad)

    def test_warm_return_cannot_reconnect(self):
        for phone, player in ((WARM, PLAYER), (WARM * 2, []), (COLD, []), ([], []),
                              ([('LINK_RECOVERY', 'FINAL')] + WARM, []), (WARM + [('GATT_RETIRED', '')], [])):
            with self.subTest(phone=phone, player=player), self.assertRaises(m.CheckFailed):
                m.verify_exchange(False, phone, player)

    def test_summary_keeps_failed_and_slow_rounds_distinct(self):
        results = [dict(mode='cold', verified=True, eventMs=10000, firstAttempt=True),
                   dict(mode='cold', verified=True, eventMs=64468, firstAttempt=False),
                   dict(mode='cold', verified=False, eventMs=2, firstAttempt=True)]
        summary = m.summarize(results)
        self.assertEqual(summary['cold'], dict(attempted=3, verified=2, firstAttempt=1, recovered=1,
                                               medianMs=37234, maximumMs=64468, withinTenSeconds=1))
        self.assertIsNone(summary['warm']['medianMs'])
        self.assertIsNone(summary['warm']['maximumMs'])

    def test_same_device_under_different_serials_rejected_before_navigation(self):
        devices = [Mock(), Mock()]
        for device in devices:
            device.shell.return_value = 'a' * 36
        with self.assertRaisesRegex(m.CheckFailed, 'Two separate devices'):
            m.run(*devices, 1, {}, Mock())
        for device in devices:
            device.shell.assert_called_once_with('cat', '/proc/sys/kernel/random/boot_id')

    def test_restore_remote_and_keep_incomplete_record_after_missing_disconnect(self):
        phone, player = Mock(), Mock()
        phone.shell.side_effect = ['a' * 36, '37', 'showing=false', '', '']
        player.shell.return_value = 'b' * 36
        player.activity.return_value = False
        phone.pid.side_effect = ['11', '11', '11', '']
        phone.service.side_effect = [True, True, False]
        player.events.return_value = [('ADVERTISING', '')]
        report = {'trials': []}

        def check_once(fn, seconds, reason):
            m.require(fn(), reason)

        with patch.object(m, 'wait_for', check_once), self.assertRaisesRegex(m.CheckFailed, 'disconnect'):
            m.run(phone, player, 1, report, Mock())
        self.assertFalse(report['trials'][0]['verified'])
        self.assertIn(call('cmd', 'activity', 'stop-app', '--user', 'current', m.REMOTE), phone.shell.mock_calls)
        self.assertEqual(phone.shell.call_args.args[:3], ('am', 'start', '-W'))
        player.shell.assert_called_once_with('cat', '/proc/sys/kernel/random/boot_id')


if __name__ == '__main__':
    unittest.main()
