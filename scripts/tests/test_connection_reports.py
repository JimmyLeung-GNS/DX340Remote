"""Synthetic analyser tests, never physical Bluetooth or timing evidence."""
import copy
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest

SPEC = importlib.util.spec_from_file_location('reports', Path(__file__).resolve().parents[1] / 'summarize-connection-reports.py')
reports = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(reports)


def report(rows=None, session='session-A'):
    return {'formatVersion': 1, 'clock': 'monotonic_ms_relative_to_model', 'capacity': 256,
            'evictedRequests': 0, 'evictedConnections': 0, 'requests': rows or [], 'connections': [],
            'modelInstanceId': session, 'platform': 'android', 'authorized': False,
            'connectionPhase': 'idle', 'privacy': 'fixture', 'timingScope': 'fixture',
            'app': {'id': 'fixture.app', 'versionName': 'fixture', 'versionCode': 1, 'baseApkSha256': 'a' * 64},
            'os': {'version': 'fixture', 'api': 36, 'model': 'fixture'}}


def row(id='request-A', **changes):
    value = {'id': id, 'operation': 'PLAY_ITEM', 'source': 'mango', 'startedMs': 10,
             'accepted': False, 'acceptedAfterMs': None, 'finishedAfterMs': None,
             'result': 'pending', 'terminalApplied': False, 'hostOutcome': 'none', 'error': None}
    value.update(changes)
    return value


class HistoryTests(unittest.TestCase):
    def finished(self, number, **changes):
        return dict(row('dx1-' + 'a' * 32 + '-' + str(number), operation='GET_STATE',
                        result='result', terminalApplied=True, finishedAfterMs=20), **changes)

    def test_rolling_exports_count_each_request_once_and_keep_late_write_receipts(self):
        a, b, c, d = (self.finished(i) for i in range(1, 5))
        first = dict(report([a, b]), capacity=2)
        second = dict(first, requests=[dict(b, writeAcknowledgedAfterMs=7), c], evictedRequests=1)
        third = dict(second, requests=[c, d], evictedRequests=2)
        result = reports.continuity([first, first, second, third])
        self.assertEqual(result['requests'], 4)
        self.assertEqual(result['appliedResults'], 4)
        self.assertEqual(result['ordered'], dict(requests=4, series=1, jumps=0, backwards=0))
        self.assertEqual(result['attWriteAcknowledged']['samples'], 1)
        self.assertEqual(result['appliedReply']['samples'], 4)
        self.assertFalse(result['earlierHistoryMissing'])
        self.assertEqual(result['physicalRecovery'], 'NOT_ADJUDICATED')
        for private in ['dx1-', 'session-A', 'fixture', 'a' * 32]:
            self.assertNotIn(private, json.dumps(result))

    def test_sequence_gaps_are_distinct_from_export_gaps_and_failures(self):
        first = dict(report([self.finished(4), self.finished(6)]), capacity=2, evictedRequests=9)
        later = dict(first, evictedRequests=11,
                     requests=[self.finished(5), row('legacy', result='timeout')])
        result = reports.continuity([first, later])
        self.assertEqual(result['ordered'], dict(requests=3, series=1, jumps=1, backwards=1))
        self.assertEqual(result['requests'], 4)
        self.assertEqual(result['appliedResults'], 3)
        self.assertEqual(result['outcomes'], {'result': 3, 'timeout': 1})
        self.assertTrue(result['earlierHistoryMissing'])
        with self.assertRaises(reports.ReportError):
            reports.continuity([first, dict(later, evictedRequests=12)])

    def test_history_rejects_a_reused_id_even_after_it_leaves_the_window(self):
        one, two = self.finished(1), self.finished(2)
        first = dict(report([one]), capacity=1)
        middle = dict(first, requests=[two], evictedRequests=1)
        last = dict(first, evictedRequests=2)
        with self.assertRaises(reports.ReportError):
            reports.continuity([first, middle, last])

    def test_history_cannot_bridge_a_restart_or_a_missing_phase_or_playback_interval(self):
        first = dict(report(), connections=[dict(phase='connected', atMs=1)], capacity=1,
                     playback=[dict(atMs=2, restart=False, state='none', source='none', output='baseline')],
                     evictedPlayback=0)
        for changes in [dict(modelInstanceId='other'), dict(evictedConnections=2),
                        dict(evictedPlayback=2), dict(capacity=3), dict(requests=[row()]),
                        dict(app=dict(first['app'], baseApkSha256='b' * 64))]:
            with self.subTest(changes=changes), self.assertRaises(reports.ReportError):
                reports.continuity([first, dict(first, **changes)])
        with self.assertRaises(reports.ReportError):
            reports.continuity([first])
        with self.assertRaises(reports.ReportError):
            reports.continuity([dict(first, evictedConnections=1, connections=[]), first])

    def test_history_treats_each_series_independently_and_hides_arbitrary_labels(self):
        a = self.finished(1)
        b = dict(a, id=a['id'].replace('a', 'b'))
        first = dict(report([a]), connections=[dict(atMs=2, phase='private-name')])
        last = dict(first, requests=[a, b, row('legacy', result='error', error='private-code'),
                                    self.finished(2, terminalApplied=False)])
        result = reports.continuity([first, last])
        self.assertEqual(result['ordered'], dict(requests=3, series=2, jumps=0, backwards=0))
        self.assertEqual(result['appliedResults'], 2)
        self.assertEqual(result['observedPhases'], {'other': 1})
        self.assertIsNone(result['playbackChanges'])
        self.assertNotIn('private', json.dumps(result))

    def test_history_rejects_malformed_reserved_numbers(self):
        for n in ['0', '01', '2147483648', 'x', '-1']:
            with self.subTest(n=n), self.assertRaises(reports.ReportError):
                reports.continuity([report(), report([self.finished(n)])])

    def test_release_limit_and_old_unordered_ids_remain_valid(self):
        both = [self.finished(2147483647), row('normal-id', result='result', terminalApplied=True)]
        result = reports.continuity([report(), report(both)])
        self.assertEqual(result['ordered'], dict(requests=1, series=1, jumps=0, backwards=0))
        self.assertEqual(result['requests'], 2)
        self.assertEqual(result['appliedResults'], 2)
        self.assertEqual(result['appliedReply']['samples'], 1)
        self.assertEqual(result['attWriteAcknowledged']['samples'], 0)

    def test_history_counts_each_retained_phase_and_player_change_once(self):
        connected = dict(atMs=1, phase='connected')
        changed = dict(atMs=3, phase='connecting')
        a = dict(atMs=2, restart=False, state='paused', source='apple', output='baseline')
        b = dict(a, atMs=4, output='changed')
        first = dict(report(), connections=[connected], capacity=1, playback=[a], evictedPlayback=0)
        last = dict(first, connections=[changed], evictedConnections=1, playback=[b], evictedPlayback=1)
        result = reports.continuity([first, first, last, last])
        self.assertEqual(result['playbackChanges'], 2)
        self.assertEqual(result['observedPhases'], {'connected': 1, 'connecting': 1})
        self.assertFalse(result['earlierHistoryMissing'])
        with self.assertRaises(reports.ReportError):
            reports.continuity([report(), first | {'capacity': 256}])
        with self.assertRaises(reports.ReportError):
            reports.continuity([last, first])
        with self.assertRaises(reports.ReportError):
            reports.continuity([dict(report(), evictedRequests=1), dict(report(), evictedRequests=1)])


