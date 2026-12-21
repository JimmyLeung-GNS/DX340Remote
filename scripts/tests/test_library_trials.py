"""Regression tests on the published record and changed copies of its rows."""
import copy
import importlib.util
import json
from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location('trials', ROOT / 'scripts/summarize-library-trials.py')
trials = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(trials)


class LibraryTrials(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        path = ROOT / 'docs/test-results/2026-12-19-apple-library.json'
        cls.record = json.loads(path.read_text(encoding='utf-8'))

    def setUp(self):
        # Preserve the real failed attempts and the interrupted Mango run.
        self.record = copy.deepcopy(self.record)
        self.apple = next(t for t in self.record['offlineSelectionRuns'] if t['phone'] == 63)
        self.parts = self.record['mangoFiles63']['runs']

    def test_navigation_uses_recorded_play_order_not_selection_number(self):
        lines = trials.navigation(self.record, (118, 65))
        self.assertEqual(lines, [
            '118/65  [d20music65]  moves 0, n=16, write 94.5, reply 3000.5 (2926–3360)',
            '118/65  [d20music65]  moves 2, n=2, write 92.5, reply 5769 (5711–5827)',
            '118/65  [d20music65]  moves 3, n=1, write 88, reply 7972 (7972–7972)',
            '118/65  [d20music65]  moves 5, n=1, write 98, reply 10266 (10266–10266)',
        ])

    def test_navigation_keeps_interrupted_parts_separate(self):
        lines = trials.navigation(self.record, (118, 63))
        self.assertEqual(len(lines), 6)
        self.assertIn('[d20music63]  moves 0, n=11, write 96, reply 3110', lines[0])
        self.assertIn('[d20music63b]  moves 0, n=5, write 96, reply 3029', lines[3])
        self.assertIn('[d20music63b]  moves 4, n=1', lines[5])

    def test_navigation_preserves_missing_diagnostics(self):
        del self.parts[0]['cases'][1]['musicMoves']
        lines = trials.navigation(self.record, (118, 63))
        self.assertEqual(len(lines), 7)
        self.assertIn('moves 0, n=10', lines[0])
        self.assertIn('[d20music63]  moves unknown, n=1', lines[3])
        self.assertIn('[d20music63b]  moves 0, n=5', lines[4])

    def test_navigation_rejects_invalid_or_unmatched_cases(self):
        for bad in [False, 0.5, -1, '0', None]:
            with self.subTest(bad=bad):
                self.parts[0]['cases'][0]['musicMoves'] = bad
                with self.assertRaisesRegex(ValueError, 'move count'):
                    trials.navigation(self.record, (118, 63))
        self.parts[0]['cases'][0]['musicMoves'] = 3
        self.parts[0]['cases'][0]['pausedMs'] = 0
        with self.assertRaisesRegex(ValueError, 'advance'):
            trials.navigation(self.record, (118, 63))

    def test_navigation_requires_a_selected_mango_run(self):
        del self.record['mangoFiles65']
        with self.assertRaisesRegex(ValueError, 'No Mango'):
            trials.navigation(self.record, (118, 65))

    def test_navigation_does_not_tot_up_two_partial_runs_with_bad_requests(self):
        self.parts[0]['requests'] = [x for x in self.parts[0]['requests']
                                     if x['operation'] != 'PLAY_ITEM']
        with self.assertRaisesRegex(ValueError, 'order'):
            trials.navigation(self.record, (118, 63))

    def test_reports_both_sources_for_exact_build_pair(self):
        lines = trials.summarize(self.record, (118, 63))
        self.assertEqual(len(lines), 2)
        self.assertIn('7 outside previous queue, rows reusable', lines[0])
        self.assertIn('Play p95 in ms (write 117, reply 5314)', lines[0])
        self.assertNotIn('p95', lines[1])
        self.assertIn('17 FLAC, 3 WAV, 4 folders', lines[1])
        self.assertIn('separate runs', lines[1])
        with self.assertRaisesRegex(ValueError, 'No selection trials'):
            trials.summarize(self.record, (117, 63))

    def test_both_current_runs_include_their_own_timing(self):
        apple, mango = trials.summarize(self.record, (118, 65))
        self.assertIn('7 outside previous queue, rows reusable', apple)
        self.assertIn('write 105, reply 5343', apple)
        self.assertIn('17 FLAC, 3 WAV, 4 folders', mango)
        self.assertIn('write 101, reply 7972', mango)
        self.assertNotIn('separate runs', mango)

    def test_missing_historical_row_checks_stay_unknown(self):
        line, = trials.summarize(self.record, (77, 35))
        self.assertIn('row reuse unverified', line)

    def test_expired_rows_and_failed_requests_are_separate_from_repeat(self):
        first, = trials.summarize(self.record, (86, 39))
        failure, repeat = trials.summarize(self.record, (87, 40))
        self.assertIn('FAILED · 19/20 dispatched', first)
        self.assertIn('FAILED · 9 taps, 1 disabled row', failure)
        self.assertIn('repeat · 5 taps', repeat)

    def test_cannot_move_disabled_row_to_clean_matrix(self):
        self.apple['cases'][8]['enabledWhilePlayingAndPaused'] = False
        with self.assertRaisesRegex(ValueError, 'Unresolved Apple'):
            trials.summarize(self.record)

    def test_missing_renewal_fails_even_with_all_play_replies(self):
        self.apple['cases'][2]['renewal'] = 'actions-changed'
        with self.assertRaisesRegex(ValueError, 'remain usable'):
            trials.summarize(self.record)

    def test_duplicate_case_cannot_replace_a_song(self):
        self.apple['cases'][1] = self.apple['cases'][0]
        with self.assertRaisesRegex(ValueError, 'different selection'):
            trials.summarize(self.record)

    def test_wrong_queue_count(self):
        self.apple['outsidePrecedingQueue'] += 1
        with self.assertRaisesRegex(ValueError, 'Outside-queue'):
            trials.summarize(self.record)

    def test_ack_without_progress(self):
        row = self.apple['cases'][0]
        row['ms2'] = row['ms1']
        with self.assertRaisesRegex(ValueError, 'did not advance'):
            trials.summarize(self.record)

    def test_reply_cannot_precede_write(self):
        self.apple['playItemMs'][0]['finishedAfterMs'] = 0
        with self.assertRaisesRegex(ValueError, 'reversed Play timing'):
            trials.summarize(self.record)

    def test_reconnect_breaks_the_same_connection_claim(self):
        self.parts[0]['newConnectionEvents'] = 1
        with self.assertRaisesRegex(ValueError, 'Connection changed'):
            trials.summarize(self.record)

    def test_duplicates_across_trials_are_an_error(self):
        self.record['offlineSelectionRuns'].append(self.apple)
        with self.assertRaisesRegex(ValueError, 'repeated trial ID'):
            trials.summarize(self.record)

    def test_mixed_builds_or_missing_hash(self):
        self.parts[1]['phone'] = 60
        with self.assertRaisesRegex(ValueError, 'Mixed builds'):
            trials.summarize(self.record)
        self.record['buildsSha256']['phone']['60'] = 'bad'
        with self.assertRaisesRegex(ValueError, 'APK digest'):
            trials.summarize(self.record)

    def test_reordered_or_misrouted_mango_controls(self):
        requests = self.parts[0]['requests']
        play, pause = [r for r in requests if r['operation'] in ('PLAY_ITEM', 'SET_PLAYING')][:2]
        play['source'] = 'apple'
        with self.assertRaisesRegex(ValueError, 'Wrong source'):
            trials.summarize(self.record)
        play['source'] = 'mango'
        play['operation'], pause['operation'] = pause['operation'], play['operation']
        with self.assertRaisesRegex(ValueError, 'Wrong source'):
            trials.summarize(self.record)

    def test_partial_track_name_cannot_match_a_different_mango_song(self):
        row = self.parts[0]['cases'][0]
        row['file'] = '02. CALL AGAIN.flac'
        with self.assertRaisesRegex(ValueError, 'Mango label'):
            trials.summarize(self.record)

    def test_missing_mango_folder_is_not_a_valid_location(self):
        self.parts[1]['cases'][0]['folder'] = ''
        with self.assertRaisesRegex(ValueError, 'Mango label'):
            trials.summarize(self.record)

    def test_play_tail_is_recomputed_from_the_individual_requests(self):
        self.apple['latency']['PLAY_ITEM']['finishedAfterMs']['p95Ms'] -= 1
        with self.assertRaisesRegex(ValueError, 'Play timing summary'):
            trials.summarize(self.record)

    def test_saved_renewals_cannot_be_silently_downgraded_to_unchecked(self):
        del self.apple['usableBeforeDuringAndAfter']
        for row in self.apple['cases']:
            del row['enabledWhilePlayingAndPaused']
        with self.assertRaisesRegex(ValueError, 'remain usable'):
            trials.summarize(self.record)

    def test_changed_recording_is_not_counted(self):
        self.parts[1]['cases'][0]['observed'] = 'another track'
        with self.assertRaisesRegex(ValueError, 'Mango label'):
            trials.summarize(self.record)

    def test_separate_runs_are_checked_even_when_no_combined_percentile_is_shown(self):
        play = next(r for r in self.parts[1]['requests'] if r['operation'] == 'PLAY_ITEM')
        play['acceptedAfterMs'] = play['finishedAfterMs'] + 1
        with self.assertRaisesRegex(ValueError, 'reversed Play timing'):
            trials.summarize(self.record)

    def test_one_mango_trial_cannot_hide_a_second_id(self):
        self.record['mangoFiles60']['local'] = ['first', 'second']
        with self.assertRaisesRegex(ValueError, 'one trial ID'):
            trials.summarize(self.record)

    def test_failed_apple_selection_still_requires_timing(self):
        play = next(r for r in self.record['failedSelectionRun']['playItemMs'] if r.get('error'))
        play['acceptedAfterMs'] = None
        with self.assertRaisesRegex(ValueError, 'reversed Play timing'):
            trials.summarize(self.record)

    def test_interruption_cannot_be_silently_combined(self):
        self.record['mangoFiles63']['interruption'] = ''
        with self.assertRaisesRegex(ValueError, 'interruption'):
            trials.summarize(self.record)


class ControlTrials(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        path = ROOT / 'docs/test-results/2026-12-19-apple-library.json'
        published = json.loads(path.read_text(encoding='utf-8'))
        cls.record = {k: v for k, v in published.items()
                      if k.startswith('currentPlaybackControls')
                      or k in {'interruptedControlsMango65', 'buildsSha256'}}

    def setUp(self):
        self.record = copy.deepcopy(self.record)
        self.mango = self.record['currentPlaybackControls51']['mango']

    def test_controls_are_separate_from_library_selections(self):
        apple, mango = trials.summarize_controls(self.record, (107, 51))
        self.assertIn('Apple Music  100 controls', apple)
        self.assertIn('write 158, reply 655, observed 703', apple)
        self.assertIn('Mango  100 controls', mango)
        self.assertIn('write 149, reply 627, observed 500', mango)
        with self.assertRaisesRegex(ValueError, 'No control trials'):
            trials.summarize_controls(self.record, (118, 63))

    def test_all_published_control_records_can_be_recalculated(self):
        self.assertGreaterEqual(len(trials.summarize_controls(self.record)), 2)

    def test_interrupted_observation_cannot_be_counted_as_complete(self):
        lines = trials.summarize_controls(self.record, (118, 65))
        self.assertEqual(len(lines), 3)
        apple, partial, mango = lines
        self.assertIn('Apple Music  100 controls', apple)
        self.assertIn('write 96, reply 445, observed 657', apple)
        self.assertIn('70 controls verified, phone check missing on tap 71', partial)
        self.assertNotIn('p95', partial)
        self.assertIn('Mango  100 controls', mango)
        self.assertIn('write 100, reply 461, observed 500', mango)
        self.record['interruptedControlsMango65']['completeActions'] = 71
        with self.assertRaisesRegex(ValueError, 'interrupted Mango run'):
            trials.summarize_controls(self.record)

    def test_automatic_reads_do_not_count_as_deliberate_taps(self):
        self.mango['otherRequests']['NEXT'] = 1
        self.mango['totalRequests'] += 1
        with self.assertRaisesRegex(ValueError, 'request count'):
            trials.summarize_controls(self.record)

    def test_no_next_twice_in_a_row(self):
        self.mango['controlsObserved'][1]['action'] = 'Next'
        with self.assertRaisesRegex(ValueError, 'control order'):
            trials.summarize_controls(self.record)

    def test_pause_requires_progress_since_play(self):
        taps = self.mango['controlsObserved']
        taps[3]['positionMs'] = taps[2]['positionMs']
        with self.assertRaisesRegex(ValueError, 'Position did not advance'):
            trials.summarize_controls(self.record)

    def test_repeated_queue_title_does_not_count_as_an_advance(self):
        self.mango['orderedTitles'][-1] = self.mango['initial']
        with self.assertRaisesRegex(ValueError, 'queue titles'):
            trials.summarize_controls(self.record)

    def test_control_timing_is_recalculated_per_action(self):
        self.mango['timings']['Next']['reply']['p95Ms'] += 1
        with self.assertRaisesRegex(ValueError, 'Control timing'):
            trials.summarize_controls(self.record)

    def test_player_wake_invalidates_a_sleep_control_run(self):
        self.mango['wakeMarkersUnchanged'] = False
        with self.assertRaisesRegex(ValueError, 'control run conditions'):
            trials.summarize_controls(self.record)

    def test_different_source_is_rejected(self):
        self.mango['source'] = 'apple'
        with self.assertRaisesRegex(ValueError, 'Wrong source'):
            trials.summarize_controls(self.record)


if __name__ == '__main__':
    unittest.main()
