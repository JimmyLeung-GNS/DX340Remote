#!/usr/bin/env python3
"""Keep the unsigned iPhone device build private on the way to a local signer."""
import argparse
import base64
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import plistlib
import re
import runpy
import stat
import subprocess
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]
MAC = runpy.run_path(str(ROOT / 'scripts/mac-iphone-tests.py'))
LOCAL = ROOT / 'work/iphone-transfer'
ARCHIVE = 'DX340Remote.ipa.cms'
PREFIX = 'Payload/Runner.app/'
BINARIES = ('Runner', 'Frameworks/App.framework/App', 'Frameworks/Flutter.framework/Flutter',
            MAC['LYRICS_PLUGIN'] + 'LyricsLive')


def sha(data):
    return hashlib.sha256(data).hexdigest()


def openssl(*args):
    return subprocess.run([os.environ.get('OPENSSL', 'openssl'), *args], stdin=subprocess.DEVNULL,
                          stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=True).stdout


def recipient(local):
    """Only print the public certificate. Keep the throwaway key under ignored work/."""
    local.mkdir(mode=0o700, parents=True, exist_ok=False)
    key = local / 'local.pem'
    with tempfile.TemporaryDirectory(dir=local) as work:
        config = Path(work) / 'request.cnf'
        config.write_text('[req]\ndistinguished_name=dn\nprompt=no\n[dn]\nCN=DX340 Local Transfer\n')
        der_path = Path(work) / 'public.der'
        openssl('req', '-x509', '-newkey', 'rsa:3072', '-noenc', '-keyout', key,
                '-config', config, '-days', '7', '-sha256', '-outform', 'DER', '-out', der_path)
        der = der_path.read_bytes()
    key.chmod(0o600)
    (local / 'recipient.der').write_bytes(der)
    return base64.b64encode(der).decode('ascii')


def certificate(encoded, path):
    if not 1 <= len(encoded) <= 8192:
        raise ValueError('Provide one Base64 public certificate from the recipient command.')
    der = base64.b64decode(encoded, validate=True)
    # Some Windows OpenSSL builds handle stdin as text even with -inform DER.
    # Binary files preserve every byte, including Ctrl-Z and CRLF.
    with tempfile.TemporaryDirectory(dir=path.parent) as temp:
        raw = Path(temp) / 'public.der'
        canonical = Path(temp) / 'checked.der'
        raw.write_bytes(der)
        openssl('x509', '-inform', 'DER', '-in', raw, '-outform', 'DER', '-out', canonical)
        if canonical.read_bytes() != der:
            raise ValueError('Unexpected certificate contents.')
        openssl('x509', '-inform', 'DER', '-in', raw, '-checkend', '0', '-noout')
        openssl('x509', '-inform', 'DER', '-in', raw, '-out', path)
    return sha(der)


def validate_ipa(ipa):
    """Inspect the zip without extracting anything on the signing PC."""
    with zipfile.ZipFile(ipa) as package:
        files = package.infolist()
        if (len(files) > 20000 or sum(f.file_size for f in files) > 512 * 1024**2
                or len({f.filename.casefold() for f in files}) != len(files)):
            raise ValueError('Invalid package size or duplicate paths.')
        for item in files:
            name = item.filename
            if (not name.startswith(PREFIX) or '..' in PurePosixPath(name).parts
                    or '\\' in name or ':' in name or name.endswith('embedded.mobileprovision')
                    or not stat.S_ISREG(item.external_attr >> 16)):
                raise ValueError('Unexpected file in the unsigned package.')
        if package.testzip() is not None:
            raise ValueError('Damaged package.')
        info = plistlib.loads(package.read(PREFIX + 'Info.plist'))
        if (info.get('CFBundleIdentifier') != MAC['BUNDLE'] or info.get('CFBundleExecutable') != 'Runner'
                or info.get('DTPlatformName') != 'iphoneos'
                or info.get('CFBundleSupportedPlatforms') != ['iPhoneOS']
                or not info.get('NSBluetoothAlwaysUsageDescription')
                or 'bluetooth-central' not in info.get('UIBackgroundModes', [])):
            raise ValueError('Expected the Bluetooth remote built for iPhoneOS.')
        MAC['validate_lyrics_extension'](info, plistlib.loads(package.read(PREFIX + MAC['LYRICS_PLUGIN'] + 'Info.plist')))
        for name in BINARIES:
            binary = package.getinfo(PREFIX + name)
            if not (binary.external_attr >> 16) & 0o111 or not binary.file_size:
                raise ValueError('Missing executable bit or empty device binary.')
        return {key: info.get(key) for key in ('CFBundleIdentifier', 'CFBundleShortVersionString',
                                               'CFBundleVersion', 'DTPlatformVersion', 'MinimumOSVersion')}


def write_payload(app, ipa):
    """Use the same archive validation for a dry run and a private transfer."""
    with zipfile.ZipFile(ipa, 'x', compression=zipfile.ZIP_DEFLATED) as package:
        for path in sorted(app.rglob('*')):
            if path.is_symlink():
                raise ValueError('Unexpected symlink in device payload.')
            if path.is_file():
                package.write(path, PREFIX + path.relative_to(app).as_posix())
    return validate_ipa(ipa)


