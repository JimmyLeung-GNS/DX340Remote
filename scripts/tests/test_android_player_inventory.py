"""Synthetic device and parser checks. No ADB calls or Bluetooth results."""
import importlib.util
import json
from pathlib import Path
import subprocess
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location('inventory', ROOT / 'scripts/android-player-inventory.py')
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)

DEVICES = """List of devices attached
privateSerial       device product:player model:DX340 device:foo transport_id:12
other               device product:test model:Test_Fixture device:bar transport_id:1
emulator-5554       device model:Android transport_id:3
192.0.2.3:5555      device model:Network transport_id:4
adb-device._adb-tls-connect._tcp device model:Wireless transport_id:5
another             unauthorized transport_id:6
ignored             offline transport_id:7
"""
PROPS = {'ro.product.manufacturer': 'iBasso', 'ro.product.model': 'DX340',
         'ro.build.display.id': 'eng.iBasso.20260812.181952', 'ro.build.version.release': '13',
         'ro.build.version.sdk': '33', 'sys.usb.state': 'mtp,adb', 'sys.usb.config': 'adb'}
USB = """USB MANAGER STATE (dumpsys usb):
  device_manager={
    handler={
      current_functions_applied=true
      connected=true
      configured=true
      kernel_state=CONFIGURED
    }
  }
  USB Event Log=connected=true
"""
FEATURES = 'feature:reqGlEsVersion=0x30002\nfeature:android.hardware.bluetooth_le\n'
APPS = {'com.ibasso.music': ('4.1.37', 240), 'com.apple.android.music': ('7.1.0', 1635),
        'org.dx340.remote.host': ('0.1.0', 1)}


class Fake:
    def __init__(self):
        self.props = dict(PROPS)
        self.apps = dict(APPS)
        self.features = FEATURES
        self.disabled = set()
        self.calls = []
        self.devices = DEVICES
        self.user = '0'
        self.usb = USB

    def __call__(self, *args):
        self.calls.append(args)
        if args == ('devices', '-l'):
            return self.devices
        assert args[:3] == ('-t', '12', 'shell'), args
        command = args[3:]
        if command[0] == 'getprop':
            return self.props[command[1]]
        if command == ('dumpsys', 'usb'):
            return self.usb
        if command == ('pm', 'list', 'features'):
            return self.features
        if command == ('am', 'get-current-user'):
            return self.user
        if command[:4] == ('pm', 'list', 'packages', '--show-versioncode'):
            flag, *rest = command[4:]
            if flag == '-e':
                enabled = True
            else:
                enabled = False
                rest.insert(0, flag)
            assert rest[:-1] == ['--user', self.user]
            package = rest[-1]
            assert package in APPS
            if package not in self.apps or enabled and package in self.disabled:
                return 'package:' + package + '.extra versionCode:23'
            return f'package:{package} versionCode:{self.apps[package][1]}'
        if command[:2] == ('dumpsys', 'package'):
            package = command[2]
            name, code = self.apps[package]
            return (f'Packages:\n  Package [{package}] (abc):\n    versionCode={code} minSdk=28\n'
                    f'    versionName={name}\n    dataDir=/private/ignore\nHidden system packages:\n'
                    f'  Package [{package}] (old):\n    versionCode=12\n    versionName=0.0\n')
        raise AssertionError(args)


