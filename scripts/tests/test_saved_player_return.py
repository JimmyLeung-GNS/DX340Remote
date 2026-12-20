from contextlib import redirect_stdout
import importlib.util
import io
import json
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

    def test_player_cover_can_push_refresh_off_screen(self):
        button = NODE.replace('<node ', '<node class="android.widget.Button" ')
        tab = button.format('Player&#10;Tab 1 of 4', m.REMOTE).replace('/>', ' selected="true"/>')
        controls = ''.join(button.format(action, m.REMOTE) for action in ('Previous', 'Play', 'Next'))
        status = NODE.format('Apple Music · Paused', m.REMOTE).replace('clickable="true"', 'clickable="false"')
        xml = '<hierarchy>' + tab + controls + status + '</hierarchy>'
        self.assertEqual(m.controls(xml), 'paused_transport')
        self.assertEqual(m.controls(xml.replace('Apple Music', 'Mango Player')), 'paused_transport')
        self.assertEqual(m.controls(UI), 'play_and_refresh')
        disabled = NODE.format('Refresh player', m.REMOTE).replace('enabled="true"', 'enabled="false"')
        for bad in (xml.replace(tab, ''), xml.replace('Player&#10;Tab 1', 'Library&#10;Tab 2'),
                    xml.replace('selected="true"', 'selected="false"'), xml.replace('Paused', 'Connected'),
                    xml.replace(status, ''), xml.replace(status, status * 2), xml.replace(controls, controls * 2),
                    xml.replace(status, status.replace(m.REMOTE, 'other.app')), xml.replace('Previous', 'Back'),
                    xml.replace('Next', 'Lyrics'), xml.replace('android.widget.Button', 'android.view.View'),
                    xml.replace(status, status + disabled), xml.replace(status, status + NODE.format('Pause', m.REMOTE)),
                    xml.replace(status, status + NODE.format('Cancel connection', m.REMOTE))):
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

    def test_named_and_numeric_framework_states_must_both_be_paused(self):
        for raw in (MEDIA.replace('state=2', 'state=PAUSED(2)'),
                    MEDIA.replace('state=2', 'state=PAUSED(2)', 1)):
            self.assertEqual(m.source_positions(raw), dict(zip(m.SOURCES, (102, 207))))
        for value in ('PLAYING(3)', 'PLAYING(2)', 'PAUSED(3)', 'PAUSED', 'SOME_OTHER_STATE(2)'):
            with self.subTest(state=value), self.assertRaises(m.CheckFailed):
                m.source_positions(MEDIA.replace('state=2', 'state=' + value, 1))
        for position in ('-1', '9223372036854775808', '0' * 20):
            with self.subTest(position=position), self.assertRaises(m.CheckFailed):
                m.source_positions(MEDIA.replace('102', position))

    def test_conflicting_or_incomplete_second_session_state_is_ambiguous(self):
        for duplicate in ('null', 'PlaybackState {state=PAUSED(2), position=55, speed=0.0}',
                          'PlaybackState {state=PLAYING(3), position=77, speed=1.0}', 'unavailable'):
            with self.subTest(duplicate=duplicate), self.assertRaises(m.CheckFailed):
                m.source_positions(MEDIA + '  state=' + duplicate + '\n')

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


