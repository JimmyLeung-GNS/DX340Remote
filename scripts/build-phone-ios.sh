#!/bin/sh
set -eu
if [ "$(uname -s)" != Darwin ]; then
    printf '%s\n' 'Flutter iOS verification requires macOS and Xcode.' >&2; exit 2
fi
repo=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
simulator=${1:?Pass an available iPhone simulator UDID}
cd "$repo"
check_lyrics_extension() {
    python3 - <<'PY'
import json, runpy
from pathlib import Path
mac = runpy.run_path('scripts/mac-iphone-tests.py')
extension = mac['verify_lyrics_plugin'](Path('phone/build/ios/iphonesimulator/Runner.app'))
assert extension['DTPlatformName'] == 'iphonesimulator'
assert extension['CFBundleIdentifier'] == mac['BUNDLE'] + '.LyricsLive'
print(json.dumps(extension))
PY
}
mkdir -p artifacts work
flutter --version > artifacts/flutter-bootstrap.txt 2>&1
flutter --version --machine > artifacts/flutter-ios-toolchain.json
python3 - <<'PY'
import json
assert json.load(open('artifacts/flutter-ios-toolchain.json'))['frameworkVersion'] == '3.41.4'
PY
xcodebuild -version > artifacts/flutter-xcode-version.txt
sw_vers > artifacts/flutter-macos-version.txt
cd phone
flutter pub get --enforce-lockfile
flutter analyze > ../artifacts/flutter-ios-analyze.txt 2>&1
flutter test --reporter expanded > ../artifacts/flutter-ios-tests.txt 2>&1
flutter build ios --simulator --debug --no-codesign --target lib/main.dart > ../artifacts/flutter-ios-build.txt 2>&1
cd "$repo"
check_lyrics_extension > artifacts/flutter-live-lyrics-extension.json
swiftc scripts/check-apple-capture.swift -o work/check-flutter-capture
work/check-flutter-capture --self-test > artifacts/flutter-capture-matcher-tests.txt
xcrun simctl boot "$simulator" 2>/dev/null || true
xcrun simctl bootstatus "$simulator" -b > artifacts/flutter-simulator-boot.txt 2>&1
xcrun simctl install "$simulator" phone/build/ios/iphonesimulator/Runner.app
capture() {
    heading=$1
    path=$2
    # Only the ordinary first launch opts in. A fixture may already have
    # changed local state, so never replay a fixture or the restore probe.
    original_pid=${3:-}
    status_only=1
    attempt=0
    while [ "$attempt" -lt 15 ]; do
        # This function is also used under "if !", where set -e is inactive.
        xcrun simctl io "$simulator" screenshot "$path" || return 1
        if work/check-flutter-capture "$path" "$heading" >> artifacts/flutter-capture-readiness.txt 2>&1; then
            status_only=0
            # Launch animation can still fade a readable first frame. Keep the
            # final image only after a second ready frame one second later.
            sleep 1
            xcrun simctl io "$simulator" screenshot "$path" || return 1
            if work/check-flutter-capture "$path" "$heading" >> artifacts/flutter-capture-readiness.txt 2>&1; then
                if [ -n "$original_pid" ]; then player_process_alive "$original_pid" || return 1; fi
                return 0
            fi
        elif [ "$?" -ne 3 ]; then
            status_only=0
        fi
        attempt=$((attempt + 1))
        if [ -n "$original_pid" ] && [ "$attempt" -eq 6 ] && [ "$status_only" -eq 1 ]; then
            # The simulator can show just the clock while the same Runner
            # is still alive. Keep the evidence and the original attempt cap.
            player_process_alive "$original_pid" || return 1
            cp "$path" "artifacts/initial-${path##*/}" || return 1
            printf 'Retrying status-bar-only launch for %s\n' "$path" >> artifacts/flutter-capture-readiness.txt
            xcrun simctl terminate "$simulator" org.dx340.remote.ios || return 1
            launch_ordinary_tab player || return 1
            [ "$launched_pid" != "$original_pid" ] || return 1
            original_pid=$launched_pid
        fi
        sleep 1
    done
    # Keep the last failed image. Limit diagnostics to the target app and
    # the capture itself. Do not publish unrelated simulator process details.
    {
        printf 'No two ready frames for %s (%s)\n' "$path" "$heading"
        xcrun simctl spawn "$simulator" launchctl list |
            grep -F 'org.dx340.remote.ios' || printf '%s\n' 'Target process not listed'
    } >> artifacts/flutter-capture-readiness.txt
    return 1
}
player_process_alive() {
    xcrun simctl spawn "$simulator" launchctl list |
        awk -v pid="$1" '$1 == pid && $3 ~ /^UIKitApplication:org[.]dx340[.]remote[.]ios\[/ { found = 1 } END { exit !found }' ||
        { printf '%s\n' 'The original simulator process is missing or changed.' >&2; return 1; }
}
launch_ordinary_tab() {
    launched=$(xcrun simctl launch "$simulator" org.dx340.remote.ios "--capture-tab=$1" 2>> artifacts/flutter-simulator-launch.txt) || return 1
    printf '%s\n' "$launched" >> artifacts/flutter-simulator-launch.txt
    case "$launched" in "org.dx340.remote.ios: "*) ;; *) return 1 ;; esac
    launched_pid=${launched#org.dx340.remote.ios: }
    case "$launched_pid" in ''|0|*[!0-9]*) return 1 ;; esac
}
capture_ordinary_tab() {
    launch_ordinary_tab "$1" || return 1
    if [ "$1" = player ]; then
        capture DX340 artifacts/flutter-player-light.png "$launched_pid"
    else
        capture "$1" "artifacts/flutter-$1-light.png"
    fi
}
check_lyric_switch() {
    # The simulated player has a pending local file read. Switch apps on
    # the selected simulator only. Never terminate or relaunch a failed read.
    launch_ordinary_tab lyrics-switch || return 1
    switch_pid=$launched_pid
    capture lyrics-switch-away artifacts/flutter-synthetic-lyrics-switch-away-light.png || return 1
    player_process_alive "$switch_pid" || return 1
    xcrun simctl launch "$simulator" com.apple.Preferences >> artifacts/flutter-simulator-launch.txt || return 1
    sleep 3
    player_process_alive "$switch_pid" || return 1
    # No launch arguments on return. A new process must not enter the fixture.
    resumed=$(xcrun simctl launch "$simulator" org.dx340.remote.ios) || return 1
    [ "$resumed" = "org.dx340.remote.ios: $switch_pid" ] || return 1
    capture lyrics-switch-back artifacts/flutter-synthetic-lyrics-switch-back-light.png || return 1
    player_process_alive "$switch_pid" || return 1
    printf '%s\n' '{"sameProcess":true,"pausedThenResumed":true,"recordingChanged":true,"source":"synthetic","bluetooth":"not tested","physical":"not tested"}' > artifacts/flutter-lyric-switch.json
}
xcrun simctl ui "$simulator" appearance light

