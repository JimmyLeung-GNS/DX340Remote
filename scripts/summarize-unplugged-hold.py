#!/usr/bin/env python3
"""Review one collected device-hold-recorder run locally. Never adjudicate T05."""
import argparse
from hashlib import sha256
import json
from pathlib import Path
import re
import runpy
import sys

RECORDER = runpy.run_path(str(Path(__file__).with_name('device-hold-recorder.py')))
PLAYER = runpy.run_path(str(Path(__file__).with_name('verify-saved-player-return.py')))
SAMPLE = ('clock', 'power', 'display', 'media', 'audio', 'service', 'pid')
REASONS = set('''ARMING_TIMEOUT CLOCK_REGRESSION DUMP_FAILED DURATION_REACHED HOST_PROCESS_ABSENT
HOST_PROCESS_CHANGED LOGGER_EXITED OPERATOR_STOP SAMPLE_BOUND UNEXPECTED_EXIT
UNPLUGGED_OFF_CONDITION_LOST'''.split())


class Invalid(ValueError):
    pass


def require(condition, message='Invalid or inconsistent recorder data'):
    if not condition:
        raise Invalid(message)


def unique(items):
    result = {}
    for key, value in items:
        require(key not in result, 'Duplicate key')
        result[key] = value
    return result


def bounded(path, limit):
    require(not path.is_symlink() and path.is_file() and path.stat().st_size <= limit,
            'Missing or oversize file, or unexpected link')
    with path.open('rb') as f:
        data = f.read(limit + 1)
    require(len(data) <= limit)
    return data


def load(root):
    """Require the original local manifest plus the complete, unmodified receipt set."""
    raw = root / 'raw'
    require(not raw.is_symlink() and raw.resolve().parent == root.resolve())
    doc = json.loads(bounded(raw / 'collection.json', 512 * 1024), object_pairs_hook=unique)
    manifest = json.loads(bounded(root / 'manifest.json', 16 * 1024), object_pairs_hook=unique)
    require(isinstance(doc, dict) and manifest == doc.get('manifest') and isinstance(manifest, dict))
    require(isinstance(manifest.get('remoteRoot'), str) and isinstance(manifest.get('serial'), str))
    RECORDER['validate_manifest'](manifest)
    duration, interval = manifest.get('durationSeconds'), manifest.get('sampleSeconds')
    require(type(duration) is int and 10 <= duration <= 3600 and type(interval) is int and 1 <= interval <= 60)
    require(type(manifest.get('requireUnpluggedDisplayOff')) is bool)
    items = doc.get('files')
    require(isinstance(items, list) and 0 < len(items) <= 1820)
    size, files = 0, {}
    for receipt in items:
        require(isinstance(receipt, dict))
        name = receipt.get('file')
        require(isinstance(name, str) and name.isascii() and RECORDER['FILES'].fullmatch(name)
                and name not in files, 'Duplicate or unexpected recorder file')
        value = bounded(raw / name, 8 * 1024 * 1024)
        size += len(value)
        require(size <= 64 * 1024 * 1024 and sha256(value).hexdigest() == receipt.get('sha256'),
                'File digest or size mismatch')
        files[name] = value
    require(set(files) | {'collection.json'} == {path.name for path in raw.iterdir()},
            'Mixed or incomplete collection directory')
    require({'record.sh', 'pid', 'state', 'summary.tsv'} <= files.keys())
    require(sha256(files['record.sh']).hexdigest() == manifest.get('scriptSha256'))
    require(files['pid'].strip() == str(manifest['pid']).encode('ascii'))
    rows = [line.split('\t') for line in files['summary.tsv'].decode().splitlines()]
    require(all(len(row) == 2 for row in rows))
    summary = unique(rows)
    require(summary == doc.get('summary'))
    require(files['state'].decode().strip() == doc.get('state') == summary.get('status')
            and summary.get('status') in RECORDER['TERMINAL'] and summary.get('reason') in REASONS)
    require(re.fullmatch('[0-9]{1,3}', summary.get('samples', '')) and int(summary['samples']) <= 256)
    return manifest, summary, {name: data.decode('utf8', errors='replace') for name, data in files.items()}


def seconds(raw):
    require(re.fullmatch(r'[0-9]{1,12}(?:\.[0-9]{1,6})?', raw.strip()), 'Invalid uptime')
    return float(raw)


