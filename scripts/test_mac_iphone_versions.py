"""Synthetic package and devicectl data only, without contacting a device."""
import argparse
import contextlib
import importlib.util
import io
import json
from pathlib import Path
import plistlib
import subprocess
import tempfile
import unittest
from unittest.mock import patch

spec = importlib.util.spec_from_file_location('mac_versions', Path(__file__).with_name('mac-iphone-tests.py'))
mac = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mac)

PHONE = 'A11A-1234'
WATCH = 'B22B-4567'
ID = 'org.example.music'
INVENTORY = [
    {'identifier': PHONE, 'deviceProperties': {'name': 'Private phone'},
     'hardwareProperties': {'platform': 'iOS', 'productType': 'iPhone16,1', 'udid': 'ACAC-ACAC'}},
    {'identifier': 'ABCD-9999', 'deviceProperties': {'name': 'Private watch'},
     'hardwareProperties': {'platform': 'watchOS', 'productType': 'Watch6,14', 'udid': WATCH}},
]


def app(target, build=None):
    expected = mac.remote_versions()[target]
    return {'appClip': False, 'bundleIdentifier': ID if target == 'iPhone' else ID + '.watchkitapp',
            'version': expected['version'], 'bundleVersion': build or expected['build'], 'url': 'private-path'}


