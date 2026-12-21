"""Private transfer tests use tiny synthetic payloads and disposable keys."""
import base64
import json
import os
from pathlib import Path
import plistlib
import runpy
import subprocess
import tempfile
import unittest
from unittest.mock import patch
import zipfile

transfer = runpy.run_path(str(Path(__file__).with_name('iphone-transfer.py')))
SHA = 'a' * 40


class PrivateTransferTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory()
        cls.addClassCleanup(cls.tmp.cleanup)
        cls.root = Path(cls.tmp.name)
        cls.local = cls.root / 'keys'
        cls.public = transfer['recipient'](cls.local)
        cls.app = cls.root / 'Runner.app'
        cls.app.mkdir()
        cls.info = dict(CFBundleExecutable='Runner', CFBundleIdentifier='org.dx340.remote.ios',
                        DTPlatformName='iphoneos', CFBundleSupportedPlatforms=['iPhoneOS'],
                        NSBluetoothAlwaysUsageDescription='Control player', UIBackgroundModes=['bluetooth-central'],
                        CFBundleVersion='2', CFBundleShortVersionString='0.2.0', NSSupportsLiveActivities=True)
        (cls.app / 'Info.plist').write_bytes(plistlib.dumps(cls.info))
        extension = cls.app / 'PlugIns/LyricsLive.appex'
        extension.mkdir(parents=True)
        (extension / 'Info.plist').write_bytes(plistlib.dumps({
            **cls.info, 'CFBundleIdentifier': 'org.dx340.remote.ios.LyricsLive', 'CFBundleExecutable': 'LyricsLive',
            'CFBundlePackageType': 'XPC!', 'NSExtension': {'NSExtensionPointIdentifier': 'com.apple.widgetkit-extension'}
        }))
        for name in transfer['BINARIES']:
            path = cls.app / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(b'example')
            path.chmod(0o755)
        cls.source = cls.root / 'encrypted'
        # Windows chmod cannot represent POSIX executable bits. Model the Mac
        # builder's metadata only on the synthetic binaries.
        original = zipfile.ZipInfo.from_file
        def from_file(filename, arcname, **kwargs):
            entry = original(filename, arcname, **kwargs)
            if os.name == 'nt' and Path(filename).relative_to(cls.app).as_posix() in transfer['BINARIES']:
                entry.create_system = 3
                entry.external_attr |= 0o111 << 16
            return entry
        cls.executable = staticmethod(from_file)
        with patch.object(zipfile.ZipInfo, 'from_file', side_effect=from_file):
            transfer['encrypt'](cls.app, cls.public, SHA, cls.source)

    def test_release_check_validates_then_discards_unsigned_package(self):
        widget = transfer['MAC']['verify_lyrics_plugin'](self.app)
        verify = transfer['verify_device']
        files = set(self.root.iterdir())
        with patch.dict(verify.__globals__, check_build=lambda: (self.app, SHA, widget)), \
                patch.object(zipfile.ZipInfo, 'from_file', side_effect=self.executable), \
                patch.object(tempfile, 'tempdir', str(self.root)):
            result = verify()
        self.assertEqual(set(self.root.iterdir()), files)
        self.assertEqual(set(result), {'commit', 'target', 'platform', 'architecture', 'signed',
                                       'bundle', 'liveLyricsExtension', 'physicalDevice'})
        self.assertEqual(result['commit'], SHA)
        self.assertEqual(result['liveLyricsExtension']['CFBundleIdentifier'],
                         result['bundle']['CFBundleIdentifier'] + '.LyricsLive')
        self.assertFalse(result['signed'])
        self.assertEqual(result['physicalDevice'], 'NOT TESTED')

    def test_release_check_rejects_wrong_platform_or_extension_version(self):
        app = self.root / 'bad.app'
        info = app / 'PlugIns/LyricsLive.appex/Info.plist'
        info.parent.mkdir(parents=True)
        (app / 'Info.plist').write_bytes((self.app / 'Info.plist').read_bytes())
        original = plistlib.loads((self.app / 'PlugIns/LyricsLive.appex/Info.plist').read_bytes())
        for index, changes in enumerate([dict(DTPlatformName='iphonesimulator'), dict(CFBundleVersion='3')]):
            info.write_bytes(plistlib.dumps({**original, **changes}))
            with self.assertRaisesRegex(ValueError, 'Live Lyrics'):
                transfer['write_payload'](app, self.root / f'wrong-extension-{index}.ipa')

    def test_recipient_must_contain_exactly_one_der_certificate(self):
        path = self.root / 'validated.pem'
        original = (self.local / 'recipient.der').read_bytes()
        self.assertEqual(transfer['certificate'](self.public, path), transfer['sha'](original))
        path.unlink()
        # OpenSSL accepts valid DER followed by unrelated bytes. Do not use
        # such input or leave a validated certificate behind.
        for extra in [b'\r\n\x1a', original]:
            appended = base64.b64encode(original + extra).decode('ascii')
            with self.assertRaisesRegex(ValueError, 'certificate contents'):
                transfer['certificate'](appended, path)
            self.assertFalse(path.exists())

    def test_local_roundtrip_no_plaintext_exported(self):
        self.assertEqual({f.name for f in self.source.iterdir()}, {'receipt.json', 'DX340Remote.ipa.cms'})
        result = transfer['decrypt'](self.source, self.local, SHA, self.root / 'received')
        with zipfile.ZipFile(result) as package:
            self.assertEqual(package.read('Payload/Runner.app/Runner'), b'example')
        self.assertFalse(zipfile.is_zipfile(self.source / transfer['ARCHIVE']))

    def test_wrong_commit_or_recipient_or_reused_key_path(self):
        with self.assertRaises(FileExistsError):
            transfer['recipient'](self.local)
        with self.assertRaises(ValueError):
            transfer['decrypt'](self.source, self.local, 'b' * 40, self.root / 'wrong')
        wrong = self.root / 'wrong-key'
        wrong.mkdir()
        (wrong / 'recipient.der').write_bytes(b'other')
        with self.assertRaises(ValueError):
            transfer['decrypt'](self.source, wrong, SHA, self.root / 'wrong')
        self.assertFalse((self.root / 'wrong').exists())

    def test_even_rehashed_tampered_ciphertext_fails_before_export(self):
        damaged = self.root / 'damaged'
        damaged.mkdir()
        data = bytearray((self.source / transfer['ARCHIVE']).read_bytes())
        data[-1] ^= 1
        (damaged / transfer['ARCHIVE']).write_bytes(data)
        receipt = json.loads((self.source / 'receipt.json').read_text())
        receipt['encryptedSha256'] = transfer['sha'](data)
        (damaged / 'receipt.json').write_text(json.dumps(receipt))
        output = self.root / 'bad-output'
        with self.assertRaises(subprocess.CalledProcessError):
            transfer['decrypt'](damaged, self.local, SHA, output)
        self.assertFalse(list(output.iterdir()))

    def test_reject_simulator_wrong_bundle_or_missing_bluetooth(self):
        for index, fields in enumerate([dict(DTPlatformName='iphonesimulator'),
                                        dict(CFBundleIdentifier='other.app'),
                                        dict(UIBackgroundModes=[]),
                                        dict(NSBluetoothAlwaysUsageDescription='')]):
            path = self.root / f'bad-{index}.ipa'
            with zipfile.ZipFile(path, 'w') as z:
                entry = zipfile.ZipInfo('Payload/Runner.app/Info.plist')
                entry.external_attr = 0o100644 << 16
                z.writestr(entry, plistlib.dumps({**self.info, **fields}))
            with self.assertRaisesRegex(ValueError, 'Bluetooth remote'):
                transfer['validate_ipa'](path)

    def test_reject_paths_and_embedded_provisioning(self):
        for index, path in enumerate(['Payload/Runner.app/../bad', 'Payload/Runner.app/embedded.mobileprovision',
                                      'Payload/Other.app/Runner', 'private.pem']):
            archive = self.root / f'bad-path-{index}.ipa'
            with zipfile.ZipFile(archive, 'w') as z:
                z.writestr(path, b'test')
            with self.assertRaises(ValueError):
                transfer['validate_ipa'](archive)


if __name__ == '__main__':
    unittest.main()