xcrun simctl ui "$simulator" content_size large
for tab in player library queue setup; do
    xcrun simctl terminate "$simulator" org.dx340.remote.ios 2>/dev/null || true
    capture_ordinary_tab "$tab"
done
xcrun simctl terminate "$simulator" org.dx340.remote.ios
xcrun simctl ui "$simulator" appearance dark
xcrun simctl launch "$simulator" org.dx340.remote.ios --capture-tab=player >> artifacts/flutter-simulator-launch.txt 2>&1
capture DX340 artifacts/flutter-player-dark.png
xcrun simctl terminate "$simulator" org.dx340.remote.ios
xcrun simctl ui "$simulator" content_size accessibility-extra-extra-extra-large
xcrun simctl launch "$simulator" org.dx340.remote.ios --capture-tab=player >> artifacts/flutter-simulator-launch.txt 2>&1
capture DX340 artifacts/flutter-player-large-dark.png
xcrun simctl ui "$simulator" content_size large
xcrun simctl ui "$simulator" appearance light

# The fixture is a separate debug target. Always restore the ordinary target/app,
# including when capture verification fails, so Xcode never inherits a fake remote.
restore_ordinary_phone() {
    fixture_status=$?
    trap - EXIT
    cd "$repo/phone"
    if ! flutter build ios --simulator --debug --no-codesign --target lib/main.dart > ../artifacts/flutter-ios-restore-build.txt 2>&1; then exit 1; fi
    cd "$repo"
    if ! check_lyrics_extension > artifacts/flutter-restored-live-lyrics-extension.json; then exit 1; fi
    xcrun simctl terminate "$simulator" org.dx340.remote.ios 2>/dev/null || true
    if ! xcrun simctl install "$simulator" phone/build/ios/iphonesimulator/Runner.app; then exit 1; fi
    xcrun simctl ui "$simulator" content_size large
    xcrun simctl ui "$simulator" appearance light
    if ! xcrun simctl launch "$simulator" org.dx340.remote.ios --capture-tab=player >> artifacts/flutter-restored-launch.txt 2>&1; then exit 1; fi
    if [ "$fixture_status" -eq 0 ]; then
        if ! capture DX340 artifacts/flutter-restored-player-light.png; then exit 1; fi
    fi
    exit "$fixture_status"
}
trap restore_ordinary_phone EXIT
cd "$repo/phone"
flutter build ios --simulator --debug --no-codesign --target test_support/presentation_capture.dart > ../artifacts/flutter-ios-presentation-fixture-build.txt 2>&1
cd "$repo"
xcrun simctl terminate "$simulator" org.dx340.remote.ios 2>/dev/null || true
xcrun simctl install "$simulator" phone/build/ios/iphonesimulator/Runner.app
for mode in volume-high volume-low; do
    xcrun simctl terminate "$simulator" org.dx340.remote.ios 2>/dev/null || true
    xcrun simctl launch "$simulator" org.dx340.remote.ios "--capture-tab=$mode" >> artifacts/flutter-volume-fixture-launch.txt 2>&1
    capture 'Volume up' "artifacts/flutter-synthetic-$mode-light.png"