class DeviceVersions(unittest.TestCase):
    def test_read_only_uses_exact_bundle_filters_and_deletes_transient_json(self):
        args = argparse.Namespace(mode='installed-versions', iphone=PHONE.lower(), watch=WATCH, bundle_id=ID)
        replies = [
            (['list', 'devices'], {'devices': INVENTORY}),
            (['device', 'info', 'apps', '--device', args.iphone, '--bundle-id', ID], {'apps': [app('iPhone')]}),
            (['device', 'info', 'apps', '--device', WATCH, '--bundle-id', ID + '.watchkitapp'], {'apps': [app('Watch')]}),
        ]
        paths = []

        def query(command, **kwargs):
            expected, reply = replies.pop(0)
            self.assertEqual(command[:-1], ['xcrun', 'devicectl', *expected, '--json-output'])
            self.assertTrue(kwargs['check'])
            self.assertEqual(kwargs['stdout'], subprocess.DEVNULL)
            self.assertEqual(kwargs['stderr'], subprocess.DEVNULL)
            self.assertLessEqual(kwargs['timeout'], 60)
            paths.append(Path(command[-1]))
            paths[-1].write_text(json.dumps({'info': {'outcome': 'success'}, 'result': reply}), encoding='utf-8')

        out = io.StringIO()
        with patch.object(mac.platform, 'system', return_value='Darwin'), \
             patch.object(mac, 'Session', side_effect=AssertionError('No build session')), \
             patch.object(mac.subprocess, 'run', side_effect=query), contextlib.redirect_stdout(out):
            self.assertEqual(0, mac.run(args))
        self.assertFalse(replies)
        self.assertTrue(all(not path.parent.exists() for path in paths))
        self.assertEqual({row['status'] for row in json.loads(out.getvalue()).values()}, {'MATCHING_VERSION'})
        for private in (PHONE, WATCH, 'private', 'acac', 'abcd'):
            self.assertNotIn(private.lower(), out.getvalue().lower())

    def test_previous_phone_2_and_watch_6_are_distinct_from_current_releases(self):
        with patch.object(mac, 'device_rows', side_effect=[INVENTORY, [app('iPhone', '2')], [app('Watch', '6')]]):
            results = mac.installed_versions(PHONE, WATCH, ID)
        for target, build in [('iPhone', '2'), ('Watch', '6')]:
            self.assertEqual(results[target]['status'], 'DIFFERENT_VERSION')
            self.assertEqual(results[target]['observed']['build'], build)
            self.assertEqual(results[target]['expected'], mac.remote_versions()[target])

    def test_exact_platform_and_unique_identifier_before_query(self):
        for request in ('None', 'Private phone', 'a11a', WATCH, '--foo', ''):
            self.assertIsNone(mac.selected_device(INVENTORY, 'iPhone', request))
        self.assertIsNone(mac.selected_device(INVENTORY * 2, 'Watch', WATCH))
        self.assertIsNone(mac.selected_device([{'identifier': PHONE}], 'iPhone', PHONE))
        tablet = {'identifier': PHONE, 'hardwareProperties': {'platform': 'iOS', 'productType': 'iPad16,1'}}
        self.assertIsNone(mac.selected_device([tablet], 'iPhone', PHONE))
        with patch.object(mac, 'device_rows', return_value=INVENTORY) as read:
            results = mac.installed_versions(WATCH, PHONE, ID)
            self.assertEqual(read.call_count, 1)
            self.assertEqual({r['status'] for r in results.values()}, {'UNKNOWN'})

    def test_unavailable_or_unlisted_watch_does_not_hide_verified_iphone(self):
        for watch, verdict in [
            ([], 'NOT_LISTED'),
            (subprocess.TimeoutExpired(['private'], 60), 'UNKNOWN'),
            (OSError('private'), 'UNKNOWN'),
            ([app('iPhone')], 'UNKNOWN'),
            ([app('Watch')] * 2, 'UNKNOWN'),
            ([{**app('Watch'), 'appClip': True}], 'UNKNOWN'),
            ([{**app('Watch'), 'bundleVersion': None}], 'UNKNOWN'),
            ([{**app('Watch'), 'version': 'private'}], 'UNKNOWN'),
            ([{**app('Watch'), 'version': '88.1'}], 'DIFFERENT_VERSION'),
        ]:
            with self.subTest(verdict=verdict), patch.object(mac, 'device_rows', side_effect=[INVENTORY, [app('iPhone')], watch]):
                results = mac.installed_versions(PHONE, WATCH, ID)
                self.assertEqual(results['iPhone']['status'], 'MATCHING_VERSION')
                self.assertEqual(results['Watch']['status'], verdict)
                self.assertNotIn('private', json.dumps(results))

    def test_missing_device_does_not_query_a_different_device(self):
        with patch.object(mac, 'device_rows', side_effect=[INVENTORY[1:], [app('Watch')]]) as read:
            report = mac.installed_versions(PHONE, WATCH, ID)
        self.assertEqual(report['iPhone']['status'], 'UNKNOWN')
        self.assertEqual(report['Watch']['status'], 'MATCHING_VERSION')
        self.assertEqual(read.call_count, 2)

    def test_bad_devicectl_json_or_failure_never_counts_as_empty_or_success(self):
        for payload in ['private', 'null', '{"info":{},"result":{"devices":[]}}',
                        '{"info":{"outcome":"success"},"result":{"devices":[null]}}',
                        '{"info":{"outcome":"failed"},"result":{"devices":[]}}']:
            def write(command, **kwargs):
                Path(command[-1]).write_text(payload, encoding='utf-8')

            with patch.object(mac.subprocess, 'run', side_effect=write) as read:
                result = mac.installed_versions(PHONE, None, ID)
                self.assertEqual(read.call_count, 1)
                self.assertEqual(result['iPhone']['status'], 'UNKNOWN')
                self.assertNotIn('private', json.dumps(result))
                self.assertNotIn('Watch', result)

    def test_non_mac_refuses_to_guess_or_start_any_commands(self):
        args = argparse.Namespace(mode='installed-versions', iphone=PHONE, watch=None, bundle_id=ID)
        with patch.object(mac.platform, 'system', return_value='Windows'), \
             patch.object(mac.subprocess, 'run', side_effect=AssertionError()), contextlib.redirect_stderr(io.StringIO()):
            self.assertEqual(2, mac.run(args))

    def test_launch_success_is_separate_from_read_back(self):
        for rows, verified in [([app('iPhone')], True), ([app('iPhone', '2')], False), ([], False)]:
            report = {}
            with patch.object(mac, 'device_rows', side_effect=[INVENTORY, rows]), contextlib.redirect_stderr(io.StringIO()):
                self.assertEqual(mac.check_installed_phone(report, PHONE, ID), 0 if verified else 2)
            self.assertEqual(report['status'], 'INSTALL_LAUNCH_VERSION_CONFIRMED' if verified
                             else 'INSTALL_LAUNCH_SUCCEEDED_VERSION_UNCONFIRMED')


