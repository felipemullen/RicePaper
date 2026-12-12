#!/usr/bin/env python3
"""Normalize user-authored legacy content; no third-party packages or JMdict input."""
import csv
import hashlib
import io
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'Data/Content/Source'
PORT_ROOT = ROOT
OUTPUT = PORT_ROOT / 'RicePaper/Resources'
AUDIT = PORT_ROOT / 'Data/Content/content-audit.json'
NAMES = {
    'MostFrequent100': '100 Most Frequent', 'MostFrequent1000': '1000 Most Frequent',
    'HeisigRTK': 'Heisig RTK', 'Core6K': 'Core 6K',
    **{f'JLPTN{i}': f'JLPT N{i}' for i in range(1, 6)},
}


def parse_csv(text):
    rows = list(csv.reader(io.StringIO(text.lstrip('\ufeff'), newline=''), strict=True))
    entries = []
    seen = set()
    for number, row in enumerate(rows, 1):
        if not row or not any(field.strip() for field in row):
            continue
        if len(row) != 6 or not all(field.strip() for field in row):
            raise ValueError(f'CSV record {number}: expected six nonempty fields')
        word, reading, romaji, definition, japanese, english = (field.strip() for field in row)
        if word in seen:
            raise ValueError(f'CSV record {number}: duplicate headword {word!r}')
        seen.add(word)
        entries.append(dict(word=word, reading=reading, romaji=romaji, definition=definition,
                            japaneseSentence=japanese, englishSentence=english))
    return entries


def parse_list(text):
    # Preserve first occurrence and original order; blanks/BOM are not words.
    return list(dict.fromkeys(line.strip() for line in text.lstrip('\ufeff').splitlines() if line.strip()))


def main():
    inputs = [SOURCE / 'core6k.csv', *sorted((SOURCE / 'WordLists').glob('*.list'))]
    entries = parse_csv(inputs[0].read_text(encoding='utf-8-sig'))
    lists = [dict(id=path.stem, name=NAMES[path.stem], words=parse_list(path.read_text(encoding='utf-8-sig')))
             for path in inputs[1:]]
    if any(not item['words'] for item in lists):
        raise ValueError('Empty bundled word list')
    document = dict(version=1, lists=lists, vocabulary=entries)
    report = dict(source='User-authored legacy RicePaper.Lib/Content',
                  policy='UTF-8 BOM removed; CSV parsed with quoting; six nonempty fields required; duplicate headwords rejected; list blanks/duplicates removed preserving order.',
                  vocabularyRecords=len(entries),
                  listCounts={item['id']: len(item['words']) for item in lists},
                  sourceSHA256={str(path.relative_to(ROOT)): hashlib.sha256(path.read_bytes()).hexdigest() for path in inputs})
    OUTPUT.mkdir(parents=True, exist_ok=True)
    AUDIT.parent.mkdir(parents=True, exist_ok=True)
    for destination, data in [(OUTPUT / 'content.json', document), (AUDIT, report)]:
        destination.write_text(json.dumps(data, ensure_ascii=False, sort_keys=True, indent=2) + '\n', encoding='utf-8')
    print(json.dumps({'vocabularyRecords': len(entries), 'listCounts': report['listCounts']}))


if __name__ == '__main__':
    main()