done
xcrun simctl terminate "$simulator" org.dx340.remote.ios
xcrun simctl ui "$simulator" appearance dark
xcrun simctl ui "$simulator" content_size accessibility-extra-extra-extra-large
xcrun simctl launch "$simulator" org.dx340.remote.ios --capture-tab=volume-high >> artifacts/flutter-volume-fixture-launch.txt 2>&1
capture 'Volume up' artifacts/flutter-synthetic-volume-large-dark.png

# Relaunch the same debug fixture binary. Each process accepts a single
# allowlisted presentation mode and has no BLE command path.
xcrun simctl terminate "$simulator" org.dx340.remote.ios
xcrun simctl ui "$simulator" content_size large
xcrun simctl ui "$simulator" appearance light
# Two separate processes. The second one must resolve the exact verified cover
# from iOS Caches without receiving a thumbnail, hash or playback command.
for mode in covers-seed covers-reopen; do
    xcrun simctl terminate "$simulator" org.dx340.remote.ios 2>/dev/null || true
    xcrun simctl launch "$simulator" org.dx340.remote.ios "--capture-tab=$mode" >> artifacts/flutter-browsing-fixture-launch.txt 2>&1
    capture Playlists "artifacts/flutter-synthetic-$mode-light.png"
done
# A real choice in the reader must survive a new process with different
# handles. No player or WCSession send is available to the capture bridge.
lyrics_run=$(uuidgen | tr '[:lower:]' '[:upper:]')
for mode in lyrics-save lyrics-reopen; do
    xcrun simctl terminate "$simulator" org.dx340.remote.ios
    xcrun simctl launch "$simulator" org.dx340.remote.ios "--capture-tab=$mode" "--lyric-capture-id=$lyrics_run" >> artifacts/flutter-browsing-fixture-launch.txt 2>&1
    capture "$mode" "artifacts/flutter-synthetic-$mode-light.png"
    container=$(xcrun simctl get_app_container "$simulator" org.dx340.remote.ios data)
    python3 scripts/check-lyric-restart.py "$container/Library/Application Support/dx340-lyrics-$lyrics_run" "$mode"
