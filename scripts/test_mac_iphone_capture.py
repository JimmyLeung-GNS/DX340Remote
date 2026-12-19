"""Test native capture retry rules without booting a simulator."""
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


@unittest.skipUnless(shutil.which('sh'), 'requires POSIX sh')
class NativeCaptureTests(unittest.TestCase):
    def simulate(self, mode, pid='4521'):
        script = Path(__file__).with_name('build-apple.sh').read_text(encoding='utf-8')
        functions = script[script.index('launch_remote()'):script.index('xcodebuild -version')]
        harness = r"""
set -eu
simulator=unit-test
sleep() { :; }
xcrun() {
    [ "$1" = simctl ] && [ "$3" = unit-test ] || exit 99
    case "$2" in
        launch) printf '%s\n' "$*" >> launch-log; echo "org.dx340.remote.ios: 4521" ;;
        io) echo image > "$5" ;;
        spawn) echo "$pid 0 UIKitApplication:org.dx340.remote.ios[123][rb-legacy]" ;;
        terminate) echo "$*" >> terminate-log ;;
        *) exit 99 ;;
    esac
}
"""
        matcher = r"""#!/bin/sh
echo "$2" >> frames
attempt=$(wc -l < frames)
case "$mode" in
    ready) exit 0 ;;
    transient) if [ "$attempt" -ge 7 ]; then exit 0; fi ;;
    wrong) if [ "$attempt" -eq 3 ]; then exit 1; fi ;;
esac
exit 3
"""
        with tempfile.TemporaryDirectory() as folder:
            target = Path(folder)
            (target / 'work').mkdir()
            (target / 'artifacts').mkdir()
            match = target / 'work/check-apple-capture'
            match.write_bytes(matcher.encode())
            match.chmod(0o755)
            run = subprocess.run(
                ['sh', '-c', harness + functions +
                 'export mode="$1" pid="$2"\ncapture artifacts/setup.png setup --capture-tab=setup\n',
                 'test', mode, pid],
                cwd=folder, capture_output=True, text=True, timeout=20)
            launches = (target / 'launch-log').read_text().splitlines()
            self.assertEqual(launches, ['simctl launch unit-test org.dx340.remote.ios --capture-tab=setup'] * len(launches))
            frames = (target / 'frames').read_text().splitlines()
            self.assertEqual(set(frames), {'setup'})
            self.assertEqual((target / 'terminate-log').exists(), len(launches) == 2)
            self.assertEqual((target / 'artifacts/initial-setup.png').exists(), len(launches) == 2)
            return run.returncode, len(launches), len(frames)

    def test_ready_frame_needs_one_launch(self):
        self.assertEqual(self.simulate('ready'), (0, 1, 1))

    def test_six_status_bars_allow_one_identical_relaunch(self):
        self.assertEqual(self.simulate('transient'), (0, 2, 7))

    def test_persistent_blank_remains_a_failure(self):
        self.assertEqual(self.simulate('blank'), (1, 2, 12))

    def test_wrong_content_suppresses_relaunch(self):
        self.assertEqual(self.simulate('wrong'), (1, 1, 12))

    def test_replaced_or_missing_process_fails(self):
        for pid in ['5217', '-']:
            with self.subTest(pid=pid):
                self.assertEqual(self.simulate('transient', pid), (1, 1, 6))
