"""Exercise the shared iOS simulator launch policy without Apple hardware."""
import json
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


@unittest.skipUnless(shutil.which('sh'), 'requires POSIX sh')
class SharedCaptureTests(unittest.TestCase):
    def simulate(self, mode, *, tab='player', listed='4521', launch='4521', conditional=False):
        script = Path(__file__).with_name('build-phone-ios.sh').read_text(encoding='utf-8')
        functions = script[script.index('capture() {'):script.index('xcrun simctl ui "$simulator" appearance light')]
        harness = r"""
set -eu
simulator=unit-test
sleep() { :; }
xcrun() {
    [ "$1" = simctl ] && [ "$3" = unit-test ] || exit 99
    case "$2" in
        launch)
            echo "$*" >> launched
            if [ "$mode" = wrong_bundle ]; then
                echo "org.example.other: $launch"
            elif [ -f stopped ]; then
                if [ "$mode" = launch_error ]; then return 2; fi
                echo "org.dx340.remote.ios: 5312"
            else
                echo "org.dx340.remote.ios: $launch"
            fi ;;
        io)
            if [ "$mode" = capture_error ]; then return 2; fi
            echo picture >> frames
            wc -l < frames > "$5" ;;
        spawn)
            if [ -f stopped ]; then
                if [ "$mode" = died ]; then return 0; fi
                echo '5312 0 UIKitApplication:org.dx340.remote.ios[12][rb-legacy]'
            else
                echo "$listed 0 UIKitApplication:org.dx340.remote.ios[12][rb-legacy]"
            fi ;;
        terminate)
            [ "$4" = org.dx340.remote.ios ] || exit 99
            echo stopped >> stopped ;;
        *) exit 99 ;;
    esac
}
"""
        matcher = r"""#!/bin/sh
echo "$2" >> checked
n=$(wc -l < frames)
case "$mode" in
    ready) exit 0 ;;
    wrong) if [ "$n" -eq 3 ]; then exit 1; fi ;;
    faded) if [ "$n" -eq 2 ]; then exit 0; fi ;;
    last_only) if [ "$n" -eq 15 ]; then exit 0; fi ;;
    blank|capture_error) ;;
    *) if [ -f stopped ]; then exit 0; fi ;;
esac
exit 3
"""
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            (root / 'work').mkdir()
            (root / 'artifacts').mkdir()
            check = root / 'work/check-flutter-capture'
            check.write_bytes(matcher.encode())
            check.chmod(0o755)
            head = 'DX340' if tab == 'player' else tab
            if conditional:
                driver = 'if ! capture DX340 artifacts/flutter-restored-player-light.png; then exit 1; fi'
            else:
                driver = 'capture_ordinary_tab "$tab"'
            run = subprocess.run(
                ['sh', '-c', harness + functions +
                 '\nexport mode="$1" tab="$2" listed="$3" launch="$4"\n' + driver + '\n',
                 'simulation', mode, tab, listed, launch],
                cwd=folder, text=True, capture_output=True, timeout=25)

            def lines(name):
                p = root / name
                return p.read_text().splitlines() if p.exists() else []

            launches = lines('launched')
            self.assertEqual(launches, [f'simctl launch unit-test org.dx340.remote.ios --capture-tab={tab}'] * len(launches))
            self.assertEqual(len(lines('stopped')), max(0, len(launches) - 1))
            if len(launches) == 2:
                initial = root / 'artifacts/initial-flutter-player-light.png'
                self.assertEqual(initial.read_text().strip(), '6')
                self.assertIn('status-bar-only', (root / 'artifacts/flutter-capture-readiness.txt').read_text())
            else:
                self.assertFalse((root / 'artifacts/initial-flutter-player-light.png').exists())
            self.assertEqual(lines('checked'), [head] * len(lines('frames')))
            return run.returncode, len(launches), len(lines('frames'))

    def test_ready_needs_two_frames(self):
        self.assertEqual(self.simulate('ready'), (0, 1, 2))
        self.assertEqual(self.simulate('ready', tab='library'), (0, 1, 2))
        self.assertEqual(self.simulate('ready', conditional=True), (0, 0, 2))

    def test_six_status_frames_relaunch_same_player_once(self):
        self.assertEqual(self.simulate('transient'), (0, 2, 8))

    def test_blank_and_single_ready_frame_still_fail(self):
        self.assertEqual(self.simulate('blank'), (1, 2, 15))
        self.assertEqual(self.simulate('last_only'), (1, 2, 16))

    def test_partial_ui_or_faded_frame_cannot_qualify(self):
        self.assertEqual(self.simulate('wrong'), (1, 1, 15))
        self.assertEqual(self.simulate('faded'), (1, 1, 16))

    def test_replaced_or_missing_original_cannot_relaunch(self):
        for pid in ('5111', '-', ''):
            with self.subTest(pid=pid):
                self.assertEqual(self.simulate('transient', listed=pid), (1, 1, 6))
        self.assertEqual(self.simulate('ready', listed='5211'), (1, 1, 2))

    def test_invalid_launch_or_lost_replacement_fails(self):
        self.assertEqual(self.simulate('transient', launch='bad'), (1, 1, 0))
        self.assertEqual(self.simulate('wrong_bundle'), (1, 1, 0))
        self.assertEqual(self.simulate('transient', launch='5312', listed='5312'), (1, 2, 6))
        self.assertEqual(self.simulate('launch_error'), (1, 2, 6))
        self.assertEqual(self.simulate('died'), (1, 2, 8))

    def test_other_tabs_and_restoration_cannot_relaunch(self):
        self.assertEqual(self.simulate('transient', tab='setup'), (1, 1, 15))
        self.assertEqual(self.simulate('transient', conditional=True), (1, 0, 15))

    def test_failed_screenshot_is_never_checked_in_conditional_restore(self):
        self.assertEqual(self.simulate('capture_error', conditional=True), (1, 0, 0))

    def test_switch_requires_two_matching_screens_and_one_process(self):
        script = Path(__file__).with_name('build-phone-ios.sh').read_text(encoding='utf-8')
        functions = script[script.index('capture() {'):script.index('xcrun simctl ui "$simulator" appearance light')]
        harness = r"""
set -eu
simulator=selected
sleep() { :; }
xcrun() {
    [ "$1 $2 $3" = 'simctl launch selected' ] || exit 99
    case "$4" in
        com.apple.Preferences)
            [ "$mode" != switch_error ] || return 2
            echo switched > away ;;
        org.dx340.remote.ios)
            if [ -f away ]; then
                [ "$#" = 4 ] || exit 99
                if [ "$mode" = new_pid ]; then echo "$4: 4621"; else echo "$4: 4521"; fi
            else
                [ "$5" = --capture-tab=lyrics-switch ] || exit 99
                echo "$4: 4521"
            fi ;;
        *) exit 99 ;;
    esac
}
"""
        probe = r"""
mode=$1
capture() {
    if [ -f away ]; then
        [ "$1" = lyrics-switch-back ] && [ "$mode" != wrong_song ]
    else
        [ "$1" = lyrics-switch-away ] && [ "$mode" != no_read ]
    fi
}
player_process_alive() {
    [ "$1" = 4521 ] && { [ ! -f away ] || [ "$mode" != died ]; }
}
check_lyric_switch
"""
        for mode in ['ready', 'no_read', 'wrong_song', 'died', 'new_pid', 'switch_error']:
            with self.subTest(mode=mode), tempfile.TemporaryDirectory() as folder:
                artifacts = Path(folder) / 'artifacts'
                artifacts.mkdir()
                run = subprocess.run(['sh', '-c', harness + functions + probe, 'simulator', mode],
                                     cwd=folder, text=True, capture_output=True, timeout=15)
                receipt = artifacts / 'flutter-lyric-switch.json'
                self.assertEqual(run.returncode, 0 if mode == 'ready' else 1, run.stderr)
                self.assertEqual(receipt.is_file(), mode == 'ready')
                if mode == 'ready':
                    self.assertEqual(json.loads(receipt.read_text()), {
                        'sameProcess': True, 'pausedThenResumed': True, 'recordingChanged': True,
                        'source': 'synthetic', 'bluetooth': 'not tested', 'physical': 'not tested'})