def power(raw):
    sections = re.split('^Power Manager State:$', raw, flags=re.M)
    if len(sections) != 2:
        return None
    main = re.split(r'^\S', sections[1], maxsplit=1, flags=re.M)[0]
    values = []
    for name, pattern in [('IsPowered', '(true|false)'), ('PlugType', '([0-9]+)'), ('Wakefulness', r'(\w+)'),
                          ('LastWakeTime', r'([0-9]+)(?: \(.*\))?'), ('LastSleepTime', r'([0-9]+)(?: \(.*\))?')]:
        items = re.findall(rf'^  m{name}=(.*)$', main, re.M)
        if len(items) != 1 or not (match := re.fullmatch(pattern, items[0])):
            return None
        values.append(match[1])
    return values[0], values[1], values[2], (int(values[3]), int(values[4]))


def off(raw):
    records = [line for line in raw.splitlines() if line.strip().startswith('DisplayDeviceInfo{')
               and 'type INTERNAL' in line and 'FLAG_ALLOWED_TO_BE_DEFAULT_DISPLAY' in line]
    return (len(records) == 1 and re.findall(r', state ([A-Z_]+),', records[0]) == ['OFF']
            and re.findall(r'^\s*mScreenState=(\S+)$', raw, re.M) == ['OFF'])


def host_running(raw, pid):
    sections = re.split(r'^[ \t]*\* ServiceRecord\{', raw, flags=re.M)[1:]
    matching = [s for s in sections if ' org.dx340.remote.host/.HostService}' in s.split('\n', 1)[0]]
    if len(matching) != 1 or not re.fullmatch('[1-9][0-9]{0,8}', pid):
        return False
    body = matching[0]
    return (re.findall(r'^\s*app=ProcessRecord\{[^ \n]+ (\d+):org\.dx340\.remote\.host/', body, re.M) == [pid]
            and re.findall(r'^\s*isForeground=(\w+) foregroundId=(\d+)\b', body, re.M) == [('true', '340')])


def sources(raw):
    # Use the existing paused-state and output parsers. Compare metadata only in memory.
    positions = PLAYER['source_positions'](raw)
    blocks = re.split(r'(?m)^\s*package=(\S*)\s*$', raw)
    for package, body in zip(blocks[1::2], blocks[2::2]):
        if package in positions:
            titles = re.findall(r'^[ \t]*metadata: size=\d+, description=(.+)$', body, re.M)
            require(len(titles) == 1 and titles[0].strip() not in ('', 'null'))
            positions[package] = (positions[package], titles[0])
    return positions


def check_arm(files, start):
    rows = [s.split('\t') for s in files.get('arming.tsv', '').splitlines()[-3:]]
    if len(rows) != 3 or any(r[1:] != ['false', 'OFF', str(i)] for i, r in enumerate(rows, 1)):
        return False
    times = [seconds(r[0]) for r in rows]
    state = power(files.get('arming-power.txt', ''))
    return (times[0] < times[1] < times[2] <= start and state is not None
            and state[:2] == ('false', '0') and off(files.get('arming-display.txt', '')))


def check_events(files, issues):
    # Do not compare logcat monotonic timestamps with suspend-inclusive /proc/uptime.
    # A possible wake in the lead-in still needs a human check of event boundaries.
    if any(name.startswith('power-events.log.') for name in files):
        issues.add('rotated log')
    if any(files.get(k, 'missing').strip() for k in ('logger.txt', 'launcher.txt', 'error.txt')):
        issues.add('logger errors')
    if not re.fullmatch('[1-9][0-9]{0,8}', files.get('logger-pid', '').strip()):
        issues.add('logger PID missing')
    count = 0
    for line in files.get('power-events.log', '').splitlines():
        if not line.strip() or line == '--------- beginning of system':
            continue
        event = re.fullmatch(r'\s*\d+\.\d+\s+\d+\s+\d+\s+[IWEF]\s+'
                             r'(PowerManagerService|PowerGroup|DisplayDeviceRepository): (.+)', line)
        if not event:
            issues.add('unrecognized power event')
            continue
        count += 1
        if re.search(r'waking|wake up|woke up|powering on|, ON(?:\b|_)', event[2], re.I):
            issues.add('possible wake in log')
        elif not re.search(r'going to sleep|powering off|dozing|sleeping|, OFF\b', event[2], re.I):
            issues.add('unrecognized power event')
    if not count:
        issues.add('no power event records')
    if count >= 1024:
        issues.add('power log limit')
    return count


