#!/usr/bin/env python3
"""Check saved Android Remote returns. Only the phone receives navigation commands."""
import argparse
from datetime import datetime, timezone
import json
from pathlib import Path
import re
import statistics
import subprocess
import sys
import time
import xml.etree.ElementTree as ET

REMOTE = 'org.dx340.remote.controller'
COMPANION = 'org.dx340.remote.host'
LAUNCHER = REMOTE + '/org.dx340.remote.dx340_phone.MainActivity'
APPS = {'mango': 'com.ibasso.music', 'apple': 'com.apple.android.music'}
SOURCES = tuple(APPS.values())
PAUSED = {APPS['mango']: 'Mango Player · Paused', APPS['apple']: 'Apple Music · Paused'}
ROOT = Path(__file__).resolve().parents[1] / 'artifacts' / 'saved-player-return'
# Keep the original observer limit for ordinary cold launches. A real, foreground
# VISIBLE_WAIT can outlive it. The extension never changes the ten-second target.
COLD_SECONDS = 125
EXTRA_SECONDS = 180
COLD_RECOVERY = ('FIND_SAVED', 'FINAL', 'WAIT', 'LAST_DIRECT', 'VISIBLE_WAIT')


class CheckFailed(RuntimeError):
    pass


def require(ok, reason):
    if not ok:
        raise CheckFailed(reason)


def source_positions(text, expected=SOURCES):
    """Keep sessions separate. Never use metadata, filenames or the next app's state."""
    packages = re.split(r'(?m)^\s*package=(\S*)\s*$', text)
    positions = {}
    for package, body in zip(packages[1::2], packages[2::2]):
        if package not in SOURCES:
            continue
        # Count every state line before interpreting it. Newer Android versions
        # include a state name. Reject an inconsistent name/code or second state.
        states = re.findall(r'(?m)^[ \t]*state=([^\r\n]*)', body)
        require(package not in positions and len(states) == 1, 'Ambiguous source session')
        paused = re.match(r'PlaybackState \{state=(?:2|PAUSED\(2\)), position=([0-9]{1,19}),', states[0])
        require(paused and int(paused[1]) < 1 << 63, 'Sources must stay paused with known positions')
        positions[package] = int(paused[1])
    require(positions and set(positions) == set(expected), 'Missing or unexpected Apple Music or Mango session')
    return positions


def audio_output(text):
    music = re.split(r'(?m)^- STREAM_MUSIC:.*$', text)
    require(len(music) == 2, 'Missing or ambiguous music stream')
    body = re.split(r'(?m)^- STREAM_', music[1])[0]
    levels = re.findall(r'(?m)^\s*streamVolume:(\d+)\s*$', body)
    routes = re.findall(r'(?m)^[ \t]*Devices:[ \t]*(\S[^\r\n]*)\r?$', body)
    require(len(levels) == len(routes) == 1, 'Missing or ambiguous output')
    return int(levels[0]), routes[0].strip()


def controls(xml, expected=SOURCES):
    """Describe only the live controls visible on the phone's Player tab."""
    start, end = xml.find('<hierarchy'), xml.rfind('</hierarchy>')
    if start < 0 or end <= start:
        return False
    try:
        nodes = ET.fromstring(xml[start:end + len('</hierarchy>')])
    except ET.ParseError:
        return False
    remote = [n for n in nodes.iter('node') if n.get('package') == REMOTE]
    enabled = [n for n in remote if n.get('enabled') == 'true']
    actions = [n.get('content-desc', '') for n in enabled if n.get('clickable') == 'true']
    if actions.count('Play') != 1 or {'Pause', 'Cancel connection'} & set(actions):
        return False
    # On older builds long titles could put Refresh below the fold.
    # Never scroll, refresh or accept the mini-player on another tab.
    player = 'Player\nTab 1 of 4'
    selected = [n.get('content-desc') for n in remote if n.get('selected') == 'true'
                and re.search(r'\nTab \d+ of \d+$', n.get('content-desc', ''))]
    if selected and selected != [player]:
        return False
    paused = [n.get('content-desc') for n in enabled if n.get('clickable') == 'false' and
              n.get('content-desc') in PAUSED.values()]
    if len(expected) == 1 and (selected != [player] or paused != [PAUSED[expected[0]]]):
        return False
    if 'Refresh player' in actions:
        return 'play_and_refresh'
    if selected != [player] or any(n.get('content-desc') == 'Refresh player' for n in remote):
        return False
    buttons = [n.get('content-desc') for n in enabled if n.get('class') == 'android.widget.Button'
               and n.get('clickable') == 'true']
    if len(paused) == 1 and all(buttons.count(label) == 1 for label in (player, 'Previous', 'Play', 'Next')):
        return 'paused_transport'
    return False


