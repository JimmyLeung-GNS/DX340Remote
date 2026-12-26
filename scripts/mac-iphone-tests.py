#!/usr/bin/env python3
"""Mac-only inventory/build/install runner. Physical BLE/audio acceptance stays explicit."""
import argparse
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import platform
import plistlib
import re
import signal
import stat
import shutil
import subprocess
import sys
import tempfile
import time
import uuid

REPO = Path(__file__).resolve().parents[1]
FLUTTER_VERSION = '3.41.4'
FLUTTER_REVISION = 'ff37bef603469fb030f2b72995ab929ccfc227f0'
BUNDLE = 'org.dx340.remote.ios'
BUNDLE_PATTERN = r'[A-Za-z][A-Za-z0-9]*(?:\.[A-Za-z0-9-]+)+'


def version_pair(version, build):
    if (not isinstance(version, str) or not re.fullmatch(r'[0-9]+(?:\.[0-9]+){1,2}', version)
            or not isinstance(build, str) or not re.fullmatch(r'[1-9][0-9]*', build)):
        raise ValueError('Expected a numeric release and positive build number.')
    return {'version': version, 'build': build}


def remote_versions():
    """Expected device releases come from the checkout, not a handoff note."""
    pubspec = (REPO / 'phone/pubspec.yaml').read_text(encoding='utf-8')
    project = (REPO / 'apple/DXRemoteWatch.xcodeproj/project.pbxproj').read_text(encoding='utf-8')
    (version, build), = re.findall(r'^version: *([^\s+]+)\+(\S+) *$', pubspec, re.M)

    def setting(name):
        values = set(re.findall(r'^\s*' + name + r' = ([^;]+);', project, re.M))
        if len(values) != 1:
            raise ValueError('Missing or inconsistent Watch release settings for ' + name)
        return values.pop()

    return {'iPhone': version_pair(version, build),
            'Watch': version_pair(setting('MARKETING_VERSION'), setting('CURRENT_PROJECT_VERSION'))}


def validate_watch_package(app, phone_bundle):
    """Check the assembled device product including the launcher and phone association."""
    release = remote_versions()['Watch']
    watch_bundle = phone_bundle + '.watchkitapp'

    def component(folder, binary, bundle, kind):
        path = folder / binary
        info = plistlib.loads((folder / 'Info.plist').read_bytes())
        expected = {'CFBundleIdentifier': bundle, 'CFBundleExecutable': binary,
                    'CFBundlePackageType': kind, 'DTPlatformName': 'watchos',
                    'CFBundleVersion': release['build'], 'CFBundleShortVersionString': release['version']}
        if not path.is_file() or not path.stat().st_size or not os.access(path, os.X_OK):
            raise ValueError(binary + ' is missing or not executable.')
        for key, value in expected.items():
            if info.get(key) != value:
                raise ValueError(binary + ' mismatched ' + key)
        return info

    watch = component(app, 'DXRemoteWatch', watch_bundle, 'APPL')
    if (watch.get('WKCompanionAppBundleIdentifier') != phone_bundle
            or watch.get('WKRunsIndependentlyOfCompanionApp') is not True):
        raise ValueError('Check Watch companion bundle and independent operation.')
    launcher = component(app / 'PlugIns/DXWatchLauncher.appex', 'DXWatchLauncher',
                         watch_bundle + '.launcher', 'XPC!')
    if launcher.get('NSExtension', {}).get('NSExtensionPointIdentifier') != 'com.apple.widgetkit-extension':
        raise ValueError('Watch launcher is not a WidgetKit extension.')
    return {'status': 'WATCH_PACKAGE_VERIFIED', 'watch': watch_bundle, 'phone': phone_bundle,
            'launcher': launcher['CFBundleIdentifier'], **release}