done
xcrun simctl terminate "$simulator" org.dx340.remote.ios
check_lyric_switch
# Isolated track fixtures have no real query, remote or Bluetooth actions.
for mode in songs-result songs-empty playlist-actions player-detail volume-player lyrics-reader lyrics-change music-partial music-waiting music-return apple-return; do
    xcrun simctl terminate "$simulator" org.dx340.remote.ios 2>/dev/null || true
    xcrun simctl launch "$simulator" org.dx340.remote.ios "--capture-tab=$mode" >> artifacts/flutter-browsing-fixture-launch.txt 2>&1
    capture "$mode" "artifacts/flutter-synthetic-$mode-light.png"
done
for destination in library queue; do
    xcrun simctl terminate "$simulator" org.dx340.remote.ios 2>/dev/null || true
    xcrun simctl launch "$simulator" org.dx340.remote.ios "--capture-tab=browsing-$destination" >> artifacts/flutter-browsing-fixture-launch.txt 2>&1
    if [ "$destination" = library ]; then heading=Library; else heading=Queue; fi
    capture "$heading" "artifacts/flutter-synthetic-browsing-$destination-light.png"
done
xcrun simctl terminate "$simulator" org.dx340.remote.ios
xcrun simctl ui "$simulator" appearance dark
xcrun simctl ui "$simulator" content_size accessibility-extra-extra-extra-large
xcrun simctl launch "$simulator" org.dx340.remote.ios --capture-tab=browsing-library >> artifacts/flutter-browsing-fixture-launch.txt 2>&1
capture Library artifacts/flutter-synthetic-browsing-large-dark.png

# Expired assisted page keeps its rows in place while recovery is independently scrollable.
xcrun simctl terminate "$simulator" org.dx340.remote.ios
xcrun simctl launch "$simulator" org.dx340.remote.ios --capture-tab=browsing-expired >> artifacts/flutter-browsing-fixture-launch.txt 2>&1
capture Library artifacts/flutter-synthetic-browsing-expired-large-dark.png
xcrun simctl terminate "$simulator" org.dx340.remote.ios
xcrun simctl ui "$simulator" content_size large
xcrun simctl ui "$simulator" appearance light
xcrun simctl launch "$simulator" org.dx340.remote.ios --capture-tab=browsing-expired >> artifacts/flutter-browsing-fixture-launch.txt 2>&1
capture Library artifacts/flutter-synthetic-browsing-expired-light.png

# Explicit ownership action, pending and control-loss presentation. The native
# proposal/lease is tested separately; these labeled fixtures have no BLE path.
xcrun simctl terminate "$simulator" org.dx340.remote.ios
xcrun simctl ui "$simulator" content_size large
xcrun simctl ui "$simulator" appearance light
for mode in ready pending lost; do
    xcrun simctl terminate "$simulator" org.dx340.remote.ios 2>/dev/null || true
    xcrun simctl launch "$simulator" org.dx340.remote.ios "--capture-tab=handoff-$mode" >> artifacts/flutter-handoff-fixture-launch.txt 2>&1
    capture Setup "artifacts/flutter-synthetic-handoff-$mode-light.png"
done
xcrun simctl terminate "$simulator" org.dx340.remote.ios
xcrun simctl ui "$simulator" appearance dark
xcrun simctl launch "$simulator" org.dx340.remote.ios --capture-tab=handoff-ready >> artifacts/flutter-handoff-fixture-launch.txt 2>&1
capture Setup artifacts/flutter-synthetic-handoff-ready-dark.png
xcrun simctl terminate "$simulator" org.dx340.remote.ios
xcrun simctl ui "$simulator" content_size accessibility-extra-extra-extra-large
xcrun simctl launch "$simulator" org.dx340.remote.ios --capture-tab=handoff-ready >> artifacts/flutter-handoff-fixture-launch.txt 2>&1
capture Setup artifacts/flutter-synthetic-handoff-large-dark.png