def cellular_off(phone):
    """Check the global preference and any numeric per-subscription overrides.

    Omit subscription and carrier information. An absent SIM or an unreadable
    preference is never evidence of an explicit off setting.
    """
    mobile = phone.shell('settings', 'get', 'global', 'mobile_data')
    lines = phone.shell('settings', 'list', 'global', '|', 'grep', '-E',
                        "'^mobile_data[0-9]*='", '||', 'true').splitlines()
    preferences = {}
    for line in lines:
        match = re.fullmatch(r'(mobile_data[0-9]*)=([01])', line.strip())
        if not match or match[1] in preferences:
            return None
        preferences[match[1]] = match[2]
    if mobile not in ('0', '1') or preferences.get('mobile_data') != mobile:
        return None
    return all(v == '0' for v in preferences.values())


def check_network(phone, player, mode, result):
    """Record point-in-time observations only. Never change any radio."""
    require(mode in ('no-route', 'cellular-off'), 'Unsupported offline check')
    result['verified'] = False
    for key, device in (('phone', phone), ('player', player)):
        wifi = device.shell('settings', 'get', 'global', 'wifi_on')
        bluetooth = device.shell('settings', 'get', 'global', 'bluetooth_on')
        dump = device.shell('dumpsys', 'connectivity', '|', 'grep', "'Active default network:'", '||', 'true')
        default = re.findall(r'(?m)^[ \t]*Active default network:[ \t]*([^\r\n]*)', dump)
        result[key] = dict(wifiOff=wifi == '0', bluetoothOn=bluetooth == '1',
                           noDefault=len(default) == 1 and default[0].strip() == 'none',
                           noReverse=not device.has_reverse())
    valid = all(all(result[key].values()) for key in ('phone', 'player'))
    result['phone']['cellularOff'] = cellular_off(phone)
    require(valid, 'Need Wi-Fi off, Bluetooth on, no default route and no ADB reverse on both devices')
    require(mode != 'cellular-off' or result['phone']['cellularOff'] is True,
            'Strict check requires explicit cellular data off on the phone')
    result['verified'] = True


def events(text, tag, pid, since=None):
    """Use only the current process and this device's clock. Never persist raw log payloads."""
    pattern = (rf'(?m)^[ \t]*(\d+\.\d+)[ \t]+{re.escape(pid)}[ \t]+\d+[ \t]+I[ \t]+'
               rf'{re.escape(tag)}[ \t]*:[ \t]+([A-Z_]+):([^\r\n]*)')
    result = []
    for stamp, key, body in re.findall(pattern, text):
        if since is not None and float(stamp) < float(since):
            continue
        arg = re.match(r'([A-Z_][A-Z0-9_]*)(?=[:\s]|$)', body)
        if key == 'ADVERTISING' and body.strip() == 'controller disconnected, playback unchanged':
            result.append((key, 'DISCONNECTED'))
        else:
            result.append((key, arg[1] if arg else ''))
    return result


def recovery_steps(events):
    steps = tuple(value for key, value in events if key == 'LINK_RECOVERY')
    require(steps == COLD_RECOVERY[:len(steps)], 'Unexpected saved launch recovery sequence')
    return steps