class SingleSource(unittest.TestCase):
    def test_requires_exact_session_even_when_an_extra_session_is_paused(self):
        for source in m.SOURCES:
            with self.subTest(source=source):
                row = SOURCE.format(source, 500)
                self.assertEqual(m.source_positions(row, (source,)), {source: 500})
                self.assertEqual(m.source_positions(row + SOURCE.format('other', 0), (source,)), {source: 500})
                for malformed in ('', MEDIA, row + row, row.replace('state=2', 'state=3'),
                                  SOURCE.format(source, -1), SOURCE.format('other', 0)):
                    with self.assertRaises(m.CheckFailed):
                        m.source_positions(malformed, (source,))

    def test_visible_source_label_must_match_the_session(self):
        tab = NODE.format('Player&#10;Tab 1 of 4', m.REMOTE).replace('/>', ' selected="true"/>')
        for pkg, name in zip(m.SOURCES, ['Mango Player', 'Apple Music']):
            label = NODE.format(name + ' · Paused', m.REMOTE).replace('clickable="true"', 'clickable="false"')
            live = UI.replace('</hierarchy>', tab + label + '</hierarchy>')
            self.assertEqual(m.controls(live, (pkg,)), 'play_and_refresh')
            for bad in (UI, live.replace(label, label * 2), live.replace('Paused', 'Playing'),
                        live.replace('selected="true"', 'selected="false"'),
                        live.replace(label, label.replace('clickable="false"', 'clickable="true"'))):
                self.assertFalse(m.controls(bad, (pkg,)))
            other, = (x for x in m.SOURCES if x != pkg)
            self.assertFalse(m.controls(live, (other,)))

    def test_filters_enabled_packages_and_checks_user_twice(self):
        for name, source in zip(['mango', 'apple'], m.SOURCES):
            device = m.Device('adb', 'local', False)
            def reply(*args):
                if args == ('am', 'get-current-user'):
                    return '10'
                self.assertEqual(args[:6], ('pm', 'list', 'packages', '-e', '--user', '10'))
                self.assertIn(args[6], m.SOURCES)
                return 'package:' + args[6] + ('' if args[6] == source else '.other')
            device.shell = Mock(side_effect=reply)
            self.assertEqual(device.check_sources(name), ((source,), '10'))
            self.assertEqual(device.shell.call_count, 4)

    def test_missing_unreadable_ambiguous_both_and_wrong_source_fail_closed(self):
        device = m.Device('adb', 'local', False)
        mango, apple = ('package:' + pkg for pkg in m.SOURCES)
        for replies in [('0', mango, apple, '0'), ('0', '', apple, '0'), ('0', '', '', '0'),
                        ('0', mango, '', '10'), ('0', 'permission denied', '', '0'),
                        ('0', mango + '\n' + mango, '', '0'), ('0', mango, 'package:other', '0'),
                        ('not a user', mango, '', '0')]:
            with self.subTest(replies=replies), self.assertRaises(m.CheckFailed):
                device.shell = Mock(side_effect=replies)
                device.check_sources('mango')

    def test_checked_source_is_required_before_each_session_read(self):
        device = m.Device('adb', 'local', False)
        device.single = 'apple'
        device.shell = Mock(side_effect=[SOURCE.format(m.SOURCES[1], 5), AUDIO])
        device.check_sources = Mock(side_effect=[((m.SOURCES[1],), '10'), ((m.SOURCES[1],), '0')])
        self.assertEqual(device.media()[0], {m.SOURCES[1]: 5})
        with self.assertRaises(m.CheckFailed):
            device.media()
        self.assertEqual(device.shell.call_count, 2)

    def test_wrong_source_stops_before_opening_or_stopping_the_phone(self):
        phone, player = Mock(), Mock()
        phone.shell.side_effect = ['a' * 36, '37']
        player.shell.return_value = 'b' * 36
        player.check_sources.side_effect = m.CheckFailed('Both enabled')
        report = {'trials': []}
        with self.assertRaisesRegex(m.CheckFailed, 'Both enabled'):
            m.run(phone, player, 1, report, Mock(), single='apple')
        self.assertEqual(report, dict(singleSource='apple', phoneApk=phone.build.return_value,
                                      playerApk=player.build.return_value, trials=[]))
        phone.check_phone.assert_not_called()
        self.assertEqual(phone.shell.call_count, 2)
        self.assertEqual(player.single, phone.single)

    def test_phone_requires_its_configured_source_after_resume(self):
        phone = m.Device('adb', 'local', True)
        phone.single = 'apple'
        phone.activity = Mock(return_value=True)
        tab = NODE.format('Player&#10;Tab 1 of 4', m.REMOTE).replace('/>', ' selected="true"/>')
        label = NODE.format('Apple Music · Paused', m.REMOTE).replace('clickable="true"', 'clickable="false"')
        live = UI.replace('</hierarchy>', tab + label + '</hierarchy>')
        phone.shell = Mock(side_effect=['showing=false', '0', live, 'showing=false', '0',
                                       live.replace('Apple Music', 'Mango Player')])
        self.assertEqual(phone.check_phone(), 'play_and_refresh')
        self.assertFalse(phone.check_phone())


