#!/usr/bin/env python3
"""Inspect a local app or a signed release without launching it or changing macOS state."""
import argparse
import json
import plistlib
import re
import subprocess
from pathlib import Path


def command(*args):
    result = subprocess.run(args, text=False, capture_output=True, check=True)
    return result.stdout, result.stderr


def require(condition, message):
    if not condition:
        raise ValueError(message)


def audit(app, channel, distribution):
    contents = app / 'Contents'
    info = plistlib.loads((contents / 'Info.plist').read_bytes())
    require(info.get('CFBundleIdentifier') == 'com.fathoms.RicePaper', 'Unexpected release bundle identifier')
    require(info.get('RicePaperDistributionChannel') == channel, 'Wrong channel/configuration')
    require(info.get('CFBundlePackageType') == 'APPL', 'Not a macOS app bundle')
    executable = contents / 'MacOS' / info['CFBundleExecutable']
    architecture, _ = command('lipo', '-archs', str(executable))
    require(architecture.decode().split() == ['arm64'], 'Release must contain only arm64')
    command('codesign', '--verify', '--strict', '--deep', str(app))
    # The colon form emits XML on the installed toolchain, rather than a human-readable dictionary.
    data, _ = command('codesign', '-d', '--entitlements', ':-', str(app))
    entitlements = plistlib.loads(data)
    for key in ['com.apple.security.app-sandbox', 'com.apple.security.network.client',
                'com.apple.security.files.user-selected.read-only', 'com.apple.security.files.bookmarks.app-scope']:
        require(entitlements.get(key) is True, 'Missing entitlement: ' + key)
    for key in ['com.apple.security.get-task-allow', 'com.apple.security.cs.allow-jit',
                'com.apple.security.cs.allow-unsigned-executable-memory', 'com.apple.security.cs.disable-library-validation']:
        require(not entitlements.get(key, False), 'Unexpected release entitlement: ' + key)
    _, detail_bytes = command('codesign', '-dvv', str(app))
    details = detail_bytes.decode()
    flags = re.search(r'flags=0x([0-9a-fA-F]+)', details)
    require(flags is not None and int(flags.group(1), 16) & 0x10000, 'Hardened runtime is not enabled')
    resources = contents / 'Resources'
    allowed_files = {'AppIcon.icns', 'Assets.car', 'content.json',
                     'Legal/PrivacyPolicy.txt', 'Legal/ThirdPartyNotices.txt', 'Legal/CC-BY-SA-4.0.txt'}
    resource_files = {path.relative_to(resources).as_posix() for path in resources.rglob('*') if path.is_file()}
    require(resource_files <= allowed_files,
            'Unexpected resources; full dictionary/source data must not be bundled')
    for notice in ['PrivacyPolicy.txt', 'ThirdPartyNotices.txt', 'CC-BY-SA-4.0.txt']:
        require((resources / 'Legal' / notice).is_file(), 'Missing bundled notice: ' + notice)
    require((resources / 'content.json').stat().st_size < 4 * 1024 * 1024, 'Lightweight vocabulary unexpectedly large')
    content = json.loads((resources / 'content.json').read_text())
    require(content['version'] == 1 and len(content['lists']) == 9 and len(content['vocabulary']) < 10_000,
            'Unexpected bundled vocabulary shape')
    if distribution:
        require('Signature=adhoc' not in details and 'TeamIdentifier=not set' not in details,
                'Ad-hoc signing is only suitable for local validation')
        expected = ['Authority=Developer ID Application'] if channel == 'direct' else [
            'Authority=Apple Distribution', 'Authority=3rd Party Mac Developer Application']
        require(any(authority in details for authority in expected), 'Wrong distribution certificate')
        if channel == 'direct':
            command('xcrun', 'stapler', 'validate', str(app))
            command('spctl', '--assess', '--type', 'execute', str(app))
    return {'app': str(app), 'channel': channel, 'mode': 'distribution' if distribution else 'local-structure-only',
            'bundleIdentifier': info['CFBundleIdentifier'], 'version': info['CFBundleShortVersionString'],
            'build': info['CFBundleVersion'], 'deploymentTarget': info['LSMinimumSystemVersion'],
            'architecture': 'arm64', 'vocabularyEntries': len(content['vocabulary']),
            'fullDictionaryBundled': False, 'signatureAndEntitlements': 'pass'}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('app', type=Path)
    parser.add_argument('--channel', choices=['direct', 'app-store'], required=True)
    parser.add_argument('--distribution', action='store_true', help='Require distribution signing (and notarization for direct)')
    args = parser.parse_args()
    try:
        print(json.dumps(audit(args.app.resolve(), args.channel, args.distribution), indent=2))
    except (OSError, ValueError, KeyError, plistlib.InvalidFileException, subprocess.CalledProcessError) as error:
        parser.exit(1, f'Release audit failed: {error}\n')


if __name__ == '__main__':
    main()
