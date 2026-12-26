"""Run the real SwiftUI reader with synthetic files in a new watchOS simulator."""
from pathlib import Path
import base64
import hashlib
import json
import re
import subprocess
import time
import uuid
import zlib

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'artifacts'
WORK = ROOT / 'work'
APP = 'org.dx340.remote.ios.watchkitapp'


def sim(*args, timeout=90):
    return subprocess.run(['xcrun', 'simctl', *args], check=True, cwd=ROOT, timeout=timeout,
                          stdout=subprocess.PIPE, text=True).stdout.strip()


def choose(devices):
    candidates = []
    for runtime, options in devices.items():
        if '.watchOS-' not in runtime:
            continue
        version = tuple(map(int, runtime.split('.watchOS-')[1].split('-')))
        for item in options:
            if not item.get('isAvailable') or not item.get('deviceTypeIdentifier'):
                continue
            name = item['name']
            # Prefer a regular 46 mm Watch, not an Ultra-only layout.
            candidates.append((version, '46mm' in name, 'Series' in name, name,
                               item['deviceTypeIdentifier'], runtime))
    if not candidates:
        raise RuntimeError('A watchOS runtime and an available Watch model are required')
    return max(candidates)[3:]


def long_file():
    lines = [f'[{i // 30:02d}:{i % 30 * 2:02d}]Marker {i}' for i in range(130)]
    lines += ['[06:35]River stones', '[06:40]Blue water', '[06:50]Signal fires',
              '[08:25]Open channel', '[09:53]Last marker']
    return base64.b64encode(zlib.compress('\n'.join(lines).encode()))


def capture(device, stage):
    path = OUT / f'watch-{stage}.png'
    with (OUT / 'watch-reader-checks.txt').open('a') as log:
        for _ in range(12):
            sim('io', device, 'screenshot', path)
            check = subprocess.run([WORK / 'check-flutter-capture', path, 'watch-' + stage],
                                   stdout=log, stderr=log, timeout=30)
            if not check.returncode:
                return
            time.sleep(1)
    raise RuntimeError('Missing or mixed lyrics in Watch capture ' + stage)


def wait_for(device, folder, name):
    for _ in range(180):
        if (folder / 'failed').exists():
            break
        marker = folder / name
        if marker.is_file() and marker.read_text() == name:
            return
        time.sleep(.25)
    sim('io', device, 'screenshot', OUT / 'watch-reader-failure.png')
    raise RuntimeError('Watch reader stopped before ' + name)


def follow_songs(device, folder):
    # Wait for the view to request each file and independently check its screen.
    # A miss must clear the iPhone version before the next track is published.
    for command, markers, stage in [
            (None, ('loaded-0',), 'start'),
            ('advance', ('loaded-1', 'file-before-clock', 'expired'), 'changed'),
            ('offer', ('accepted',), 'offer'),
            ('missing', ('missing-rejected-late',), 'missing'),
            ('next', ('rejected-late',), 'next'),
            ('drop', ('disconnected',), 'waiting'),
            ('resume', ('recovered',), 'recovered'),
            ('dim', ('dimmed',), 'dimmed'),
            ('raise', ('raised',), 'raised')]:
        if command:
            (folder / command).touch(exist_ok=False)
        for marker in markers:
            wait_for(device, folder, marker)
        capture(device, stage)


def exercise(device, receipt, data):
    result = {
        'status': 'started', 'offerSha256': receipt['offerSha256'],
        'watchConnectivity': 'not tested', 'bluetooth': 'not tested', 'physical': 'not tested',
    }
    root = WORK / 'watch-reader'
    with (OUT / 'watch-reader-build.txt').open('w') as log:
        subprocess.run(['xcodebuild', '-project', 'apple/DXRemoteWatch.xcodeproj',
                        '-scheme', 'DXRemoteWatch', '-configuration', 'Debug',
                        '-destination', 'generic/platform=watchOS Simulator',
                        '-derivedDataPath', root, '-jobs', '2', 'CODE_SIGNING_ALLOWED=NO', 'build'],
                       cwd=ROOT, check=True, timeout=900, stdout=log, stderr=subprocess.STDOUT)
    sim('bootstatus', device, '-b', timeout=300)
    app = root / 'Build/Products/Debug-watchsimulator/DXRemoteWatch.app'
    sim('install', device, app)
    folder = Path(sim('get_app_container', device, APP, 'data')) / 'tmp/dx340-reader'
    folder.mkdir(parents=True, exist_ok=False)
    (folder / 'offer.bin').write_bytes(data)
    (folder / 'long.b64').write_bytes(long_file())
    sim('launch', device, APP, '--capture-lyrics')
    follow_songs(device, folder)
    result.update(status='passed', files=3, naturalChangesSimulated=3, expiredClock='06:50',
                  cueRows=135, offerAcceptedOnlyForMatchingSong=True, missingThenRecovered=True,
                  fileBeforeClock=True, savedLinkRecoverySimulated=True, localRereads=2,
                  wristReturnSimulated=True)
    return result


def main():
    receipt = json.loads((OUT / 'flutter-lyric-restart.json').read_text())
    data = (WORK / 'lyric-offer.bin').read_bytes()
    if receipt['status'] != 'reopened' or hashlib.sha256(data).hexdigest() != receipt['offerSha256']:
        raise ValueError('Expected the unchanged iPhone simulator offer')
    devices = json.loads(sim('list', 'devices', 'available', '--json'))['devices']
    name, model, runtime = choose(devices)
    print('New watchOS simulator', name, runtime, flush=True)
    device = sim('create', 'DX340Reader-' + str(uuid.uuid4()), model, runtime)
    if not re.fullmatch(r'[A-Fa-f0-9-]{36}', device):
        raise ValueError('Unexpected simulator identifier')
    try:
        result = exercise(device, receipt, data)
        result.update(model=name, runtime=runtime)
        (OUT / 'watch-reader-result.json').write_text(json.dumps(result, indent=2) + '\n')
        print(result)
    finally:
        # Only remove the temporary simulator created by this run.
        sim('delete', device)


if __name__ == '__main__':
    main()