class NetworkChecks(unittest.TestCase):
    def setUp(self):
        self.phone, self.player = Mock(), Mock()
        self.raw = {
            'wifi_on': '0', 'bluetooth_on': '1', 'mobile_data': '0',
            'mobile': 'mobile_data=0\nmobile_data5=0',
            'network': 'Active default network: none\nOther private values',
        }

        def shell(*args):
            if args[:3] == ('settings', 'get', 'global'):
                return self.raw[args[3]]
            if args[:3] == ('settings', 'list', 'global'):
                return self.raw['mobile']
            self.assertEqual(args[:2], ('dumpsys', 'connectivity'))
            return self.raw['network']
        for device in (self.phone, self.player):
            device.shell.side_effect = shell
            device.has_reverse.return_value = False

    def check(self, network='cellular-off'):
        result = {}
        m.check_network(self.phone, self.player, network, result)
        return result

    def test_strict_evidence_excludes_raw_network_details_and_subscription_ids(self):
        result = self.check()
        self.assertTrue(result['verified'])
        self.assertTrue(result['phone']['cellularOff'])
        self.assertTrue(result['phone']['noReverse'])
        self.assertNotIn('cellularOff', result['player'])
        self.assertNotIn('mobile_data5', json.dumps(result))
        self.assertNotIn('private', json.dumps(result))

    def test_no_route_is_distinct_from_explicit_off_even_without_a_sim(self):
        self.raw.update(mobile_data='1', mobile='mobile_data=1')
        result = self.check('no-route')
        self.assertFalse(result['phone']['cellularOff'])
        self.assertTrue(result['verified'])
        with self.assertRaises(m.CheckFailed):
            self.check()

    def test_unreadable_or_conflicting_subscription_settings_are_not_off(self):
        for value in ('', 'mobile_data=0\nmobile_data1=1', 'mobile_data=1', 'mobile_data3=0',
                      'mobile_data=0\nmobile_data3=0\nmobile_data3=0', 'mobile_data=0\nmobile_data1=null'):
            with self.subTest(value=value):
                self.raw['mobile'] = value
                with self.assertRaises(m.CheckFailed):
                    self.check()

    def test_reject_routing_and_unrecognized_outputs(self):
        for key, values in [('wifi_on', ['1', 'null', '2']), ('bluetooth_on', ['0', 'null']),
                            ('network', ['', 'Active default network: 100',
                                         'Inactive default network: none',
                                         'Active default network: none\nActive default network: 123',
                                         'Active default network: none over USB'])]:
            previous = self.raw[key]
            for value in values:
                with self.subTest(value=value, key=key):
                    self.raw[key] = value
                    with self.assertRaises(m.CheckFailed):
                        self.check('no-route')
            self.raw[key] = previous
        for device in (self.phone, self.player):
            device.has_reverse.return_value = True
            with self.assertRaises(m.CheckFailed):
                self.check()
            device.has_reverse.return_value = False

    def test_reads_reverse_list_only_without_exposing_mappings(self):
        device = m.Device('adb', 'local', True)
        for raw, expected in [(b'', False), (b'\r\n', False), (b'private tcp:8080 tcp:8080', True)]:
            with patch.object(m.subprocess, 'run', return_value=Mock(returncode=0, stdout=raw)) as run:
                self.assertEqual(device.has_reverse(), expected)
                self.assertEqual(run.call_args.args[0], ['adb', '-s', 'local', 'reverse', '--list'])
        with patch.object(m.subprocess, 'run', return_value=Mock(returncode=1, stdout=b'')):
            with self.assertRaises(m.CheckFailed):
                device.has_reverse()

    def test_wrong_mode_fails_before_devices_are_touched(self):
        with self.assertRaises(m.CheckFailed):
            m.run(self.phone, self.player, 1, {}, Mock(), offline='anything')
        for device in (self.phone, self.player):
            self.assertEqual(device.mock_calls, [])

    def test_failed_preflight_keeps_evidence_and_never_navigates(self):
        report = {'trials': []}
        for device, boot in [(self.phone, 'a'), (self.player, 'b')]:
            read = device.shell.side_effect
            def commands(*args, read=read, boot=boot):
                if args[0] == 'cat':
                    return boot * 36
                if args[0] == 'getprop':
                    return '37'
                return read(*args)
            device.shell.side_effect = commands
        self.raw.update(mobile_data='1', mobile='mobile_data=1')
        with self.assertRaisesRegex(m.CheckFailed, 'cellular'):
            m.run(self.phone, self.player, 1, report, Mock(), offline='cellular-off')
        self.assertFalse(report['networkBefore']['verified'])
        self.assertFalse(report['networkBefore']['phone']['cellularOff'])
        self.assertEqual(report['trials'], [])
        self.assertFalse(self.phone.check_phone.called)
        self.assertNotIn('stop-app', str(self.phone.shell.mock_calls))

    def fake_cycle(self, change=None):
        phone, player = self.phone, self.player
        original = phone.shell.side_effect
        phone.pid.return_value = '11'
        player.pid.return_value = '44'
        phone.activity.return_value = True
        player.activity.return_value = False
        phone.service.return_value = player.service.return_value = True
        player.screen.return_value = 'OFF'
        phone.check_phone.return_value = 'play_and_refresh'
        player.events.side_effect = [[('ADVERTISING', 'DISCONNECTED')], PLAYER, PLAYER, []]
        phone.events.side_effect = [COLD, WARM, WARM]
        player.shell.side_effect = lambda *args: 'b' * 36 if args[0] == 'cat' else original(*args)

        def commands(*args):
            if args[0] == 'cat':
                return 'a' * 36
            if args[0] == 'getprop':
                return '37'
            if args[:2] == ('dumpsys', 'window'):
                return 'showing=false'
            if args[0] == 'cmd':
                phone.pid.return_value = ''
                phone.service.return_value = False
            elif args[0] == 'input':
                phone.activity.return_value = False
            elif args[0] == 'am':
                phone.activity.return_value = True
                phone.pid.return_value = '22'
                phone.service.return_value = True
                if change:
                    self.raw.update(change)
            else:
                return original(*args)
        phone.shell.side_effect = commands

    def test_changed_network_after_first_launch_does_not_count_or_retry(self):
        self.fake_cycle(change={'network': 'Active default network: 101'})
        report = {'trials': []}
        with self.assertRaisesRegex(m.CheckFailed, 'default route'):
            m.run(self.phone, self.player, 1, report, Mock(), offline='no-route')
        self.assertTrue(report['networkBefore']['verified'])
        first, = report['trials']
        self.assertTrue(first['networkBefore']['verified'])
        self.assertFalse(first['networkAfter']['verified'])
        self.assertFalse(first['verified'])
        self.assertEqual(m.summarize(report['trials'])['cold']['verified'], 0)

    def test_strict_round_includes_checks_around_each_launch(self):
        self.fake_cycle()
        report = {'trials': []}
        with patch.object(m.time, 'sleep'), redirect_stdout(io.StringIO()):
            m.run(self.phone, self.player, 1, report, Mock(), offline='cellular-off')
        self.assertEqual(report['offlineCheck'], 'cellular-off')
        self.assertEqual([t['mode'] for t in report['trials']], ['cold', 'warm'])
        for trial in report['trials']:
            self.assertTrue(trial['verified'])
            self.assertTrue(trial['networkBefore']['verified'])
            self.assertTrue(trial['networkAfter']['verified'])
            self.assertTrue(trial['networkAfter']['phone']['cellularOff'])
        self.assertEqual(self.phone.has_reverse.call_count, 5)
        self.assertEqual(self.player.has_reverse.call_count, 5)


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