class PackageChecks(unittest.TestCase):
    def test_phone_metadata_must_agree_with_checked_out_version(self):
        expected = mac.remote_versions()['iPhone']
        metadata = {'CFBundleShortVersionString': expected['version'], 'CFBundleVersion': expected['build']}
        mac.check_phone_release(metadata)
        for invalid in [{}, {**metadata, 'CFBundleVersion': '2'}, {**metadata, 'CFBundleShortVersionString': '9.0'}]:
            with self.assertRaises(ValueError):
                mac.check_phone_release(invalid)

    def test_watch_versions_must_not_disagree_across_configurations(self):
        with tempfile.TemporaryDirectory() as temp, patch.object(mac, 'REPO', Path(temp)):
            pubspec = mac.REPO / 'phone/pubspec.yaml'
            pubspec.parent.mkdir()
            pubspec.write_text('version: 0.2.1+13\n')
            project = mac.REPO / 'apple/DXRemoteWatch.xcodeproj/project.pbxproj'
            project.parent.mkdir(parents=True)
            project.write_text('MARKETING_VERSION = 0.2.1;\nCURRENT_PROJECT_VERSION = 17;\nCURRENT_PROJECT_VERSION = 16;')
            with self.assertRaisesRegex(ValueError, 'CURRENT_PROJECT_VERSION'):
                mac.remote_versions()
            project.write_text('MARKETING_VERSION = 0.2.1;\nCURRENT_PROJECT_VERSION = 17;')
            self.assertEqual(mac.remote_versions(), {'iPhone': {'version': '0.2.1', 'build': '13'},
                                                     'Watch': {'version': '0.2.1', 'build': '17'}})

    def test_watch_app_launcher_and_companion_association_checked_together(self):
        release = mac.remote_versions()['Watch']
        watch = dict(CFBundleExecutable='DXRemoteWatch', CFBundleIdentifier=ID + '.watchkitapp',
                     CFBundlePackageType='APPL', CFBundleVersion=release['build'], DTPlatformName='watchos',
                     CFBundleShortVersionString=release['version'], WKCompanionAppBundleIdentifier=ID,
                     WKRunsIndependentlyOfCompanionApp=True)
        launcher = dict(CFBundleExecutable='DXWatchLauncher', CFBundleIdentifier=ID + '.watchkitapp.launcher',
                        CFBundlePackageType='XPC!', CFBundleVersion=release['build'], DTPlatformName='watchos',
                        CFBundleShortVersionString=release['version'],
                        NSExtension={'NSExtensionPointIdentifier': 'com.apple.widgetkit-extension'})
        with tempfile.TemporaryDirectory() as temp:
            folder = Path(temp)
            extension = folder / 'PlugIns/DXWatchLauncher.appex'
            extension.mkdir(parents=True)
            for path, info in [(folder, watch), (extension, launcher)]:
                (path / 'Info.plist').write_bytes(plistlib.dumps(info, fmt=plistlib.FMT_BINARY))
                binary = path / info['CFBundleExecutable']
                binary.write_bytes(b'fixture')
                binary.chmod(0o755)
            result = mac.validate_watch_package(folder, ID)
            self.assertEqual(result['build'], release['build'])
            for path, info in [(folder, watch), (extension, launcher)]:
                for key in info:
                    with self.subTest(key=key, target=info['CFBundleExecutable']):
                        (path / 'Info.plist').write_bytes(plistlib.dumps({k: v for k, v in info.items() if k != key}))
                        with self.assertRaises(ValueError):
                            mac.validate_watch_package(folder, ID)
                (path / 'Info.plist').write_bytes(plistlib.dumps(info))
            (extension / 'DXWatchLauncher').write_bytes(b'')
            with self.assertRaisesRegex(ValueError, 'DXWatchLauncher'):
                mac.validate_watch_package(folder, ID)


if __name__ == '__main__':
    unittest.main()