def observe_authorization(phone, player, phone_pid, host_pid, ptime, htime, started, trial):
    """Allow one late return only while the original phone attempt is still visible."""
    deadline = started + COLD_SECONDS
    while ('CONTROLLER_CONNECTED', '') not in player.events(htime, host_pid):
        if time.monotonic() >= deadline:
            break
        time.sleep(.25)
    else:
        return

    # Do not relaunch or retry. Observe the same app while it waits for this player.
    require(recovery_steps(phone.events(ptime, phone_pid)) == COLD_RECOVERY,
            'No new player authorization')
    deadline += EXTRA_SECONDS
    while time.monotonic() < deadline:
        require(phone.pid() == phone_pid and phone.activity() and phone.service(),
                'Remote ended the extra wait')
        trial['extendedObservation'] = True
        if ('CONTROLLER_CONNECTED', '') in player.events(htime, host_pid):
            return
        time.sleep(.25)
    raise CheckFailed('No new player authorization after the extra wait')


def verify_exchange(cold, phone, player, *, extended=False):
    """Require an attributable exchange, with no skipped, repeated or extra writes."""
    writes = [arg for key, arg in phone if key == 'WRITE_SUBMITTED']
    expected = ['HELLO', 'AUTHORIZE'] if cold else ['GET_STATE']
    require(writes == expected, 'Unexpected, missing or repeated phone write')
    sequence = ['CONNECTED', 'ENCRYPTED_SUBSCRIPTION', 'CONTROLLER_CONNECTED']
    markers = [key for key, _ in player if key in sequence or key == 'ADVERTISING']
    require(markers == (sequence if cold else []),
            'Missing or unexpected player authorization')
    retries = len(recovery_steps(phone))
    # A new recovery after the handshake starts is a second attempt, even if
    # the app has not issued a second HELLO by the last observation.
    first_write = phone.index(('WRITE_SUBMITTED', expected[0]))
    require(not any(key == 'LINK_RECOVERY' for key, _ in phone[first_write:]),
            'Another recovery during or after the exchange')
    require(not extended or (cold and retries == len(COLD_RECOVERY)),
            'Incomplete late return history')
    retirements = sum(key == 'GATT_RETIRED' for key, _ in phone)
    require(not retirements or retries, 'Unattributed Bluetooth retirement')
    require(cold or retries == 0, 'Unexpected recovery on warm return')
    return dict(writes=writes, recoverySteps=retries, firstAttempt=retries == 0)


def summarize(trials):
    result = {}
    for mode in ('cold', 'warm'):
        attempts = [r for r in trials if r['mode'] == mode]
        rows = [r for r in attempts if r.get('verified')]
        times = [r['eventMs'] for r in rows]
        result[mode] = dict(attempted=len(attempts), verified=len(rows),
                            firstAttempt=sum(r['firstAttempt'] for r in rows),
                            medianMs=statistics.median(times) if times else None,
                            maximumMs=max(times, default=None))
        if mode == 'cold':
            result[mode]['recovered'] = sum(not r['firstAttempt'] for r in rows)
            result[mode]['withinTenSeconds'] = sum(t <= 10_000 for t in times)
    return result


def wait_for(fn, seconds, message):
    deadline = time.monotonic() + seconds
    while time.monotonic() < deadline:
        checked = fn()
        if checked:
            return checked
        time.sleep(.25)
    raise CheckFailed(message)


