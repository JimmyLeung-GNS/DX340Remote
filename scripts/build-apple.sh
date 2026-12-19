#!/bin/sh
set -eu
if [ "$(uname -s)" != Darwin ]; then
    printf '%s\n' 'iOS verification requires macOS with Xcode. No iOS build was performed.' >&2
    exit 2
fi
simulator=${1:-}
if [ "$#" -gt 1 ]; then
    printf '%s\n' 'Usage: sh scripts/build-apple.sh [iPhone-simulator-UDID]' >&2
    exit 2
fi
repo=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$repo"
mkdir -p artifacts
mkdir -p work
swiftc scripts/check-apple-capture.swift -o work/check-apple-capture
work/check-apple-capture --self-test > artifacts/apple-capture-matcher-tests.txt
# Keep the original PID so a crash or a replacement process cannot be
# mistaken for a simulator stuck on the blank launch frame.
launch_remote() {
    launch_result=$(xcrun simctl launch "$simulator" org.dx340.remote.ios "$@")
    printf '%s\n' "$launch_result" >> artifacts/apple-simulator-launch.txt
    launch_pid=${launch_result##*: }
    sleep 2
}
capture() {
    capture_path=$1
    capture_heading=$2
    shift 2
    launch_remote "$@"
    status_only=1
    capture_attempt=0
    while [ "$capture_attempt" -lt 12 ]; do
        xcrun simctl io "$simulator" screenshot "$capture_path"
        if work/check-apple-capture "$capture_path" "$capture_heading" >> artifacts/apple-capture-readiness.txt 2>&1; then
            return 0
        elif [ "$?" -ne 3 ]; then
            status_only=0
        fi
        capture_attempt=$((capture_attempt + 1))
        # Only retry the exact requested tab after six status-bar-only
        # frames. Keep the same total attempt limit and all readiness checks.
        if [ "$capture_attempt" -eq 6 ] && [ "$status_only" -eq 1 ]; then
            case "$launch_pid" in ''|*[!0-9]*) return 1 ;; esac
            xcrun simctl spawn "$simulator" launchctl list |
                awk -v pid="$launch_pid" '$1 == pid && $3 ~ /^UIKitApplication:org[.]dx340[.]remote[.]ios\[/ { found = 1 } END { exit !found }' ||
                { printf '%s\n' 'The launched Remote process is missing.' >&2; return 1; }
            printf 'Retrying status-bar-only launch for %s\n' "$capture_path" >> artifacts/apple-capture-readiness.txt
            cp "$capture_path" "artifacts/initial-${capture_path##*/}"
            xcrun simctl terminate "$simulator" org.dx340.remote.ios
            launch_remote "$@"
        else
            sleep 1
        fi
    done
    printf '%s\n' "Native screen did not become ready for capture: $capture_heading" >&2
    return 1
}
xcodebuild -version > artifacts/xcode-version.txt
sw_vers > artifacts/macos-version.txt
swift test --package-path apple --scratch-path artifacts/swift-build > artifacts/swift-tests.txt 2>&1
destination='generic/platform=iOS Simulator'
if [ -n "$simulator" ]; then destination="platform=iOS Simulator,id=$simulator"; fi
xcodebuild -project apple/DXRemote.xcodeproj -scheme DXRemote -destination "$destination" -derivedDataPath artifacts/apple-simulator CODE_SIGNING_ALLOWED=NO build > artifacts/apple-build.txt 2>&1
if [ -n "$simulator" ]; then
    # boot fails if already booted; bootstatus below is the authority.
    xcrun simctl boot "$simulator" 2>/dev/null || true
    xcrun simctl bootstatus "$simulator" -b > artifacts/apple-simulator-boot.txt 2>&1
    xcrun simctl ui "$simulator" appearance light
    xcrun simctl ui "$simulator" content_size large
    xcrun simctl install "$simulator" artifacts/apple-simulator/Build/Products/Debug-iphonesimulator/DXRemote.app
    : > artifacts/apple-simulator-launch.txt
    capture artifacts/apple-simulator-launch.png DX340
    xcrun simctl spawn "$simulator" launchctl list |
        grep -F 'org.dx340.remote.ios' > artifacts/apple-simulator-processes.txt
    for tab in library queue setup; do
        xcrun simctl terminate "$simulator" org.dx340.remote.ios
        capture "artifacts/apple-$tab-light.png" "$tab" "--capture-tab=$tab"
    done
    xcrun simctl terminate "$simulator" org.dx340.remote.ios
    xcrun simctl ui "$simulator" appearance dark
    capture artifacts/apple-player-dark.png DX340 --capture-tab=player
    xcrun simctl terminate "$simulator" org.dx340.remote.ios
    xcrun simctl ui "$simulator" content_size accessibility-extra-extra-extra-large
    capture artifacts/apple-player-large-dark.png DX340 --capture-tab=player
    xcrun simctl ui "$simulator" content_size large
    xcrun simctl ui "$simulator" appearance light
    printf '%s\n' 'Simulator launch command succeeded; inspect the screenshot and app. Physical iPhone and Bluetooth acceptance remain untested.'
else
    printf '%s\n' 'Simulator compilation completed. To install/launch, rerun with an available iPhone simulator UDID from: xcrun simctl list devices available'
fi