class ReportsTest(unittest.TestCase):
    def test_source_output_and_link_are_distinct_in_a_shared_native_fixture(self):
        path = Path(__file__).resolve().parents[2] / 'protocol/fixtures/request-journal.json'
        case = next(c for c in json.loads(path.read_text(encoding='utf8')) if 'playback' in c['expected'])
        data = dict(report(), **case['expected'])
        result = reports.recovery(data)
        self.assertEqual(result['requests'], 0)
        self.assertEqual(result['linkChanges'], [])
        self.assertEqual(result['physicalRecovery'], 'NOT_ADJUDICATED')
        self.assertEqual(result['playback']['changes'], data['playback'])
        self.assertEqual(result['playback']['outputChanges'], 2)
        self.assertEqual(result['playback']['restartOffers'], 1)
        self.assertNotIn('unknown device', json.dumps(result))
        self.assertNotIn('private', json.dumps(result))

    def test_missing_playback_history_is_unknown_not_zero(self):
        before = report()
        self.assertIsNone(reports.recovery(before)['playback'])
        initial = dict(atMs=10, source='apple', state='playing', output='baseline', restart=False)
        after = dict(before, playback=[initial], evictedPlayback=0)
        self.assertEqual(reports.recovery(after, before)['playback']['changes'], [initial])
        self.assertEqual(reports.recovery(after, after)['playback']['changes'], [])
        with self.assertRaises(reports.ReportError):
            reports.since(after, before)

    def test_known_source_errors_survive_export_while_unsupported_text_stays_private(self):
        for code in ('UNSUPPORTED_CAPABILITY', 'MISSING_SOURCE', 'SOURCE_TIMEOUT', 'OTHER_SOURCE_PLAYING',
                     'STALE_REQUEST_SERIES', 'REQUEST_EXPIRED', 'REQUEST_ID_REUSED', 'SESSION_LIMIT',
                     'not a known category'):
            failed = row('x', result='error', error=code, terminalApplied=True)
            expected = 'OTHER' if code.startswith('not ') else code
            self.assertEqual(reports.recovery(report([failed]))['requestProblems'][0]['error'], expected)

    def test_playback_suffix_has_its_own_evictions_and_no_silent_gaps(self):
        a = dict(atMs=1, source='mango', state='paused', output='baseline', restart=False)
        b = dict(a, atMs=2, output='changed', state='stopped', restart=True)
        c = dict(a, atMs=3, output='same', state='playing')
        before = dict(report(), capacity=2, playback=[a, b], evictedPlayback=0)
        after = dict(before, playback=[b, c], evictedPlayback=1)
        self.assertEqual(reports.since(before, after, timeline=True)['timeline']['playback'], [c])
        result = reports.recovery(after, before)
        self.assertTrue(result['historyTruncated'])
        self.assertEqual(result['playback']['outputChanges'], 0)
        self.assertEqual(result['playback']['changes'], [c])
        for bad in (dict(after, playback=[a, c]), dict(after, evictedPlayback=3), dict(after, playback=[c])):
            with self.subTest(bad=bad), self.assertRaises(reports.ReportError):
                reports.since(before, bad)

    def test_playback_is_bounded_allowlisted_and_never_echoes_unknown_values(self):
        a = dict(atMs=None, source='mango', state='stopped', output='unknown', restart=False)
        valid = dict(report(), playback=[a], evictedPlayback=0)
        self.assertIsNone(reports.recovery(valid)['playback']['changes'][0]['atMs'])
        for values in ({'title': 'private'}, {'source': 'private'}, {'output': 'a'*32},
                       {'atMs': False}, {'atMs': -1}, {'state': 'private'}, {'restart': 1},
                       {'state': []}, {'source': None}, {'output': {}}):
            with self.subTest(values=values), self.assertRaises(reports.ReportError) as error:
                reports.recovery(dict(valid, playback=[dict(a, **values)]))
            self.assertNotIn('private', str(error.exception))
        for bad in (dict(report(), playback=[a]), dict(report(), evictedPlayback=0),
                    dict(valid, evictedPlayback=True), dict(valid, evictedPlayback=-1),
                    dict(valid, playback=[a]*257), dict(valid, capacity=1, playback=[a, a]),
                    dict(valid, playback=[]), dict(valid, playback='private')):
            with self.subTest(bad=bad), self.assertRaises(reports.ReportError):
                reports.recovery(bad)

    def test_failed_paused_play_is_distinct_from_a_regular_skip(self):
        trial = report([
            row('a', operation='PLAY_ADJACENT', result='error', error='STALE_SOURCE', terminalApplied=True),
            row('b', operation='NEXT', result='result', hostOutcome='dispatched', terminalApplied=True),
        ])
        reports.validate(trial)
        failure, = reports.recovery(trial)['requestProblems']
        self.assertEqual(failure['operation'], 'PLAY_ADJACENT')
        self.assertNotEqual(failure['nextSameOperation'], 'dispatched')

    def test_repeated_mango_failures_with_live_reads_use_registration_order(self):
        errors = [row(f'm{i}', operation='SET_PLAYING', result='error', error='SOURCE_NOT_READY',
                      terminalApplied=True) for i in range(3)]
        state = row('read', operation='GET_STATE', result='result', terminalApplied=True)
        play = row('resolved', operation='SET_PLAYING', result='result', terminalApplied=True,
                   hostOutcome='observed')
        result = reports.recovery(report([state, *errors[:2], dict(state, id='read2'), errors[2], play]))
        self.assertEqual(result['requestProblems'], [
            dict(first=2, last=5, operation='SET_PLAYING', source='mango', result='error',
                 error='SOURCE_NOT_READY', attempts=3, stateReadsBetween=1,
                 nextSameOperation='observed', acceptedWithoutReply=0)])
        self.assertEqual(result['physicalRecovery'], 'NOT_ADJUDICATED')

    def test_different_sources_failed_reads_and_unapplied_replies_break_a_run(self):
        reject = row('a', result='error', error='OUTPUT_CHANGED', terminalApplied=True)
        problem = reports.recovery(report([
            reject, dict(reject, id='b', source='apple'), dict(reject, id='c', source='apple', operation='BROWSE'),
            row('read', operation='GET_STATE', result='result', terminalApplied=False),
            dict(reject, id='d', source='apple', operation='BROWSE'),
            row('lost', source='apple', result='connection_lost', accepted=True),
            row('new', source='apple', result='result', hostOutcome='dispatched', terminalApplied=True),
        ]))['requestProblems']
        self.assertEqual([p['first'] for p in problem], [1, 2, 3, 4, 5, 6])
        self.assertEqual(problem[3]['result'], 'unapplied_reply')
        self.assertEqual(problem[5]['nextSameOperation'], 'dispatched')
        self.assertEqual(problem[5]['acceptedWithoutReply'], 1)
        self.assertTrue(all(i['stateReadsBetween'] == 0 for i in problem))

    def test_state_after_last_error_is_not_counted_between_errors(self):
        bad = row('fail', source='apple', result='error', error='UI_TREE_CHANGED', terminalApplied=True)
        state = row('s', operation='GET_STATE', source='apple', result='result', terminalApplied=True)
        reply = row('again', source='apple', result='result', terminalApplied=True)
        result = reports.recovery(report([bad, state, reply]))
        self.assertEqual(result['requestProblems'][0]['stateReadsBetween'], 0)
        self.assertEqual(result['requestProblems'][0]['nextSameOperation'], 'result')
        self.assertEqual(reports.recovery(report([bad, dict(state, source='mango'), reply]))
                         ['requestProblems'][0]['nextSameOperation'], None)

    def test_measures_only_a_known_connected_return(self):
        first = dict(report(), authorized=True, connectionPhase='connected',
                     connections=[{'atMs': 7, 'phase': 'connected'}])
        after = dict(first, connections=first['connections'] + [
            {'atMs': 100, 'phase': 'connecting'}, {'atMs': 201, 'phase': 'retrying'},
            {'atMs': 810, 'phase': 'connecting'}, {'atMs': 2500, 'phase': 'connected'}])
        result = reports.recovery(after, first)
        self.assertEqual(result['linkChanges'], [
            dict(firstPhase='connecting', finalPhase='connected', retries=1, phaseSpanMs=2400)])
        self.assertFalse(result['requestProblems'])
        self.assertEqual(reports.recovery(after)['linkChanges'], result['linkChanges'])
        # Do not promote the very first connection, or a connection after an explicit stop.
        prefixed = dict(after, connections=[{'atMs': 1, 'phase': 'idle'}, {'atMs': 2, 'phase': 'connecting'}]
                        + after['connections'] + [{'atMs': 2510, 'phase': 'idle'},
                                                {'atMs': 2650, 'phase': 'connecting'},
                                                {'atMs': 2900, 'phase': 'connected'}])
        self.assertEqual(reports.recovery(prefixed)['linkChanges'], result['linkChanges'])

    def test_disconnected_unfinished_and_unordered_phases_are_never_timed_as_success(self):
        for times, final, expected in [([12, None, 31], 'connected', None), ([12, 5, 31], 'connected', None),
                                       ([12, 15, 31], 'failed', None), ([12, 15, 31], 'waiting', None)]:
            seq = [('connected', 1), ('connecting', times[0]), ('retrying', times[1]), (final, times[2])]
            result = reports.recovery(dict(report(), connections=[{'phase': k, 'atMs': t} for k, t in seq]))
            self.assertEqual(result['linkChanges'], [
                dict(firstPhase='connecting', finalPhase=final, retries=1, phaseSpanMs=expected)])

    def test_recovery_needs_ordered_time_from_the_previous_connection(self):
        for at in [None, 999]:
            first = dict(report(), authorized=True, connectionPhase='connected',
                         connections=[{'phase': 'connected', 'atMs': at}])
            later = dict(first, connections=first['connections'] + [
                {'phase': 'retrying', 'atMs': 10}, {'phase': 'connected', 'atMs': 20}])
            for baseline in [None, first]:
                changes = reports.recovery(later, baseline)['linkChanges']
                self.assertEqual(len(changes), 1)
                self.assertIsNone(changes[0]['phaseSpanMs'])
            # A later ordered interval is independently measurable.
            later['connections'].extend([{'phase': 'retrying', 'atMs': 30}, {'phase': 'connected', 'atMs': 40}])
            self.assertEqual(reports.recovery(later)['linkChanges'][1]['phaseSpanMs'], 10)

    def test_new_attempt_after_background_timeout_is_separate_from_link_failure(self):
        # A later connection cannot turn a failed background wait into one
        # long successful return, or say what started the new attempt.
        old = dict(report(), authorized=True, connectionPhase='connected',
                   connections=[dict(phase='connected', atMs=1)])
        seq = [('connecting', 5), ('retrying', 13), ('waiting', 23), ('retrying', 60023),
               ('connecting', 61023), ('failed', 70023), ('connecting', 103551), ('connected', 104034)]
        new = dict(old, connections=old['connections'] + [dict(phase=p, atMs=t) for p, t in seq])
        for baseline in (None, old):
            value = reports.recovery(new, baseline)
            self.assertEqual(value['linkChanges'], [
                dict(firstPhase='connecting', finalPhase='failed', retries=2, phaseSpanMs=None)])
            self.assertEqual(value['attemptsAfterFailure'], [
                dict(failedAtMs=70023, startedAtMs=103551, gapMs=33528, firstPhase='connecting',
                     finalPhase='connected', retries=0, phaseSpanMs=483)])
            self.assertEqual(value['physicalRecovery'], 'NOT_ADJUDICATED')

    def test_new_attempt_can_begin_at_a_failed_baseline_after_rollover(self):
        old = dict(report(), capacity=2, connectionPhase='failed', connections=[dict(phase='failed', atMs=9)])
        new = dict(old, authorized=True, connectionPhase='connected', evictedConnections=1,
                   connections=[dict(phase='connecting', atMs=22), dict(phase='connected', atMs=31)])
        self.assertEqual(reports.recovery(new)['attemptsAfterFailure'], [])
        value = reports.recovery(new, old)
        self.assertTrue(value['historyTruncated'])
        self.assertEqual(value['connectionEvents'], 2)
        self.assertEqual(value['linkChanges'], [])
        self.assertEqual(value['attemptsAfterFailure'], [
            dict(failedAtMs=9, startedAtMs=22, gapMs=13, firstPhase='connecting',
                 finalPhase='connected', retries=0, phaseSpanMs=9)])
        for change in [dict(authorized=True), dict(connectionPhase='idle')]:
            self.assertEqual(reports.recovery(new, dict(old, **change))['attemptsAfterFailure'], [])

    def test_new_attempt_does_not_bridge_a_stop_or_expose_unknown_phases(self):
        for boundary in ('idle', 'choosing', 'busy', 'approval', 'private label', 'permission', 'moved'):
            seq = ['failed', boundary, 'connecting', 'connected', 'failed', 'retrying', 'private label']
            data = dict(report(), connections=[dict(phase=name, atMs=i) for i, name in enumerate(seq)])
            value = reports.recovery(data)
            self.assertEqual(value['attemptsAfterFailure'], [
                dict(failedAtMs=4, startedAtMs=5, gapMs=1, firstPhase='retrying',
                     finalPhase='other', retries=1, phaseSpanMs=None)])
            self.assertNotIn('private label', json.dumps(value))

    def test_retry_times_require_ordered_clocks_but_keep_the_observations(self):
        for times, gap, span in [
                ((None, 10, 11, 12), None, None), ((15, 10, 11, 12), None, None),
                ((8, None, 11, 12), None, None), ((8, 10, None, 12), 2, None),
                ((8, 10, 9, 12), 2, None), ((8, 10, 11, None), 2, None),
                ((8, 10, 11, 10), 2, None), ((8, 8, 8, 8), 0, 0)]:
            data = dict(report(), connections=[dict(phase=p, atMs=t) for p, t in zip(
                ['failed', 'waiting', 'connecting', 'connected'], times)])
            self.assertEqual(reports.recovery(data)['attemptsAfterFailure'], [
                dict(failedAtMs=times[0], startedAtMs=times[1], gapMs=gap, firstPhase='waiting',
                     finalPhase='connected', retries=0, phaseSpanMs=span)])

    def test_failed_and_incomplete_attempts_are_not_counted_twice_across_exports(self):
        phases = ['failed', 'connecting', 'retrying', 'failed', 'waiting', 'retrying']
        value = dict(report(), connections=[dict(phase=p, atMs=i) for i, p in enumerate(phases)])
        observed = reports.recovery(value)['attemptsAfterFailure']
        self.assertEqual(observed, [
            dict(failedAtMs=0, startedAtMs=1, gapMs=1, firstPhase='connecting',
                 finalPhase='failed', retries=1, phaseSpanMs=None),
            dict(failedAtMs=3, startedAtMs=4, gapMs=1, firstPhase='waiting',
                 finalPhase='retrying', retries=1, phaseSpanMs=None)])
        mid = dict(value, connections=value['connections'][:2], connectionPhase='connecting')
        self.assertEqual(reports.recovery(value, mid)['attemptsAfterFailure'], observed[1:])
        self.assertEqual(reports.recovery(value, value)['attemptsAfterFailure'], [])

    def test_wait_interrupted_by_another_retry_is_distinct_from_a_direct_return(self):
        first = dict(report(), authorized=True, connectionPhase='connected',
                     connections=[dict(phase='connected', atMs=5)])
        phases = [('retrying', 10), ('waiting', 20), ('connecting', 4176), ('retrying', 4200),
                  ('waiting', 5100), ('connecting', 24866), ('connected', 24900)]
        last = dict(first, connections=first['connections'] + [dict(phase=p, atMs=t) for p, t in phases])
        expected = [dict(atMs=20, phaseSpanMs=4156, nextPhase='connecting', afterConnecting='retrying'),
                    dict(atMs=5100, phaseSpanMs=19766, nextPhase='connecting', afterConnecting='connected')]
        for before in [first, None]:
            result = reports.recovery(last, before)
            self.assertEqual(result['waits'], expected)
            self.assertEqual(result['physicalRecovery'], 'NOT_ADJUDICATED')
        # An interval beginning in the middle of an existing wait has no new wait entry.
        mid = dict(first, authorized=False, connectionPhase='waiting', connections=last['connections'][:3])
        self.assertEqual(reports.recovery(last, mid)['waits'], expected[1:])

    def test_wait_deadline_followed_by_separate_unfinished_wait(self):
        seq = [('waiting', 1), ('waiting', 2), ('retrying', 61707), ('connecting', 62000),
               ('retrying', 70200), ('waiting', 70500)]
        result = reports.recovery(dict(report(), connections=[dict(phase=p, atMs=t) for p, t in seq]))
        self.assertEqual(result['linkChanges'], [])
        self.assertEqual(result['waits'], [
            dict(atMs=1, phaseSpanMs=61706, nextPhase='retrying', afterConnecting=None),
            dict(atMs=70500, phaseSpanMs=None, nextPhase=None, afterConnecting=None)])

    def test_baseline_wait_is_excluded_even_after_eviction_and_repeated_phase(self):
        baseline = dict(report(), capacity=3, connectionPhase='waiting',
                        connections=[dict(atMs=1, phase='waiting')])
        after = dict(baseline, evictedConnections=1, connectionPhase='connected', authorized=True,
                     connections=[dict(atMs=2, phase='waiting'), dict(atMs=3, phase='connecting'),
                                  dict(atMs=4, phase='connected')])
        self.assertTrue(reports.recovery(after)['historyTruncated'])
        self.assertEqual(reports.recovery(after, baseline)['waits'], [])

    def test_wait_does_not_look_past_a_failed_connection_for_a_better_result(self):
        events = [dict(phase=name, atMs=i) for i, name in enumerate(
            ('waiting', 'connecting', 'connecting', 'failed', 'connecting', 'connected'))]
        self.assertEqual(reports.recovery(dict(report(), connections=events))['waits'], [
            dict(atMs=0, phaseSpanMs=1, nextPhase='connecting', afterConnecting='failed')])

    def test_wait_times_require_ordered_observations_and_never_disclose_unknown_phases(self):
        for stamps in [(None, 10, 11, 20), (12, 10, 11, 20), (1, None, 11, 20),
                       (1, 10, None, 20), (1, 10, 9, 20), (1, 10, 11, None), (1, 10, 21, 20)]:
            phases = ['connected', 'waiting', 'waiting', 'connecting', 'private phone']
            events = [dict(phase=p, atMs=t) for p, t in zip(phases, (*stamps, 30))]
            result = reports.recovery(dict(report(), connections=events))
            self.assertEqual(result['waits'], [
                dict(atMs=stamps[1], phaseSpanMs=None, nextPhase='connecting', afterConnecting='other')])
            self.assertNotIn('private', json.dumps(result))

    def test_wait_stops_at_first_transition_even_on_tied_timestamps(self):
        seq = [('waiting', 8), ('idle', 8), ('connecting', 9), ('connected', 20),
               ('waiting', 40), ('connecting', 41), ('connecting', 42)]
        data = dict(report(), connections=[dict(phase=p, atMs=t) for p, t in seq])
        self.assertEqual(reports.recovery(data)['waits'], [
            dict(atMs=8, phaseSpanMs=0, nextPhase='idle', afterConnecting=None),
            dict(atMs=40, phaseSpanMs=1, nextPhase='connecting', afterConnecting=None)])

    def test_invalid_export_phase_is_rejected_before_summarizing(self):
        with self.assertRaises(reports.ReportError):
            reports.recovery(dict(report(), connectionPhase=[]))

    def test_recovery_input_cannot_leak_data_or_join_sessions(self):
        data = report([row('private-id', result='error', terminalApplied=True, error='private title'),
                       row('second', result='timeout', accepted=True), row('wait')])
        data['os']['model'] = 'private model'
        data['connections'] = [{'phase': 'connected', 'atMs': 1}, {'phase': 'private reason', 'atMs': 3}]
        data['evictedRequests'] = 1
        original = copy.deepcopy(data)
        result = reports.recovery(data)
        self.assertTrue(result['historyTruncated'])
        self.assertEqual(result['requestProblems'][0]['error'], 'OTHER')
        self.assertEqual(result['requestProblems'][1]['acceptedWithoutReply'], 1)
        self.assertEqual(result['requestProblems'][2]['result'], 'pending')
        self.assertNotIn('private', json.dumps(result))
        self.assertEqual(original, data)
        with self.assertRaises(reports.ReportError):
            reports.recovery(data, report(session='another'))

    def test_reset_limits_before_history_and_interrupted_return(self):
        old = dict(report([row('past', result='timeout')]), authorized=True, connectionPhase='connected',
                   connections=[{'phase': 'connected', 'atMs': 4}])
        after = dict(old, connections=old['connections'] + [
            {'phase': 'retrying', 'atMs': 100}, {'phase': 'idle', 'atMs': 110},
            {'phase': 'connecting', 'atMs': 120}, {'phase': 'connected', 'atMs': 130}])
        self.assertEqual(reports.recovery(after, old)['requestProblems'], [])
        self.assertEqual(reports.recovery(after, old)['linkChanges'],
                         [dict(firstPhase='retrying', finalPhase='idle', retries=1, phaseSpanMs=None)])
        with self.assertRaises(reports.ReportError):
            reports.recovery(after, dict(old, requests=[row('past')]))

    def test_submission_is_separate_from_acknowledgement_and_application(self):
        value = reports.summarize([report([row(firstWriteSubmittedAfterMs=2, writeAcknowledgedAfterMs=8)])])
        group = value['groups'][0]
        self.assertEqual(group['firstAttWriteSubmitted']['p95Ms'], 2)
        self.assertEqual(group['attWriteAcknowledged']['p95Ms'], 8)
        self.assertEqual(group['appliedResult']['samples'], 0)

    def test_legacy_or_null_submission_is_not_inferred_from_reply_or_ack(self):
        for changes in ({}, {'firstWriteSubmittedAfterMs': None}):
            value = reports.summarize([report([row(result='result', finishedAfterMs=20, writeAcknowledgedAfterMs=10, terminalApplied=True, **changes)])])
            self.assertEqual(value['groups'][0]['firstAttWriteSubmitted']['samples'], 0)

    def test_invalid_submission_durations_and_order_are_rejected(self):
        for value in [-1, True, 1.5, '2']:
            with self.assertRaises(reports.ReportError):
                reports.summarize([report([row(firstWriteSubmittedAfterMs=value)])])
        for changes in [dict(firstWriteSubmittedAfterMs=9, writeAcknowledgedAfterMs=8),
                        dict(firstWriteSubmittedAfterMs=11, finishedAfterMs=10, result='connection_lost')]:
            with self.assertRaises(reports.ReportError):reports.summarize([report([row(**changes)])])

    def test_overlapping_submission_exports_merge_in_both_orders(self):
        old = report([row(result='result', finishedAfterMs=20, terminalApplied=True, writeAcknowledgedAfterMs=10)])
        newer = copy.deepcopy(old); newer['requests'][0]['firstWriteSubmittedAfterMs'] = 2
        for values in ([old, newer, old], [newer, old, newer]):
            value = reports.summarize(values)
            self.assertEqual(value['uniqueRequests'], 1)
            self.assertEqual(value['groups'][0]['firstAttWriteSubmitted']['p95Ms'], 2)

    def test_merged_submission_cannot_conflict_or_follow_ack_or_local_loss(self):
        for first, second in [
            (row(firstWriteSubmittedAfterMs=1), row(firstWriteSubmittedAfterMs=2)),
            (row(firstWriteSubmittedAfterMs=10), row(writeAcknowledgedAfterMs=5)),
            (row(firstWriteSubmittedAfterMs=12), row(result='connection_lost', finishedAfterMs=10))]:
            with self.assertRaises(reports.ReportError):reports.summarize([report([first]), report([second])])

    def test_write_ack_is_optional_for_legacy_and_never_inferred_from_reply(self):
        value = reports.summarize([report([row(result='result', finishedAfterMs=80, terminalApplied=True)])])
        self.assertEqual(value['groups'][0]['attWriteAcknowledged']['samples'], 0)
        value = reports.summarize([report([row(writeAcknowledgedAfterMs=None)])])
        self.assertIsNone(value['groups'][0]['attWriteAcknowledged']['p95Ms'])

    def test_write_ack_merges_after_terminal_in_either_order_without_changing_reply_time(self):
        first = report([row(result='result', finishedAfterMs=20, terminalApplied=True, writeAcknowledgedAfterMs=None)])
        second = copy.deepcopy(first); second['requests'][0]['writeAcknowledgedAfterMs'] = 30
        a = reports.summarize([first, second]); b = reports.summarize([second, first])
        self.assertEqual(a, b)
        self.assertEqual(a['groups'][0]['attWriteAcknowledged']['p95Ms'], 30)
        self.assertEqual(a['groups'][0]['terminalReply']['p95Ms'], 20)
        self.assertEqual(a['groups'][0]['acceptedReceipt']['samples'], 0)
        self.assertEqual(a['physicalT04'], 'NOT_ADJUDICATED')

    def test_write_ack_conflicts_invalid_values_and_post_loss_attribution_are_rejected(self):
        for value in (-1, True, '1', 2**63):
            with self.subTest(value=value), self.assertRaises(reports.ReportError):
                reports.summarize([report([row(writeAcknowledgedAfterMs=value)])])
        with self.assertRaises(reports.ReportError):
            reports.summarize([report([row(writeAcknowledgedAfterMs=1)]), report([row(writeAcknowledgedAfterMs=2)])])
        with self.assertRaises(reports.ReportError):
            reports.summarize([report([row(result='connection_lost', finishedAfterMs=10, writeAcknowledgedAfterMs=11)])])

    def test_valid_write_ack_survives_later_loss_without_counting_as_applied_state(self):
        value = reports.summarize([report([row(result='connection_lost', finishedAfterMs=40, writeAcknowledgedAfterMs=10)])])
        self.assertEqual(value['groups'][0]['attWriteAcknowledged']['samples'], 1)
        self.assertEqual(value['groups'][0]['appliedResult']['samples'], 0)

    def test_empty_and_missing_durations_never_imply_pass_or_zero(self):
        value = reports.summarize([report()])
        self.assertEqual(value['uniqueRequests'], 0)
        self.assertEqual(value['groups'], [])
        self.assertEqual(value['physicalT04'], 'NOT_ADJUDICATED')
        value = reports.summarize([report([row(result='result', terminalApplied=True)])])
        self.assertEqual(value['groups'][0]['appliedResult'], {'samples': 0, 'p50Ms': None, 'p95Ms': None, 'maxMs': None})

    def test_overlapping_exports_merge_in_either_order_without_double_counting(self):
        pending = row(accepted=True, acceptedAfterMs=20)
        complete = row(accepted=True, acceptedAfterMs=20, finishedAfterMs=80, result='result', terminalApplied=True, hostOutcome='observed')
        a, b = report([pending]), report([complete])
        before = copy.deepcopy([a, b])
        for inputs in ([a, b, a, b], [b, a, b, a]):
            value = reports.summarize(inputs)
            self.assertEqual(value['uniqueRequests'], 1)
            group = value['groups'][0]
            self.assertEqual(group['acceptedReceipt']['p95Ms'], 20)
            self.assertEqual(group['hostObservedAppliedResult']['samples'], 1)
        self.assertEqual([a, b], before)

    def test_applied_observed_dispatched_error_and_loss_are_separate(self):
        rows = [row('observed', result='result', finishedAfterMs=100, terminalApplied=True, hostOutcome='observed'),
                row('dispatched', result='result', finishedAfterMs=200, terminalApplied=True, hostOutcome='dispatched'),
                row('ignored', result='result', finishedAfterMs=300, hostOutcome='observed'),
                row('error', result='error', finishedAfterMs=400, terminalApplied=True, error='SOURCE_BUSY'),
                row('lost', result='connection_lost', finishedAfterMs=500, accepted=True, acceptedAfterMs=50)]
        group = reports.summarize([report(rows)])['groups'][0]
        self.assertEqual(group['terminalReply']['samples'], 4)
        self.assertEqual(group['appliedResult']['samples'], 2)
        self.assertEqual(group['hostObservedAppliedResult']['samples'], 1)
        self.assertEqual(group['acceptedReceipt']['samples'], 1)
        self.assertEqual(group['outcomes'], {'connection_lost': 1, 'error': 1, 'result': 3})

    def test_distinguishes_an_apple_list_failure_from_a_lost_selection(self):
        def failure(key, operation, code):
            return row(key, source='apple', operation=operation, result='error', error=code,
                       accepted=True, acceptedAfterMs=100, terminalApplied=True, finishedAfterMs=3700)
        initial = report([row('later', source='apple', accepted=True, acceptedAfterMs=50)])
        final = report([
            failure('opening', 'BROWSE', 'APPLE_SESSION_STARTED'),
            failure('page', 'BROWSE', 'UI_PLAYER_COVERED'),
            failure('late', 'PLAY_ITEM', 'UI_TREE_CHANGED'),
            failure('after', 'PLAY_ITEM', 'APPLE_SELECTION_UNCONFIRMED'),
            failure('unknown', 'PLAY_ITEM', 'PRIVATE_TRACK_TITLE'),
            row('later', source='apple', accepted=True, acceptedAfterMs=50,
                result='connection_lost', finishedAfterMs=190),
            row('noAck', source='apple', result='timeout', finishedAfterMs=300),
            row('ok', source='apple', startedMs=None, result='result', terminalApplied=True,
                hostOutcome='dispatched', finishedAfterMs=None),
            row('pending', source='apple', accepted=True, acceptedAfterMs=60),
        ])
        value = reports.summarize([initial, final, final])
        browse, play = value['groups']
        self.assertEqual(browse['errorCodes'], {'APPLE_SESSION_STARTED': 1, 'UI_PLAYER_COVERED': 1})
        self.assertEqual(browse['acceptedWithoutReply'], {})
        self.assertEqual(play['errorCodes'], {'UI_TREE_CHANGED': 1, 'APPLE_SELECTION_UNCONFIRMED': 1, 'OTHER': 1})
        self.assertNotIn('PRIVATE_TRACK_TITLE', json.dumps(value))
        self.assertEqual(play['acceptedWithoutReply'], {'connection_lost': 1, 'pending': 1})
        self.assertEqual(play['appliedHostOutcomes'], {'dispatched': 1})
        self.assertEqual(play['appliedResult']['samples'], 0)
        self.assertEqual(value['physicalT04'], 'NOT_ADJUDICATED')

    def test_shared_apple_error_categories_survive_a_late_reply(self):
        path = Path(__file__).resolve().parents[2] / 'protocol/fixtures/request-journal.json'
        case = next(case for case in json.loads(path.read_text(encoding='utf-8'))
                    if case['name'].startswith('Apple section restart'))
        summary = reports.summarize([report(case['expected']['requests'])])
        self.assertEqual(summary['uniqueRequests'], 3)
        self.assertEqual(summary['groups'][1]['errorCodes'],
                         {'APPLE_SELECTION_UNCONFIRMED': 1, 'UI_PLAYER_COVERED': 1})
        for group in summary['groups']:
            self.assertEqual(group['appliedHostOutcomes'], {})
            self.assertEqual(group['acceptedWithoutReply'], {})

    def test_interval_timeline_keeps_registration_order_and_distinguishes_replies(self):
        prior = row('past', startedMs=0, result='result', terminalApplied=True, finishedAfterMs=100)
        first = report([prior])
        first['connections'] = [{'atMs': 0, 'phase': 'connected'}]
        def browse(key, at, code=None):
            return row(key, operation='BROWSE', source='apple', startedMs=at, finishedAfterMs=3300,
                       result='error' if code else 'result', error=code, terminalApplied=True)
        second = report([
            dict(prior, writeAcknowledgedAfterMs=115),
            browse('start', 200, 'APPLE_SESSION_STARTED'),
            browse('fresh', 3800),
            row('tap', source='apple', startedMs=8000, accepted=True, acceptedAfterMs=22,
                result='result', hostOutcome='dispatched', finishedAfterMs=4378,
                writeAcknowledgedAfterMs=18, terminalApplied=True),
            row('check', operation='GET_STATE', startedMs=8000, source='apple', finishedAfterMs=200,
                terminalApplied=True, result='result'),
            row('lost', source='apple', startedMs=None, result='connection_lost'),
        ])
        second['connections'] = first['connections'] + [{'atMs': 13000, 'phase': 'retrying'}]
        original = copy.deepcopy([first, second])
        regular = reports.since(first, second)
        self.assertNotIn('timeline', regular)
        value = reports.since(first, second, timeline=True)
        trace = value.pop('timeline')
        self.assertEqual(value, regular)
        self.assertEqual(trace['connections'], [{'atMs': 13000, 'phase': 'retrying'}])
        requests = trace['requests']
        self.assertEqual([item['operation'] for item in requests],
                         ['BROWSE', 'BROWSE', 'PLAY_ITEM', 'GET_STATE', 'PLAY_ITEM'])
        self.assertEqual([item['startedMs'] for item in requests], [200, 3800, 8000, 8000, None])
        self.assertEqual(requests[0]['error'], 'APPLE_SESSION_STARTED')
        self.assertEqual(requests[1]['result'], 'result')
        self.assertEqual(requests[2]['hostOutcome'], 'dispatched')
        self.assertEqual(requests[2]['writeAcknowledgedAfterMs'], 18)
        self.assertEqual(requests[2]['finishedAfterMs'], 4378)
        self.assertEqual(requests[3]['finishedAfterMs'], 200)
        self.assertEqual(requests[4]['result'], 'connection_lost')
        self.assertIsNone(requests[4]['finishedAfterMs'])
        self.assertEqual([first, second], original)

    def test_timeline_excludes_identifiers_and_unrecognized_text(self):
        prior = report()
        other = report([row('private-id', result='error', error='private-title')])
        other['connections'] = [{'atMs': None, 'phase': 'private-phase'}]
        trace = reports.since(prior, other, timeline=True)['timeline']
        self.assertEqual(trace['connections'], [{'atMs': None, 'phase': 'other'}])
        self.assertEqual(trace['requests'][0]['error'], 'OTHER')
        self.assertNotIn('id', trace['requests'][0])
        for private in ('private-', 'fixture', 'session-A'):
            self.assertNotIn(private, json.dumps(trace))
        other['requests'][0]['unexpected'] = 'not allowed'
        with self.assertRaises(reports.ReportError):
            reports.since(prior, other, timeline=True)

    def test_since_excludes_earlier_selections_and_late_write_receipts(self):
        past = row('past', source='apple', result='result', terminalApplied=True, finishedAfterMs=10)
        failure = row('new', source='apple', result='error', terminalApplied=True, finishedAfterMs=3627,
                      accepted=True, acceptedAfterMs=163, error='UI_TREE_CHANGED')
        first = report([past])
        first['connections'] = [{'atMs': 1, 'phase': 'connected'}]
        second = report([dict(past, writeAcknowledgedAfterMs=13), failure])
        second['connections'] = first['connections'] + [{'atMs': 12, 'phase': 'waiting'}]
        snapshot = copy.deepcopy([first, second])
        result = reports.since(first, second)
        self.assertEqual(result['uniqueRequests'], 1)
        self.assertEqual(result['interval'], {'baselineExcluded': True, 'newConnectionEvents': 1})
        self.assertEqual(result['groups'][0]['errorCodes'], {'UI_TREE_CHANGED': 1})
        self.assertEqual(result['groups'][0]['attWriteAcknowledged']['samples'], 0)
        self.assertEqual([first, second], snapshot)
        self.assertEqual(reports.since(second, second)['uniqueRequests'], 0)
        with self.assertRaises(reports.ReportError):
            reports.since(second, first)

    def test_since_accounts_for_bounded_history_but_rejects_a_gap(self):
        old = row('a', result='result', terminalApplied=True, finishedAfterMs=10)
        next_row = dict(old, id='b')
        first = dict(report([old, next_row]), capacity=2)
        later = dict(report([next_row, row('c')]), capacity=2, evictedRequests=1)
        self.assertEqual(reports.since(first, later)['uniqueRequests'], 1)
        for changes in [dict(evictedRequests=3), dict(evictedRequests=2),
                        dict(requests=[next_row]), dict(evictedConnections=1),
                        dict(requests=[next_row, old]), dict(requests=[dict(next_row, terminalApplied=False), row('c')])]:
            with self.subTest(changes=changes), self.assertRaises(reports.ReportError):
                reports.since(first, dict(later, **changes))
        complete = dict(later, evictedRequests=2, requests=[row('x'), row('y')])
        self.assertEqual(reports.since(first, complete)['uniqueRequests'], 2)

    def test_since_refuses_changed_build_session_or_unfinished_baseline(self):
        old = row('finished', result='result', finishedAfterMs=80)
        before = report([old])
        for bad in [report([old], session='new'), dict(before, capacity=16),
                    dict(before, os=dict(before['os'], version='later')),
                    dict(before, app=dict(before['app'], versionName='next')),
                    report([dict(old, finishedAfterMs=81)])]:
            with self.assertRaises(reports.ReportError):
                reports.since(before, bad)
        with self.assertRaises(reports.ReportError):
            reports.since(report([row()]), before)
        before['connections'] = [{'atMs': 1, 'phase': 'connected'}]
        with self.assertRaises(reports.ReportError):
            reports.since(before, dict(before, connections=[{'atMs': 2, 'phase': 'connected'}]))

    def test_conflicting_receipts_and_identities_are_rejected(self):
        base = row(accepted=True, acceptedAfterMs=20, result='result', finishedAfterMs=80)
        for key, value in [('operation', 'NEXT'), ('source', 'apple'), ('startedMs', 11),
                           ('acceptedAfterMs', 21), ('finishedAfterMs', 81), ('hostOutcome', 'observed')]:
            changed = dict(base, **{key: value})
            with self.subTest(key=key), self.assertRaises(reports.ReportError):
                reports.summarize([report([base]), report([changed])])
        with self.assertRaises(reports.ReportError):
            reports.summarize([report([row(result='result', finishedAfterMs=80)]), report([row(accepted=True, acceptedAfterMs=20)])])

    def test_sessions_require_explicit_combination_builds_remain_separate(self):
        a, b = report([row()]), report([row()], 'session-B')
        with self.assertRaises(reports.ReportError):
            reports.summarize([a, b])
        value = reports.summarize([a, b], allow_multiple_sessions=True)
        self.assertEqual(value['uniqueRequests'], 2)
        b['app']['baseApkSha256'] = 'b' * 64
        with self.assertRaises(reports.ReportError):
            reports.summarize([a, b], allow_multiple_sessions=True)

    def test_eviction_counts_take_session_maxima_not_sum_of_exports(self):
        a, b = report(), report()
        a['evictedRequests'], b['evictedRequests'] = 100, 120
        a['evictedConnections'], b['evictedConnections'] = 4, 5
        value = reports.summarize([a, b, a])
        self.assertEqual(value['evictedRequestsAtLeast'], 120)
        self.assertEqual(value['evictedConnectionsAtLeast'], 5)

    def test_ios_reused_version_numbers_cannot_combine_distinct_model_sessions(self):
        a, b = report([row()]), report([row()], 'session-B')
        for value in (a, b):
            value['platform'] = 'ios'
            del value['app']['baseApkSha256']
            value['app']['versionCode'] = '1'
            del value['os']['api']
        self.assertEqual(reports.summarize([a, a])['uniqueRequests'], 1)
        with self.assertRaises(reports.ReportError):
            reports.summarize([a, b], allow_multiple_sessions=True)

    def test_nearest_rank_and_clock_regression_do_not_manufacture_samples(self):
        values = [row(str(i), result='result', terminalApplied=True, finishedAfterMs=i) for i in range(1, 21)]
        values.append(row('bad-clock', startedMs=None, result='result', terminalApplied=True, finishedAfterMs=0))
        group = reports.summarize([report(values)])['groups'][0]
        self.assertEqual(group['appliedResult'], {'samples': 20, 'p50Ms': 10, 'p95Ms': 19, 'maxMs': 20})
        for invalid in [-1, True, 1.5]:
            with self.subTest(value=invalid), self.assertRaises(reports.ReportError):
                reports.summarize([report([row(finishedAfterMs=invalid)])])

    def test_bounded_read_duplicate_keys_and_unexpected_metadata_are_rejected(self):
        value = report()
        value['musicTitle'] = 'must never be summarized'
        with self.assertRaises(reports.ReportError):
            reports.summarize([value])
        with self.assertRaises(reports.ReportError):
            reports.summarize([report([row(source='private-title')])])
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / 'report.json'
            path.write_text('{"formatVersion":1,"formatVersion":1}')
            with self.assertRaises(reports.ReportError):
                reports.read_report(path)
            path.write_bytes(b' ' * 262145)
            with self.assertRaises(reports.ReportError):
                reports.read_report(path)
            path.write_text(json.dumps(report()))
            self.assertEqual(reports.read_report(path), report())


if __name__ == '__main__':
    unittest.main()