class Device:
    def __init__(self, adb, serial, phone):
        self.command = [adb, '-s', serial]
        self.package = REMOTE if phone else COMPANION
        self.component = self.package + ('/.RemoteService' if phone else '/.HostService')
        self.tag = 'DX340RemoteClient' if phone else 'DX340Remote'
        self.fg = '341' if phone else '340'
        self.single = None
        self.source_user = None

    def shell(self, *args, raw=False):
        mode = 'exec-out' if raw else 'shell'
        proc = subprocess.run(self.command + [mode, *args], capture_output=True, timeout=25)
        require(proc.returncode == 0, 'ADB command failed')
        return proc.stdout.decode('utf8', 'replace').strip()

    def pid(self):
        value = self.shell('pidof', self.package, '||', 'true')
        require(not value or value.isdigit(), 'Ambiguous or invalid package process')
        return value

    def has_reverse(self):
        proc = subprocess.run(self.command + ['reverse', '--list'], capture_output=True, timeout=15)
        require(proc.returncode == 0, 'Cannot check ADB reverse')
        return bool(proc.stdout.strip())

    def build(self):
        path = self.shell('pm', 'path', self.package).removeprefix('package:')
        require(re.fullmatch(r'/data/app/[-_A-Za-z0-9./~=+]+/base\.apk', path), 'Expected a single APK')
        digest = self.shell('sha256sum', path).split()
        require(digest and re.fullmatch('[a-f0-9]{64}', digest[0]), 'APK identity unavailable')
        return digest[0]

    def service(self):
        state = self.shell('dumpsys', 'activity', 'services', self.component)
        return self.component in state and ('isForeground=true foregroundId=' + self.fg + ' ') in state

    def activity(self):
        raw = self.shell('dumpsys', 'activity', 'activities')
        require('ACTIVITIES' in raw and re.search(r'Hist\s+#', raw), 'Activity inventory unavailable')
        if self.package == COMPANION:
            return any(self.package + '/' in line and re.search('ResumedActivity|Hist\\s+#', line)
                       for line in raw.splitlines())
        top = re.findall(r'(?m)^\s*topResumedActivity=.*? u\d+ ([^/ ]+)/', raw)
        require(len(top) == 1, 'Ambiguous foreground activity')
        return top[0] == self.package

    def stamp(self):
        value = self.shell('date', '+%s.%3N')
        require(re.fullmatch(r'\d+\.\d{3}', value), 'Device timestamps unavailable')
        return value

    def events(self, stamp, pid):
        text = self.shell('logcat', '-d', '-v', 'epoch', '-T', stamp, '-s', self.tag + ':I', "'*:S'")
        return events(text, self.tag, pid, stamp)

    def check_sources(self, name):
        """Only accept a single source when the other supported app is unavailable."""
        require(name in APPS and self.package == COMPANION, 'Unknown player source')
        user = self.shell('am', 'get-current-user')
        require(re.fullmatch('[0-9]{1,9}', user), 'Active Android user unreadable')
        enabled = []
        for package in SOURCES:
            reply = self.shell('pm', 'list', 'packages', '-e', '--user', user, package)
            found = set()
            for line in reply.splitlines():
                match = re.fullmatch(r'package:([\w.]+)', line.strip())
                require(match and package in match[1] and match[1] not in found,
                        'Enabled source inventory is ambiguous')
                found.add(match[1])
            if package in found:
                enabled.append(package)
        require(self.shell('am', 'get-current-user') == user, 'Active Android user changed')
        require(enabled == [APPS[name]], 'Expected exactly one enabled supported source matching --single-source')
        return tuple(enabled), user

    def media(self):
        expected = SOURCES
        if self.single:
            expected, user = self.check_sources(self.single)
            require(self.source_user in (None, user), 'Active Android user changed')
            self.source_user = user
        return (source_positions(self.shell('dumpsys', 'media_session'), expected),
                audio_output(self.shell('dumpsys', 'audio')))

    def screen(self):
        states = re.findall(r'(?m)^\s*mScreenState=([A-Z_]+)\s*$', self.shell('dumpsys', 'display'))
        return states[0] if len(states) == 1 and states[0] in ('ON', 'OFF') else 'unknown'

    def check_phone(self):
        require(self.package == REMOTE and self.activity(), 'Open the approved Remote on Player')
        require('showing=false' in self.shell('dumpsys', 'window', 'policy'), 'Phone unavailable or locked')
        # UI Automator can interrupt accessibility services. Never use it on the player.
        require(self.shell('settings', 'get', 'secure', 'accessibility_enabled') == '0',
                'Skip UI automation while an accessibility service is active on the phone')
        expected = (APPS[self.single],) if self.single else SOURCES
        return controls(self.shell('uiautomator', 'dump', '/dev/tty', raw=True), expected)