def review(root):
    manifest, summary, files = load(root)
    n = int(summary['samples'])
    result = dict(recorder=summary['status'], reason=summary['reason'], samples=n,
                  requestedSeconds=manifest['durationSeconds'], intervalSeconds=manifest['sampleSeconds'],
                  unpluggedRequired=manifest['requireUnpluggedDisplayOff'], physicalAcceptance='not assessed',
                  scope='Player samples only. Check log boundaries, phone, BLE and actual return separately.')
    if summary['status'] != 'COMPLETED':
        return dict(result, review='failed' if summary['status'] == 'FAILED' else 'interrupted')
    require(summary['reason'] == 'DURATION_REACHED')
    if not result['unpluggedRequired'] or result['requestedSeconds'] < 1800:
        return dict(result, review='out of scope')
    issues = set()
    start = seconds(summary.get('startedUptime', ''))
    end = seconds(summary.get('endedUptime', ''))
    deadline = int(start) + result['requestedSeconds'] + 1
    if (end < deadline or summary.get('deadlineUptime') != str(deadline)
            or files.get('started-uptime', '').strip() != summary['startedUptime']):
        issues.add('duration not met')
    if files['record.sh'] != Path(__file__).with_name('device-hold-recorder.sh').read_text(encoding='utf8'):
        issues.add('different recorder version')
    if not check_arm(files, start):
        issues.add('arming unverified')
    result['powerEventCount'] = check_events(files, issues)
    expected = {f'{i:03d}-{field}.txt' for i in range(n) for field in SAMPLE}
    if n < 2 or expected != {name for name in files if name[0].isdigit()}:
        issues.add('incomplete samples')
    baseline, clocks = {}, [start]
    for i in range(n):
        def sample(field):
            return files.get(f'{i:03d}-{field}.txt', '').replace('\r', '')

        def compare(key, current):
            if current != baseline.setdefault(key, current):
                issues.add(key)

        if sample('clock').strip():
            clocks.append(seconds(sample('clock')))
        else:
            issues.add('clock sequence')
        power_state = power(sample('power'))
        if not power_state:
            issues.add('power unreadable')
        else:
            powered, plug, state, markers = power_state
            if powered != 'false' or plug != '0':
                issues.add('external power')
            if state not in ('Asleep', 'Dozing') or markers[0] >= markers[1]:
                issues.add('not asleep')
            compare('sleep markers changed', markers)
        if not off(sample('display')):
            issues.add('display not verified off')
        pid = sample('pid').strip()
        compare('host PID changed', pid)
        if not host_running(sample('service'), pid):
            issues.add('host service')
        try:
            compare('source changed', sources(sample('media')))
        except (PLAYER['CheckFailed'], Invalid):
            issues.add('source not verified paused')
        try:
            compare('output changed', PLAYER['audio_output'](sample('audio')))
        except PLAYER['CheckFailed']:
            issues.add('output unreadable')
    clocks.append(end)
    gaps = [b - a for a, b in zip(clocks, clocks[1:])]
    if any(t < start or t >= deadline for t in clocks[1:-1]) or min(gaps) < 0 or any(g <= 0 for g in gaps[1:-1]):
        issues.add('clock sequence')
    # Review threshold, not a definition of physical continuity. Include the last
    # interval in case the recorder was suspended across its entire deadline.
    if max(gaps) > result['intervalSeconds'] * 1.5:
        issues.add('sampling gap')
    return dict(result, review='needs review' if issues else 'consistent samples', issues=sorted(issues),
                recorderSeconds=round(end - start, 3), largestGapSeconds=round(max(gaps), 3))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('folder', type=Path, help='Device job folder containing manifest.json and raw/collection.json')
    args = parser.parse_args()
    try:
        result = review(args.folder)
    except (OSError, ValueError, TypeError, RecursionError):
        sys.exit('Incomplete, invalid or mismatched recorder files. Preserve this attempt for local review.')
    print(json.dumps(result, indent=2))
    return 0 if result['review'] == 'consistent samples' else 1


if __name__ == '__main__':
    raise SystemExit(main())