class LatePlayerReturn(unittest.TestCase):
    def setUp(self):
        self.phone, self.player = Mock(), Mock()
        self.phone.pid.return_value = '24'
        self.phone.service.return_value = self.phone.activity.return_value = True
        self.trace = [('LINK_RECOVERY', name) for name in m.COLD_RECOVERY]
        self.phone.events.return_value = self.trace
        self.player.events.return_value = []
        self.trial = {}

    def observe(self, *times):
        with patch.object(m.time, 'monotonic', side_effect=times), patch.object(m.time, 'sleep'):
            m.observe_authorization(self.phone, self.player, '24', '17', '12.000', '32.000', 0, self.trial)

    def test_extra_deadline_is_bound_to_the_mobile_fixture(self):
        fixture = Path(__file__).parents[2] / 'protocol/fixtures/saved-player-return.json'
        cases = json.loads(fixture.read_text(encoding='utf8'))
        visible = next(row for row in cases['cases'] if row['begin'] == 'resume' and row['visible']
                       and row['unavailable'] and 'change' not in row)
        self.assertEqual([s.lower() for s in m.COLD_RECOVERY] + ['stop'], visible['expected'])
        self.assertEqual(m.EXTRA_SECONDS * 1000, cases['visibleWaitMs'])

    def test_quick_launch_does_not_need_phone_polling(self):
        self.player.events.return_value = PLAYER
        self.observe()
        self.assertFalse(self.phone.mock_calls)
        self.assertNotIn('extendedObservation', self.trial)

    def test_extra_wait_can_observe_one_late_return_without_a_relaunch(self):
        self.player.events.side_effect = [[], [], PLAYER]
        self.observe(124, 125, 125.5)
        self.assertTrue(self.trial['extendedObservation'])
        self.phone.events.assert_called_once_with('12.000', '24')
        self.player.events.assert_called_with('32.000', '17')
        self.player.shell.assert_not_called()
        self.phone.shell.assert_not_called()
        result = m.verify_exchange(True, self.trace + COLD, PLAYER, extended=True)
        self.assertFalse(result['firstAttempt'])
        self.assertEqual(result['recoverySteps'], 5)
        summary = m.summarize([dict(self.trial, **result, mode='cold', eventMs=128000, verified=True)])
        self.assertEqual(summary['cold']['withinTenSeconds'], 0)
        self.assertEqual(summary['cold']['recovered'], 1)

    def test_extended_observation_requires_complete_history_in_final_trace(self):
        for steps in ([], self.trace[:-1]):
            with self.subTest(steps=steps), self.assertRaisesRegex(m.CheckFailed, 'Incomplete late'):
                m.verify_exchange(True, steps + COLD, PLAYER, extended=True)

    def test_recovery_cannot_straddle_or_follow_the_authorization(self):
        for after in (1, 2):
            phone = self.trace[:-1] + COLD[:after] + self.trace[-1:] + COLD[after:]
            with self.subTest(after=after), self.assertRaisesRegex(m.CheckFailed, 'Another recovery'):
                m.verify_exchange(True, phone, PLAYER, extended=True)

    def test_ordinary_deadline_without_visible_wait(self):
        for steps in ([], self.trace[:-1]):
            self.phone.events.return_value = steps
            with self.subTest(steps=steps), self.assertRaises(m.CheckFailed):
                self.observe(125)
            self.assertNotIn('extendedObservation', self.trial)

    def test_extension_requires_visible_service_and_same_process(self):
        for prop, value in [('pid', '25'), ('service', False), ('activity', False)]:
            with self.subTest(prop=prop), patch.object(self.phone, prop, return_value=value), \
                    self.assertRaises(m.CheckFailed):
                self.observe(125, 125.5)
            self.assertNotIn('extendedObservation', self.trial)

    def test_a_cancelled_wait_cannot_be_counted_as_an_automatic_return(self):
        self.phone.service.side_effect = [True, False]
        self.player.events.side_effect = [[], [], PLAYER]
        with self.assertRaisesRegex(m.CheckFailed, 'ended the extra wait'):
            self.observe(125, 125.5, 127)
        self.assertTrue(self.trial['extendedObservation'])
        self.assertEqual(self.player.events.call_count, 2)

    def test_extra_deadline_cannot_repeat(self):
        with self.assertRaisesRegex(m.CheckFailed, 'after the extra wait'):
            self.observe(125, 304, 305)
        self.assertTrue(self.trial['extendedObservation'])
        self.phone.events.assert_called_once()
        self.phone.shell.assert_not_called()

    def test_malformed_repeated_or_out_of_order_retries_are_rejected(self):
        for steps in [self.trace[1:], self.trace + self.trace[-1:], self.trace[::-1],
                      [('LINK_RECOVERY', '')], [('LINK_RECOVERY', 'OTHER')]]:
            with self.subTest(steps=steps), self.assertRaises(m.CheckFailed):
                m.verify_exchange(True, steps + COLD, PLAYER)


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