def idle_server(text):
    """The DX340 test requires Companion to be the only registered GATT server."""
    sections = text.split('GATT Server Map')
    if len(sections) != 2 or 'GATT Handle Map' not in sections[1]:
        return False
    servers = sections[1].split('GATT Handle Map', 1)[0]
    return (re.findall(r'\bEntries:\s*(\d+)', servers) == ['1']
            and re.findall(r'\bConnections:\s*(\d+)', servers) == ['0']
            and len(re.findall(rf'(?<![\w.]){re.escape(COMPANION)} \(Registered\)', servers)) == 1)


def observe_idle(phone, player, host_pid, baseline, seconds, report, save):
    """No input during the interval. Measure from the first complete observation."""
    idle = report['idle'] = dict(requestedSeconds=seconds, samples=[], completed=False)
    first = previous = None
    while True:
        require(not phone.pid() and not phone.service(), 'Remote restarted during the idle interval')
        require(player.pid() == host_pid and player.service() and not player.activity(),
                'Companion process, foreground service or window changed while idle')
        require(idle_server(player.shell('dumpsys', 'bluetooth_manager')),
                'Expected one registered Companion GATT server with no clients while idle')
        require(player.media() == baseline, 'Media or output changed while idle')
        display = player.screen()
        now = time.monotonic()
        if first is None:
            first = now
        elapsed = now - first
        idle['samples'].append(dict(elapsedMs=round(1000 * elapsed), display=display))
        require(previous is None or now - previous <= 45, 'Idle sample gap exceeded 45 seconds')
        previous = now
        idle['completed'] = elapsed >= seconds
        save()
        if idle['completed']:
            return
        # The initial collection and the authorization delay are outside the hold.
        time.sleep(min(30, seconds - elapsed))