class Inventory(unittest.TestCase):
    def setUp(self):
        self.shell = Fake()

    def report(self):
        return m.inspect(self.shell, 12)

    def test_lists_only_selectable_devices_without_serial_or_automatic_probe(self):
        items = m.candidates(DEVICES)
        self.assertEqual(items, {12: 'DX340', 1: 'Test Fixture'})
        for transport in (3, 4, 5, 6, 7, 8):
            with self.subTest(transport=transport), self.assertRaises(m.InventoryError):
                m.inspect(self.shell, transport)
        self.assertEqual(set(self.shell.calls), {('devices', '-l')})

    def test_duplicate_id_ambiguous_or_wrong_device_not_accepted(self):
        self.shell.devices += 'other device model:Other transport_id:12\n'
        with self.assertRaises(m.InventoryError):
            self.report()
        self.shell.devices = DEVICES
        self.shell.props['ro.product.model'] = 'Replacement'
        with self.assertRaises(m.InventoryError):
            self.report()

    def test_no_adb_usb_interface_or_transport_switch_during_read(self):
        self.shell.props['sys.usb.state'] = 'charging'
        with self.assertRaises(m.InventoryError):
            self.report()
        self.shell.props['sys.usb.state'] = 'adb'
        self.shell.calls.clear()
        def changed(*args):
            if args == ('devices', '-l') and self.shell.calls:
                return DEVICES.replace('privateSerial', 'differentSerial')
            return self.shell(*args)
        with self.assertRaises(m.InventoryError):
            m.inspect(changed, 12)

    def test_without_usb_state_use_current_handler_twice(self):
        self.shell.props['sys.usb.state'] = ''
        self.assertEqual(self.report()['minimumRequirements'], 'met')
        self.assertEqual(self.shell.calls.count(('-t', '12', 'shell', 'dumpsys', 'usb')), 2)

    def test_configuration_or_event_history_is_not_a_live_usb_link(self):
        self.shell.props['sys.usb.state'] = ''
        for text in ('', 'permission denied', USB.replace('configured=true', 'configured=false'),
                     USB.replace('current_functions_applied=true', 'current_functions_applied=false'),
                     USB.replace('connected=true', 'host_connected=true', 1),
                     USB.replace('kernel_state=CONFIGURED', 'kernel_state=DISCONNECTED'),
                     USB.replace('handler={', 'not_handler={'), USB.replace('device_manager={', 'log={'),
                     USB.replace('connected=true', 'connected=false', 1) + '  connected=true\n'):
            self.shell.usb = text
            with self.subTest(text=text), self.assertRaises(m.InventoryError):
                self.report()
        self.shell.usb = USB
        self.shell.props['sys.usb.config'] = 'mtp'
        with self.assertRaises(m.InventoryError):
            self.report()

    def test_report_is_prerequisites_only(self):
        report = self.report()
        self.assertEqual(report['minimumRequirements'], 'met')
        self.assertEqual(report['player']['api'], 33)
        self.assertEqual(report['player']['firmware'], PROPS['ro.build.display.id'])
        self.assertEqual(report['applications']['mango']['assistedVersion'], 'matches')
        self.assertEqual(report['applications']['appleMusic']['assistedVersion'], 'matches')
        self.assertEqual(report['applications']['companion']['state'], 'enabled')
        self.assertNotIn('assistedVersion', report['applications']['companion'])
        self.assertIn('blePeripheral', report['physicalChecks'])
        self.assertEqual(set(report['physicalChecks'].values()), {'not tested'})
        for private in ('privateSerial', 'extra', 'transport_id', 'dataDir', 'versionName=0.0', '/private/'):
            self.assertNotIn(private, json.dumps(report))

    def test_active_user_and_enabled_filter(self):
        self.shell.user = '10'
        self.shell.disabled.add('com.ibasso.music')
        self.shell.apps.pop('com.apple.android.music')
        self.shell.apps.pop('org.dx340.remote.host')
        apps = self.report()['applications']
        self.assertEqual(apps['mango']['state'], 'disabled')
        self.assertEqual(apps['mango']['assistedVersion'], 'matches')
        self.assertEqual(apps['appleMusic'], {'state': 'absent'})
        self.assertEqual(apps['companion'], {'state': 'absent'})

    def test_package_and_code_have_to_match_together(self):
        for name, code, outcome in (('6.5.3', 1599, 'matches'), ('6.5.3', 1635, 'unverified'),
                                    ('7.1.0', 1599, 'unverified'), ('7.1.1', 1635, 'unverified')):
            with self.subTest(name=name, code=code):
                self.shell.apps['com.apple.android.music'] = (name, code)
                item = self.report()['applications']['appleMusic']
                self.assertEqual(item['assistedVersion'], outcome)
        self.shell.apps['com.ibasso.music'] = ('4.1.37', 241)
        self.assertEqual(self.report()['applications']['mango']['assistedVersion'], 'unverified')

    def test_api_and_ble_are_independent_of_sources(self):
        self.shell.apps.clear()
        self.assertEqual(self.report()['minimumRequirements'], 'met')
        self.shell.props['ro.build.version.sdk'] = '30'
        self.assertEqual(self.report()['minimumRequirements'], 'blocked')
        self.shell.props['ro.build.version.sdk'] = '31'
        self.shell.features = 'feature:android.hardware.bluetooth_le_audio\nfeature:android.hardware.bluetooth'
        self.assertEqual(self.report()['minimumRequirements'], 'blocked')
        self.shell.features += '\nfeature:android.hardware.bluetooth_le=1'
        self.assertEqual(self.report()['minimumRequirements'], 'met')

    def test_bad_feature_list_or_identity_is_never_success(self):
        for bad in ('', 'Permission denied', FEATURES + 'Error: unavailable'):
            with self.subTest(bad=bad), self.assertRaises(m.InventoryError):
                self.shell.features = bad
                self.report()
        self.shell.features = FEATURES
        for key, bad in (('ro.build.version.sdk', 'api33'), ('ro.product.model', 'DX340\nprivate'),
                         ('ro.build.display.id', 'x\nserial:no'), ('ro.build.version.sdk', '0')):
            self.shell.props = dict(PROPS, **{key: bad})
            with self.subTest(key=key), self.assertRaises(m.InventoryError):
                self.report()

    def test_inconsistent_package_or_incomplete_lookups_abort(self):
        for broken in ('Error: package not found', 'package:com.ibasso.music versionCode:240\n'
                       'package:com.ibasso.music versionCode:240', 'package:com.ibasso.music versionCode:244'):
            def partial(*args):
                if args[-1] == 'com.ibasso.music' and 'list' in args:
                    return broken
                return self.shell(*args)
            with self.subTest(broken=broken), self.assertRaises(m.InventoryError):
                m.inspect(partial, 12)

    def test_read_error_redacts_inputs_and_raw_adb_output(self):
        for issue in (subprocess.TimeoutExpired('sensitive', 1), OSError('sensitive'),
                      subprocess.CalledProcessError(1, 'sensitive', stderr='sensitive')):
            with patch.object(m.subprocess, 'run', side_effect=issue):
                with self.assertRaises(m.InventoryError) as caught:
                    m.reader('sensitive')('devices', '-l')
                self.assertNotIn('sensitive', str(caught.exception))

    def test_locked_to_repository_build_floor_and_known_assisted_versions(self):
        host = ROOT / 'android/host-app'
        build = (host / 'build.gradle.kts').read_text(encoding='utf8')
        self.assertIn(f'minSdk = {m.MIN_API};', build)
        config = (host / 'src/main/kotlin/org/dx340/remote/host/AssistedSource.kt').read_text(encoding='utf8')
        for app, pairs in m.ASSISTED.items():
            for name, code in pairs:
                self.assertIn(f'"{name}"', config, app)
                self.assertIn(f'{code}L', config, app)


if __name__ == '__main__':
    unittest.main()