def device_rows(command, key):
    """Transient devicectl JSON only. Never save identifiers, app paths or the user's inventory."""
    work = REPO / 'work'
    work.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir=work) as temp:
        path = Path(temp) / 'response.json'
        subprocess.run(['xcrun', 'devicectl', *command, '--json-output', str(path)],
                       check=True, timeout=60, stdin=subprocess.DEVNULL,
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        if path.stat().st_size > 8 * 1024 * 1024:
            raise ValueError('Unexpected devicectl response size.')
        data = json.loads(path.read_text(encoding='utf-8'))
        if not isinstance(data, dict) or not isinstance(data.get('info'), dict) or data['info'].get('outcome') != 'success':
            raise ValueError('Device query did not succeed.')
        rows = data.get('result')
        if not isinstance(rows, dict) or not isinstance(rows.get(key), list) or not all(
                isinstance(row, dict) for row in rows[key]):
            raise ValueError('Invalid device result.')
        return rows[key]


def selected_device(devices, target, requested):
    if not re.fullmatch(r'[0-9a-fA-F][0-9a-fA-F-]+', requested):
        return None
    matches = []
    for device in devices:
        hw = device.get('hardwareProperties')
        hw = hw if isinstance(hw, dict) else {}
        if any(isinstance(value, str) and requested.lower() == value.lower()
               for value in (device.get('identifier'), hw.get('udid'))):
            matches.append(hw)
    if len(matches) != 1:
        return None
    hw = matches[0]
    expected_os = 'iOS' if target == 'iPhone' else 'watchOS'
    if hw.get('platform') != expected_os or not str(hw.get('productType') or hw.get('deviceType')).startswith(target):
        return None
    return requested


def installed_versions(iphone, watch, phone_bundle):
    """Read only explicitly selected devices and the two Remote bundle identifiers."""
    expected = remote_versions()
    reports = {}
    errors = (OSError, subprocess.SubprocessError, ValueError)
    try:
        inventory = device_rows(['list', 'devices'], 'devices')
    except errors:
        inventory = None
    for target, requested, bundle in [('iPhone', iphone, phone_bundle), ('Watch', watch, phone_bundle + '.watchkitapp')]:
        if requested is None:
            continue
        report = reports[target] = {'expected': expected[target], 'bundle': bundle, 'status': 'UNKNOWN'}
        if inventory is None:
            report['reason'] = 'Device list unavailable'
            continue
        device = selected_device(inventory, target, requested)
        if not device:
            report['reason'] = 'Select one exact identifier for the requested device type'
            continue
        try:
            apps = device_rows(['device', 'info', 'apps', '--device', device, '--bundle-id', bundle], 'apps')
            if not apps:
                report['status'] = 'NOT_LISTED'
                continue
            if len(apps) != 1 or apps[0].get('bundleIdentifier') != bundle or apps[0].get('appClip', False) is not False:
                raise ValueError('Expected one matching Remote app.')
            report['observed'] = version_pair(apps[0].get('version'), apps[0].get('bundleVersion'))
            report['status'] = 'MATCHING_VERSION' if report['observed'] == expected[target] else 'DIFFERENT_VERSION'
        except errors:
            report['reason'] = 'Could not confirm the Remote version on this device'
    return reports


def device_inventory(raw):
    result = []
    for item in raw.get('result', {}).get('devices', []):
        hardware = item.get('hardwareProperties', {})
        properties = item.get('deviceProperties', {})
        connection = item.get('connectionProperties', {})
        result.append({'identifier': item.get('identifier'), 'udid': hardware.get('udid'),
                       'model': hardware.get('marketingName') or hardware.get('productType'),
                       'name': properties.get('name'), 'osVersion': properties.get('osVersionNumber'),
                       'osBuild': properties.get('osBuildUpdate'),
                       'developerMode': properties.get('developerModeStatus'),
                       'pairingState': connection.get('pairingState'),
                       'transport': connection.get('transportType')})
    return result


def ordinary_target(config, phone):
    values = [line.split('=', 1)[1].strip() for line in config.read_text().splitlines()
              if line.startswith('FLUTTER_TARGET=')]
    expected = (phone / 'lib/main.dart').resolve()
    if not values or any((phone / value).resolve() != expected for value in values):
        raise ValueError('Refusing a missing/synthetic Flutter target; rebuild lib/main.dart.')


LYRICS_PLUGIN = 'PlugIns/LyricsLive.appex/'


def validate_lyrics_extension(info, widget):
    expected_id = info['CFBundleIdentifier'] + '.LyricsLive'
    if (info.get('NSSupportsLiveActivities') is not True
            or widget.get('CFBundleIdentifier') != expected_id
            or widget.get('CFBundleExecutable') != 'LyricsLive'
            or widget.get('CFBundlePackageType') != 'XPC!'
            or widget.get('NSExtension', {}).get('NSExtensionPointIdentifier') != 'com.apple.widgetkit-extension'
            or any(not info.get(key) or info.get(key) != widget.get(key)
                   for key in ('CFBundleVersion', 'CFBundleShortVersionString', 'DTPlatformName'))):
        raise ValueError('Live Lyrics extension does not match the Remote build.')
    return {key: widget[key] for key in ('CFBundleIdentifier', 'CFBundleVersion',
                                       'CFBundleShortVersionString', 'DTPlatformName')}


def verify_lyrics_plugin(app):
    folder = app / LYRICS_PLUGIN
    executable = folder / 'LyricsLive'
    if not executable.is_file() or not executable.stat().st_size or not os.access(executable, os.X_OK):
        raise ValueError('Live Lyrics extension is missing or not executable.')
    return validate_lyrics_extension(plistlib.loads((app / 'Info.plist').read_bytes()),
                                     plistlib.loads((folder / 'Info.plist').read_bytes()))


def validate_device_app(app, expected_bundle):
    with (app / 'Info.plist').open('rb') as file:
        info = plistlib.load(file)
    if info.get('CFBundleIdentifier') != expected_bundle:
        raise ValueError('App bundle identifier differs from the selected shared app.')
    if info.get('DTPlatformName') != 'iphoneos' or 'iPhoneOS' not in info.get('CFBundleSupportedPlatforms', []):
        raise ValueError('A simulator app cannot be installed as a physical-iPhone test build.')
    return {key: info.get(key) for key in ('CFBundleIdentifier', 'CFBundleShortVersionString', 'CFBundleVersion', 'DTPlatformVersion')}


def check_phone_release(metadata):
    installed = version_pair(metadata.get('CFBundleShortVersionString'), metadata.get('CFBundleVersion'))
    if installed != remote_versions()['iPhone']:
        raise ValueError('Release differs from phone/pubspec.yaml. Rebuild the ordinary shared iPhone app.')


def check_installed_phone(report, device, bundle):
    """A successful install command alone doesn't identify the app the user has."""
    result = installed_versions(device, None, bundle)['iPhone']
    report['installedVersion'] = result
    if result['status'] != 'MATCHING_VERSION':
        report['status'] = 'INSTALL_LAUNCH_SUCCEEDED_VERSION_UNCONFIRMED'
        print('Install and launch succeeded. Check installed-versions again before testing.', file=sys.stderr)
        return 2
    report['status'] = 'INSTALL_LAUNCH_VERSION_CONFIRMED'
    return 0


def app_contents_receipt(app):
    """Bind the final signed bundle's bytes and links, independently of its path.

    This records build provenance; it does not replace codesign or device tests.
    Never follow a framework symlink outside the recorded bundle.
    """
    root = app.resolve(strict=True)
    if not root.is_dir():
        raise ValueError('Recorded app is not a directory.')
    entries = []
    total_bytes = 0
    def unreadable(error):
        raise error
    for folder, directories, files in os.walk(root, followlinks=False, onerror=unreadable):
        for name in sorted(directories + files):
            path = Path(folder) / name
            relative = path.relative_to(root).as_posix()
            mode = path.lstat().st_mode
            if stat.S_ISLNK(mode):
                try:
                    destination = path.resolve(strict=True)
                except (OSError, RuntimeError) as error:
                    raise ValueError('Broken or cyclic app symlink: ' + relative) from error
                if not destination.is_relative_to(root):
                    raise ValueError('App symlink escapes its bundle: ' + relative)
                entries.append({'path': relative, 'type': 'link', 'target': os.readlink(path)})
            elif stat.S_ISDIR(mode):
                entries.append({'path': relative, 'type': 'directory'})
            elif stat.S_ISREG(mode):
                digest = hashlib.sha256()
                size = 0
                with path.open('rb') as file:
                    for chunk in iter(lambda: file.read(1024 * 1024), b''):
                        digest.update(chunk)
                        size += len(chunk)
                total_bytes += size
                entries.append({'path': relative, 'type': 'file', 'size': size,
                                'sha256': digest.hexdigest(), 'executable': bool(mode & 0o111)})
            else:
                raise ValueError('Unsupported app bundle entry: ' + relative)
    encoded = json.dumps(sorted(entries, key=lambda entry: entry['path']),
                         sort_keys=True, separators=(',', ':'), ensure_ascii=True).encode('utf-8')
    return {'formatVersion': 1, 'contentTreeSha256': hashlib.sha256(encoded).hexdigest(),
            'entries': len(entries), 'bytes': total_bytes}


def worktree_receipt(tree, expected_commit):
    """Keep generated/signing edits observable without publishing their contents."""
    def git(*args):
        return subprocess.check_output(['git', '-C', str(tree), *args], timeout=30)
    root = Path(os.fsdecode(git('rev-parse', '--show-toplevel')).strip()).resolve()
    commit = git('rev-parse', 'HEAD').decode('ascii').strip()
    if root != tree.resolve() or commit != expected_commit:
        raise ValueError('Recorded source worktree/commit changed; create a fresh device build.')
    patch = git('diff', '--no-ext-diff', '--no-textconv', '--binary', 'HEAD', '--')
    status = git('status', '--porcelain', '--untracked-files=normal')
    return {'formatVersion': 1, 'sourceCommit': commit,
            'trackedDiffSha256': hashlib.sha256(patch).hexdigest(),
            'statusSha256': hashlib.sha256(status).hexdigest(), 'hasSourceChanges': bool(status)}


def verify_install_receipt(app, tree, prior):
    if not isinstance(prior.get('signedAppContents'), dict) or not isinstance(prior.get('buildWorktree'), dict):
        raise ValueError('Build receipt has no app/source binding; rebuild with the current runner.')
    if worktree_receipt(tree, prior['sourceCommit']) != prior['buildWorktree']:
        raise ValueError('Source worktree changed after signing; create a fresh device build.')
    if app_contents_receipt(app) != prior['signedAppContents']:
        raise ValueError('Signed app contents changed after the recorded build; rebuild before installing.')


class Session:
    def __init__(self, mode, output_root=None):
        self.out = (output_root or REPO / 'artifacts/mac-iphone-tests') / (datetime.now(timezone.utc).strftime('%Y%m%d-%H%M%S') + '-' + uuid.uuid4().hex[:8])
        self.out.mkdir(parents=True)
        self.env = os.environ.copy()
        self.report = {'mode': mode, 'createdUtc': datetime.now(timezone.utc).isoformat(),
                       'host': platform.system(), 'commands': [], 'physicalBle': 'NOT TESTED',
                       'audio': 'NOT TESTED', 'pcApproval': 'Preserve; no revoke/pair operation in this runner'}
        self.tree = None

    def call(self, label, argv, timeout=60, required=True, cwd=None, include_stderr=False):
        print(label + ': logs in ' + str(self.out), flush=True)
        try:
            with (self.out / (label + '.txt')).open('w', encoding='utf-8') as stdout, (self.out / (label + '-stderr.txt')).open('w', encoding='utf-8') as stderr:
                child = subprocess.Popen([str(arg) for arg in argv], cwd=cwd or REPO, env=self.env,
                                         stdout=stdout, stderr=stderr, start_new_session=platform.system() == 'Darwin')
                self.report['currentCommand'] = {'label': label, 'pid': child.pid}
                (self.out / 'summary.json').write_text(json.dumps(self.report, indent=2))
                deadline = time.monotonic() + timeout
                while True:
                    try:
                        child.wait(timeout=max(0.001, min(30, deadline - time.monotonic())))
                        break
                    except subprocess.TimeoutExpired:
                        if time.monotonic() < deadline:
                            print(label + ' still running, PID ' + str(child.pid), flush=True)
                            continue
                        if platform.system() == 'Darwin':
                            os.killpg(child.pid, signal.SIGTERM)
                        else:
                            child.terminate()
                        try:
                            child.wait(timeout=5)
                        except subprocess.TimeoutExpired:
                            if platform.system() == 'Darwin':
                                os.killpg(child.pid, signal.SIGKILL)
                            else:
                                child.kill()
                            child.wait(timeout=5)
                        self.report['lastTimedOutCommand'] = {'label': label, 'pid': child.pid, 'processTerminated': child.poll() is not None}
                        self.report.pop('currentCommand', None)
                        self.report['commands'].append({'label': label, 'exitCode': child.returncode, 'timedOut': True})
                        raise RuntimeError(label + ' exceeded its command deadline; test child terminated')
                code = child.returncode
            output = (self.out / (label + '.txt')).read_text(encoding='utf-8', errors='replace')
            if include_stderr:
                output += (self.out / (label + '-stderr.txt')).read_text(encoding='utf-8', errors='replace')
        except OSError as error:
            code, output = -1, type(error).__name__ + ': ' + str(error)
            (self.out / (label + '-stderr.txt')).write_text(output, encoding='utf-8')
        self.report['commands'].append({'label': label, 'argv': [str(arg) for arg in argv], 'exitCode': code})
        self.report.pop('currentCommand', None)
        if code and required:
            raise RuntimeError(label + ' failed; inspect ' + str(self.out / (label + '.txt')))
        return code, output

    def inventory(self):
        self.report['python'] = platform.python_version()
        self.report['sourceCommit'] = self.call('source-commit', ['git', 'rev-parse', 'HEAD'])[1].strip()
        self.report['sourceStatus'] = self.call('source-status', ['git', 'status', '--porcelain'])[1]
        if platform.system() != 'Darwin':
            self.report['status'] = 'NEEDS_MACOS_XCODE'
            return False
        self.call('macos-version', ['sw_vers'])
        self.call('developer-directory', ['xcode-select', '-p'])
        self.call('xcode-version', ['xcodebuild', '-version'])
        self.call('sdk-inventory', ['xcodebuild', '-showsdks'])
        self.call('swift-version', ['swift', '--version'])
        # Cold CoreSimulator startup on hosted Macs exceeded the ordinary
        # one-minute command budget. Keep the process supervised and bounded.
        _, sims = self.call('simulators', ['xcrun', 'simctl', 'list', 'devices', 'available', '--json'], timeout=180)
        self.report['simulators'] = [{'runtime': runtime, 'name': item['name'], 'udid': item['udid'], 'state': item['state']}
                                     for runtime, items in json.loads(sims)['devices'].items() if '.iOS-' in runtime
                                     for item in items if item.get('isAvailable') and item['name'].startswith('iPhone')]
        devices_path = self.out / 'devices.json'
        code, _ = self.call('devices', ['xcrun', 'devicectl', 'list', 'devices', '--json-output', devices_path], required=False)
        self.report['devices'] = device_inventory(json.loads(devices_path.read_text())) if code == 0 and devices_path.exists() else []
        sdk = REPO / 'work/flutter/bin/flutter'
        flutter = str(sdk) if sdk.is_file() else shutil.which('flutter')
        if not flutter:
            self.report['status'] = 'NEEDS_PINNED_FLUTTER'
            return False
        self.env['PATH'] = str(Path(flutter).parent) + os.pathsep + self.env.get('PATH', '')
        # A fresh pinned checkout can put Dart download progress on stdout even
        # for --machine. Finish that wrapper bootstrap before strict JSON input.
        self.call('flutter-bootstrap', [flutter, '--version'], timeout=600)
        _, version = self.call('flutter-version', [flutter, '--version', '--machine'], timeout=180)
        self.report['flutter'] = json.loads(version)
        if self.report['flutter'].get('frameworkVersion') != FLUTTER_VERSION or self.report['flutter'].get('frameworkRevision') != FLUTTER_REVISION:
            self.report['status'] = 'FLUTTER_PIN_MISMATCH'
            return False
        self.report['flutterExecutable'] = flutter
        self.report['cocoaPodsRequiredByCurrentProject'] = (REPO / 'phone/ios/Podfile').exists()
        if self.report['cocoaPodsRequiredByCurrentProject']:
            self.call('cocoapods-version', ['pod', '--version'])
        self.report['status'] = 'TOOLCHAIN_INVENTORIED'
        return True

    def snapshot(self):
        if self.report.get('sourceStatus'):
            raise ValueError('Commit or stash source edits before testing a reproducible snapshot; no files were reset.')
        work = REPO / 'work' / ('mac-test-' + self.out.name)
        work.parent.mkdir(exist_ok=True)
        self.call('source-worktree', ['git', '-c', 'core.autocrlf=false', 'worktree', 'add', '--detach', work, self.report['sourceCommit']])
        evidence = self.out / 'evidence'
        evidence.mkdir()
        (work / 'artifacts').symlink_to(evidence, target_is_directory=True)
        self.tree = work
        self.report['sourceWorktree'] = str(work)
        self.report['evidenceDirectory'] = str(evidence)

    def save(self):
        (self.out / 'summary.json').write_text(json.dumps(self.report, indent=2), encoding='utf-8')
        print('Evidence: ' + str(self.out), flush=True)


def run(args):
    if args.mode == 'installed-versions':
        if platform.system() != 'Darwin':
            print('Installed versions require the Mac with Xcode and the selected devices.', file=sys.stderr)
            return 2
        reports = installed_versions(args.iphone, args.watch, args.bundle_id)
        print(json.dumps(reports, indent=2))
        return 0 if reports and all(row['status'] == 'MATCHING_VERSION' for row in reports.values()) else 2
    if args.mode == 'watch-package':
        print(json.dumps(validate_watch_package(Path(args.app), args.bundle_id), indent=2))
        return 0
    session = Session(args.mode)
    try:
        if not session.inventory():
            return 2
        if args.mode == 'preflight':
            return 0
        if args.mode == 'simulator':
            selected = next((item for item in session.report['simulators']
                             if item['udid'].upper() == args.simulator.upper()), None)
            if selected is None:
                raise ValueError('Select an actual available iPhone simulator UDID from preflight; none is chosen automatically.')
            session.snapshot()
            # Both targets share a bundle identifier. Run the reference first and restore shared ordinary app last.
            session.call('native-simulator', ['sh', 'scripts/build-apple.sh', args.simulator], timeout=1800, cwd=session.tree)
            # The two apps use the same bundle ID, but different executables and engines.
            # End the reference process before replacement. A simulator we booted
            # can rest during the Flutter build, like the standalone shared job.
            # Never shut down a previously running simulator or erase its data.
            session.call('end-reference-app', ['xcrun', 'simctl', 'terminate', args.simulator, BUNDLE])
            if selected['state'] == 'Shutdown':
                session.call('rest-selected-simulator', ['xcrun', 'simctl', 'shutdown', args.simulator], timeout=120)
            session.call('shared-simulator', ['sh', 'scripts/build-phone-ios.sh', args.simulator], timeout=2400, cwd=session.tree)
            session.report['status'] = 'SIMULATOR_BUILD_LAUNCH_MATCHERS_PASSED'
            session.report['visualReview'] = 'PENDING; inspect the captured PNGs'
        elif args.mode == 'device-build':
            matches = [item for item in session.report['devices'] if args.device.lower() in {str(item.get('identifier')).lower(), str(item.get('udid')).lower()}]
            if len(matches) != 1:
                raise ValueError('Selected physical device is not uniquely present in devicectl inventory.')
            session.report.update({'selectedDevice': matches[0], 'requestedDevice': args.device, 'team': args.team, 'bundleId': args.bundle_id})
            destination_device = matches[0].get('udid') or args.device
            session.snapshot()
            phone = session.tree / 'phone'
            flutter = session.report['flutterExecutable']
            session.call('pub-get', [flutter, 'pub', 'get', '--enforce-lockfile'], timeout=600, cwd=phone)
            session.call('analysis', [flutter, 'analyze'], timeout=600, cwd=phone)
            session.call('flutter-tests', [flutter, 'test', '--reporter', 'expanded'], timeout=1200, cwd=phone)
            session.call('ordinary-unsigned-device-build', [flutter, 'build', 'ios', '--release', '--no-codesign', '--target', 'lib/main.dart'], timeout=1800, cwd=phone)
            ordinary_target(phone / 'ios/Flutter/Generated.xcconfig', phone)
            derived = session.out / 'signed'
            session.call('signed-device-build', ['xcodebuild', '-workspace', phone / 'ios/Runner.xcworkspace', '-scheme', 'Runner', '-configuration', 'Release', '-sdk', 'iphoneos', '-destination', 'id=' + destination_device, '-derivedDataPath', derived, 'CODE_SIGN_STYLE=Automatic', 'DEVELOPMENT_TEAM=' + args.team, 'DX340_APP_ID=' + args.bundle_id, 'FLUTTER_TARGET=lib/main.dart', 'build'], timeout=1800)
            app = derived / 'Build/Products/Release-iphoneos/Runner.app'
            ordinary_target(phone / 'ios/Flutter/Generated.xcconfig', phone)
            session.report['app'] = validate_device_app(app, args.bundle_id)
            check_phone_release(session.report['app'])
            session.report['liveLyricsExtension'] = verify_lyrics_plugin(app)
            session.call('signature-verification', ['codesign', '--verify', '--deep', '--strict', app])
            _, signature = session.call('signature-details', ['codesign', '-dv', '--verbose=4', app], include_stderr=True)
            if ('TeamIdentifier=' + args.team) not in signature.splitlines():
                raise ValueError('Signed app team does not match the explicitly selected team.')
            session.report['buildWorktree'] = worktree_receipt(session.tree, session.report['sourceCommit'])
            session.report['signedAppContents'] = app_contents_receipt(app)
            session.report.update({'appPath': str(app), 'status': 'SIGNED_ORDINARY_DEVICE_BUILD_PASSED', 'installation': 'NOT REQUESTED'})
        elif args.mode == 'device-install':
            prior_path = Path(args.run).resolve()
            prior = json.loads((prior_path / 'summary.json').read_text())
            if prior.get('status') != 'SIGNED_ORDINARY_DEVICE_BUILD_PASSED' or prior.get('requestedDevice') != args.device:
                raise ValueError('Use a successful signed ordinary build for the same explicitly selected device.')
            app = Path(prior['appPath']).resolve()
            if not app.is_relative_to(prior_path) or prior.get('sourceCommit') != session.report['sourceCommit']:
                raise ValueError('App path/source does not match this recorded build.')
            tree = Path(prior['sourceWorktree']).resolve()
            ordinary_target(tree / 'phone/ios/Flutter/Generated.xcconfig', tree / 'phone')
            session.report['app'] = validate_device_app(app, prior['bundleId'])
            verify_install_receipt(app, tree, prior)
            check_phone_release(session.report['app'])
            session.report['liveLyricsExtension'] = verify_lyrics_plugin(app)
            session.call('signature-verification', ['codesign', '--verify', '--deep', '--strict', app])
            _, signature = session.call('signature-details', ['codesign', '-dv', '--verbose=4', app], include_stderr=True)
            if ('TeamIdentifier=' + prior['team']) not in signature.splitlines():
                raise ValueError('Install app team differs from its recorded signed build.')
            # Recheck after read-only signing commands, immediately before mutation.
            verify_install_receipt(app, tree, prior)
            session.call('install-ordinary-device-app', ['xcrun', 'devicectl', 'device', 'install', 'app', '--device', args.device, app], timeout=180)
            session.call('launch-ordinary-device-app', ['xcrun', 'devicectl', 'device', 'process', 'launch', '--device', args.device, prior['bundleId']], timeout=90)
            session.report.update({'status': 'INSTALL_LAUNCH_COMMANDS_SUCCEEDED', 'installedBuild': str(prior_path), 'onScreenReview': 'PENDING; inspect app/permission prompts on the iPhone'})
            return check_installed_phone(session.report, args.device, prior['bundleId'])
        return 0
    except Exception as error:
        session.report.update({'status': 'FAILED', 'error': str(error)})
        print(str(error), file=sys.stderr)
        return 1
    finally:
        session.save()


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    modes = parser.add_subparsers(dest='mode', required=True)
    modes.add_parser('preflight')
    versions = modes.add_parser('installed-versions', help='Read the installed Remote releases without installing or launching.')
    versions.add_argument('--iphone', help='Physical iPhone identifier or UDID')
    versions.add_argument('--watch', help='Physical Watch identifier or UDID')
    versions.add_argument('--bundle-id', default=BUNDLE, help='Existing iPhone app identifier, also used as the Watch prefix')
    package = modes.add_parser('watch-package', help='Verify the local device Watch app and launcher before installation.')
    package.add_argument('--app', required=True)
    package.add_argument('--bundle-id', default=BUNDLE)
    sim = modes.add_parser('simulator')
    sim.add_argument('--simulator', required=True)
    device = modes.add_parser('device-build')
    device.add_argument('--device', required=True)
    device.add_argument('--team', required=True)
    device.add_argument('--bundle-id', default=BUNDLE)
    install = modes.add_parser('device-install')
    install.add_argument('--device', required=True)
    install.add_argument('--run', required=True)
    arguments = parser.parse_args()
    if arguments.mode == 'installed-versions' and not (arguments.iphone or arguments.watch):
        parser.error('Select --iphone, --watch or both by their exact identifiers.')
    if hasattr(arguments, 'bundle_id') and not re.fullmatch(BUNDLE_PATTERN, arguments.bundle_id):
        parser.error('Use a valid owned bundle identifier.')
    if arguments.mode == 'device-build' and not re.fullmatch(r'[A-Z0-9]{10}', arguments.team):
        parser.error('Use an explicit 10-character team ID.')
    raise SystemExit(run(arguments))