# Guided setup states are synthetic UI only. The EXIT trap restores the ordinary
# native bridge target even if this capture stage fails.
xcrun simctl terminate "$simulator" org.dx340.remote.ios
xcrun simctl ui "$simulator" content_size large
xcrun simctl ui "$simulator" appearance light
for mode in idle approval choosing connected; do
    xcrun simctl terminate "$simulator" org.dx340.remote.ios 2>/dev/null || true
    xcrun simctl launch "$simulator" org.dx340.remote.ios "--capture-tab=setup-$mode" >> artifacts/flutter-setup-fixture-launch.txt 2>&1
    capture Setup "artifacts/flutter-synthetic-setup-$mode-light.png"
done
xcrun simctl terminate "$simulator" org.dx340.remote.ios
xcrun simctl ui "$simulator" appearance dark
xcrun simctl ui "$simulator" content_size accessibility-extra-extra-extra-large
xcrun simctl launch "$simulator" org.dx340.remote.ios --capture-tab=setup-approval >> artifacts/flutter-setup-fixture-launch.txt 2>&1
capture Setup artifacts/flutter-synthetic-setup-approval-large-dark.png

# Real native export SDK probe, separate from UI/source fixtures. The existing
# EXIT trap restores ordinary main.dart even if this probe fails. No BLE/audio.
cd "$repo/phone"
flutter build ios --simulator --debug --no-codesign --target test_support/report_export_probe.dart > ../artifacts/flutter-ios-report-probe-build.txt 2>&1
cd "$repo"
xcrun simctl terminate "$simulator" org.dx340.remote.ios 2>/dev/null || true
xcrun simctl install "$simulator" phone/build/ios/iphonesimulator/Runner.app
xcrun simctl ui "$simulator" content_size large
xcrun simctl ui "$simulator" appearance light
probe_token="report-$(uuidgen)"
xcrun simctl launch "$simulator" org.dx340.remote.ios "--capture-tab=$probe_token" > artifacts/flutter-report-probe-launch.txt 2>&1
probe_container=$(xcrun simctl get_app_container "$simulator" org.dx340.remote.ios data)
python3 - "$probe_container" "$probe_token" <<'PYPROBE'
import json, pathlib, sys, time
container, token = pathlib.Path(sys.argv[1]), sys.argv[2]
marker = container / 'tmp' / ('dx340-' + token + '.json')
for _ in range(60):
    if marker.is_file():
        try:
            value = json.loads(marker.read_text())
            break
        except json.JSONDecodeError:
            pass
    time.sleep(.5)
else:
    raise SystemExit('Native export probe did not complete; ordinary-app restoration still runs')
assert value['token'] == token and value['status'] == 'presented', value
live = value['liveLyrics']
pathlib.Path('artifacts/flutter-live-lyrics-probe.json').write_text(json.dumps(live))
assert live['status'] in ('passed', 'disabled'), live
print('Simulator ActivityKit result:', live)
reports = []
for path in (container / 'tmp' / 'dx340-connection-reports').glob('connection-*.json'):
    report = json.loads(path.read_text())
    if report.get('modelInstanceId') == value['modelInstanceId']:
        reports.append((path, report))
assert len(reports) == 1, 'Expected exactly the current native model export'
path, report = reports[0]
assert report['formatVersion'] == 1 and report['platform'] == 'ios'
assert report['authorized'] is False and report['requests'] == [], 'Probe must not create BLE/timing evidence'
assert set(report) == {'formatVersion','clock','capacity','evictedRequests','evictedConnections','requests','connections','platform','authorized','modelInstanceId','connectionPhase','timingScope','privacy','app','os'}
assert all(set(row) == {'atMs','phase'} for row in report['connections'])
pathlib.Path('artifacts/flutter-native-report-export.json').write_bytes(path.read_bytes())
pathlib.Path('artifacts/flutter-report-probe-result.json').write_text(json.dumps(value, indent=2))
PYPROBE
xcrun simctl io "$simulator" screenshot artifacts/flutter-native-report-share-sheet.png >/dev/null