def run(phone, player, count, report, save, idle_seconds=0, offline=None, single=None):
    require(single is None or single in APPS, 'Unknown single source')
    require(offline in (None, 'no-route', 'cellular-off'), 'Unsupported offline check')
    require(0 <= idle_seconds <= 3600 and (not idle_seconds or count == 1),
            'Use one round for an idle interval of up to 3600 seconds')
    boots = {device.shell('cat', '/proc/sys/kernel/random/boot_id') for device in (phone, player)}
    require(len(boots) == 2 and all(re.fullmatch(r'[a-f0-9-]{36}', x) for x in boots),
            'Two separate devices required')
    require(int(phone.shell('getprop', 'ro.build.version.sdk')) >= 33, 'Android 13+ phone required')
    if offline:
        report['offlineCheck'] = offline
        check_network(phone, player, offline, report.setdefault('networkBefore', {}))
    report['phoneApk'] = phone.build()
    report['playerApk'] = player.build()
    player.single = phone.single = single
    player.source_user = None
    if single:
        report['singleSource'] = single
        _, player.source_user = player.check_sources(single)
    host_pid = player.pid()
    require(host_pid and player.service() and not player.activity(), 'Close Companion and leave control running')
    require(phone.pid() and phone.service() and phone.check_phone(), 'Live paused phone controls required')
    baseline = player.media()
    initial_phone = phone.pid()
    for i in range(count * 2):
        cold = i % 2 == 0
        trial = dict(mode='cold' if cold else 'warm', round=i // 2 + 1, verified=False)
        report['trials'].append(trial)
        save()
        require(player.pid() == host_pid and player.service() and not player.activity()
                and player.media() == baseline, 'Player process, activity or playback changed')
        require(phone.pid() == initial_phone and phone.service() and phone.activity()
                and 'showing=false' in phone.shell('dumpsys', 'window', 'policy'), 'Remote interrupted')
        if offline:
            check_network(phone, player, offline, trial.setdefault('networkBefore', {}))
        left = False
        try:
            if cold:
                since = player.stamp()
                phone.shell('cmd', 'activity', 'stop-app', '--user', 'current', REMOTE)
                left = True
                wait_for(lambda: not phone.pid() and not phone.service(), 10, 'Phone process did not stop')
                wait_for(lambda: ('ADVERTISING', 'DISCONNECTED') in player.events(since, host_pid),
                         15, 'No player disconnect event')
                if idle_seconds:
                    observe_idle(phone, player, host_pid, baseline, idle_seconds, report, save)
                    if offline:
                        check_network(phone, player, offline, trial.setdefault('networkAtIdleEnd', {}))
            else:
                phone.shell('input', 'keyevent', 'KEYCODE_HOME')
                left = True
                time.sleep(1.5)
                require(not phone.activity() and phone.service(), 'Remote did not stay running behind Home')
            trial['displayBefore'] = player.screen()
            ptime, htime = phone.stamp(), player.stamp()
        finally:
            if left:
                started = time.monotonic()
                phone.shell('am', 'start', '-W', '-a', 'android.intent.action.MAIN',
                            '-c', 'android.intent.category.LAUNCHER', '-n', LAUNCHER)
        phone_pid = phone.pid()
        require(phone_pid and (phone_pid != initial_phone) == cold, 'Unexpected phone process identity')
        initial_phone = phone_pid
        if cold:
            observe_authorization(phone, player, phone_pid, host_pid, ptime, htime, started, trial)
        else:
            wait_for(lambda: ('WRITE_SUBMITTED', 'GET_STATE') in phone.events(ptime, phone_pid),
                     15, 'No automatic refresh on return')
        trial['eventMs'] = round((time.monotonic() - started) * 1000)
        trial['displayAtEvent'] = player.screen()
        trial['visibleControls'] = wait_for(phone.check_phone, 12, 'Live paused Player controls unavailable')
        require(player.media() == baseline and player.pid() == host_pid and not player.activity()
                and player.service() and phone.pid() == phone_pid and phone.service(),
                'Playback, output, process, service or player window changed')
        trial.update(verify_exchange(cold, phone.events(ptime, phone_pid), player.events(htime, host_pid),
                                     extended=trial.get('extendedObservation', False)))
        if offline:
            check_network(phone, player, offline, trial.setdefault('networkAfter', {}))
        trial.update(displayAfter=player.screen(), verified=True)
        print(json.dumps(trial), flush=True)
        save()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--phone', required=True)
    parser.add_argument('--player', required=True)
    parser.add_argument('--adb', default='adb')
    parser.add_argument('--rounds', type=int, choices=range(1, 21), default=1)
    parser.add_argument('--single-source', choices=APPS,
                        help='Only for a player with exactly one enabled supported app. '
                             'Verify the installed source, session and visible paused status.')
    parser.add_argument('--offline', choices=('no-route', 'cellular-off'),
                        help='Check both endpoints before and after each launch. No settings are changed. '
                             'cellular-off also requires explicit phone mobile data off.')
    parser.add_argument('--idle-seconds', type=int, default=0,
                        help='Sample a closed, idle DX340 while Remote is stopped (1–3600 s, one round only)')
    args = parser.parse_args()
    if not 0 <= args.idle_seconds <= 3600 or (args.idle_seconds and args.rounds != 1):
        parser.error('--idle-seconds requires one round and at most 3600 seconds')
    if args.phone == args.player:
        parser.error('Use separate phone and player serials')
    ROOT.mkdir(parents=True, exist_ok=True)
    path = ROOT / datetime.now(timezone.utc).strftime('%Y%m%dT%H%M%S.%fZ.json')
    report = dict(rounds=args.rounds, trials=[], completed=False,
                  scope='Cold launcher to observed player authorization. Warm Home return to observed status submission. '
                        'Controls checked separately. Display samples do not establish continuous sleep.')

    def save():
        report['summary'] = summarize(report['trials'])
        path.write_text(json.dumps(report, indent=2) + '\n', encoding='utf8')

    try:
        run(Device(args.adb, args.phone, True), Device(args.adb, args.player, False), args.rounds, report, save,
            args.idle_seconds, args.offline, args.single_source)
        report['completed'] = True
    except CheckFailed as error:
        report['failure'] = str(error)
    except (OSError, subprocess.SubprocessError, ValueError) as error:
        report['failure'] = type(error).__name__
    finally:
        save()
        print(path)
    if not report['completed']:
        print(report.get('failure', 'Interrupted'), file=sys.stderr)
        return 1
    print(json.dumps(report['summary']))
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
