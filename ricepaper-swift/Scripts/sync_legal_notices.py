#!/usr/bin/env python3
"""Create small, readable offline notices from the maintained Markdown sources."""
import re
import shutil
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def render(text):
    text = re.sub(r'^#{1,6}\s+', '', text, flags=re.MULTILINE)
    text = re.sub(r'\[([^\]]+)\]\(([^)]+)\)', r'\1 (\2)', text)
    return text.replace('`', '').replace('**', '')


def main():
    output = ROOT / 'RicePaper/Resources/Legal'
    output.mkdir(parents=True, exist_ok=True)
    for source, destination in [('privacy-policy.md', 'PrivacyPolicy.txt'),
                                ('third-party-notices.md', 'ThirdPartyNotices.txt')]:
        (output / destination).write_text(render((ROOT / source).read_text()), encoding='utf-8')
    shutil.copyfile(ROOT / 'Data/Licenses/CC-BY-SA-4.0.txt', output / 'CC-BY-SA-4.0.txt')


if __name__ == '__main__':
    main()
