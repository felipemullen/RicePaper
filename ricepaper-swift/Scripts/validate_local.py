#!/usr/bin/env python3
"""Repeat local QA. No app launch, network fetch, login mutation, or distribution upload."""
import argparse
import json
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output', type=Path, default=Path('/tmp/ricepaper-local-qa'))
    parser.add_argument('--plan', action='store_true', help='Print the commands without executing them')
    args = parser.parse_args()
    output = args.output.resolve()
    steps = [
        ('legal', [sys.executable, str(ROOT / 'Scripts/sync_legal_notices.py')]),
        ('swift-tests', ['swift', 'test', '--package-path', str(ROOT), '--scratch-path', str(output / 'swift')]),
        ('parser-tests', [sys.executable, '-m', 'unittest', 'discover', '-s', str(ROOT / 'Tools/Content'), '-p', 'test_*.py']),
    ]
    for channel, scheme, config in [('direct', 'RicePaper-Direct', 'Release-Direct'),
                                     ('app-store', 'RicePaper-AppStore', 'Release-AppStore')]:
        derived = output / channel
        steps += [
            (channel + '-build', ['xcodebuild', '-quiet', '-project', str(ROOT / 'RicePaper.xcodeproj'), '-scheme', scheme,
                '-configuration', config, '-destination', 'platform=macOS,arch=arm64', '-derivedDataPath', str(derived),
                'CODE_SIGN_IDENTITY=-', 'CODE_SIGN_STYLE=Manual', 'DEVELOPMENT_TEAM=', 'build']),
            (channel + '-audit', [sys.executable, str(ROOT / 'Scripts/audit_release.py'),
                str(derived / 'Build/Products' / config / 'RicePaper.app'), '--channel', channel]),
        ]
    if args.plan:
        print(json.dumps(steps, indent=2))
        return
    output.mkdir(parents=True, exist_ok=True)
    results = []
    for name, command in steps:
        print(name, flush=True)
        with (output / (name + '.log')).open('w') as log:
            completed = subprocess.run(command, cwd=ROOT.parent, stdout=log, stderr=subprocess.STDOUT)
        results.append({'step': name, 'exitCode': completed.returncode, 'log': str(output / (name + '.log'))})
        (output / 'results.json').write_text(json.dumps({'mode': 'local-only', 'steps': results}, indent=2) + '\n')
        if completed.returncode:
            parser.exit(1, f'{name} failed; see {output / (name + ".log")}\n')
    print('Local QA passed. Signing, hardware, and interactive acceptance remain separate gates.')


if __name__ == '__main__':
    main()