def encrypt(app, encoded, commit, output):
    if not re.fullmatch('[0-9a-f]{40}', commit):
        raise ValueError('A full source commit is required.')
    output.mkdir(mode=0o700, parents=True, exist_ok=False)
    with tempfile.TemporaryDirectory() as temp:
        cert, ipa = Path(temp) / 'public.pem', Path(temp) / 'unsigned.ipa'
        recipient_hash = certificate(encoded, cert)
        bundle = write_payload(app, ipa)
        cipher = output / ARCHIVE
        openssl('cms', '-encrypt', '-binary', '-outform', 'DER', '-aes-256-gcm',
                '-in', ipa, '-out', cipher, '-recip', cert, '-keyopt', 'rsa_padding_mode:oaep',
                '-keyopt', 'rsa_oaep_md:sha256')
        receipt = {'commit': commit, 'target': 'lib/main.dart', 'platform': 'iphoneos',
                   'signed': False, 'bundle': bundle, 'recipientSha256': recipient_hash,
                   'encryptedSha256': sha(cipher.read_bytes()), 'ipaSha256': sha(ipa.read_bytes())}
    (output / 'receipt.json').write_text(json.dumps(receipt, indent=2) + '\n', encoding='utf8')


def check_build():
    phone = ROOT / 'phone'
    app = phone / 'build/ios/iphoneos/Runner.app'
    MAC['ordinary_target'](phone / 'ios/Flutter/Generated.xcconfig', phone)
    MAC['check_phone_release'](MAC['validate_device_app'](app, MAC['BUNDLE']))
    widget = MAC['verify_lyrics_plugin'](app)
    MAC['app_contents_receipt'](app)
    for binary in BINARIES:
        subprocess.run(['xcrun', 'lipo', app / binary, '-verify_arch', 'arm64'], check=True)
    commit = subprocess.check_output(['git', 'rev-parse', 'HEAD'], text=True, cwd=ROOT).strip()
    if not re.fullmatch('[0-9a-f]{40}', commit) or commit != os.environ['GITHUB_SHA']:
        raise ValueError('Unexpected workflow checkout.')
    return app, commit, widget


def verify_device():
    """Check Release packaging on a hosted Mac without a signing or transfer key."""
    app, commit, widget = check_build()
    with tempfile.TemporaryDirectory() as work:
        bundle = write_payload(app, Path(work) / 'unsigned.ipa')
    return {'commit': commit, 'target': 'lib/main.dart', 'platform': 'iphoneos',
            'architecture': 'arm64', 'signed': False, 'bundle': bundle,
            'liveLyricsExtension': widget, 'physicalDevice': 'NOT TESTED'}


def package_device():
    app, commit, _ = check_build()
    encrypt(app, os.environ['RECIPIENT'], commit, ROOT / 'work/iphone-out')


def decrypt(source, local, commit, output):
    receipt = json.loads((source / 'receipt.json').read_text(encoding='utf8'))
    cipher = source / ARCHIVE
    if (not re.fullmatch('[0-9a-f]{40}', commit) or receipt['commit'] != commit
            or receipt['target'] != 'lib/main.dart' or receipt['platform'] != 'iphoneos'
            or receipt['signed'] is not False or sha(cipher.read_bytes()) != receipt['encryptedSha256']
            or sha((local / 'recipient.der').read_bytes()) != receipt['recipientSha256']):
        raise ValueError('Wrong build, recipient or encrypted file.')
    output.mkdir(parents=True, exist_ok=True)
    result = output / 'DX340Remote-unsigned.ipa'
    if result.exists():
        raise FileExistsError(result)
    with tempfile.TemporaryDirectory(dir=output) as temp:
        ipa = Path(temp) / 'pending.ipa'
        openssl('cms', '-decrypt', '-binary', '-inform', 'DER', '-in', cipher, '-out', ipa,
                '-inkey', local / 'local.pem')
        if sha(ipa.read_bytes()) != receipt['ipaSha256'] or validate_ipa(ipa) != receipt['bundle']:
            raise ValueError('Unsigned package does not match the receipt.')
        ipa.rename(result)
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    operations = parser.add_subparsers(dest='command', required=True)
    operations.add_parser('recipient', help='Create a local transfer key and print its public certificate.')
    operations.add_parser('verify', help='Check a hosted device build and emit metadata only.')
    operations.add_parser('package', help='Hosted Mac only, after an ordinary unsigned device build.')
    receive = operations.add_parser('open', help='Check the downloaded artifact against the trusted run commit.')
    receive.add_argument('directory', type=Path)
    receive.add_argument('commit', help='Full 40-character Git SHA from the workflow run')
    args = parser.parse_args()
    if args.command == 'recipient':
        print(recipient(LOCAL))
    elif args.command == 'verify':
        print(json.dumps(verify_device(), indent=2))
    elif args.command == 'package':
        package_device()
    else:
        print(decrypt(args.directory, LOCAL, args.commit, ROOT / 'artifacts/iphone' / args.commit))


if __name__ == '__main__':
    main()
