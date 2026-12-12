# JMdict source snapshot

Copied on 2026-12-11 from the user-provided local file:
`/Users/mremo/code/japanese-code-projects/shiritori/apps/data-pipeline/src/common/jmdict/data/JMdict_e`

- Size: 61,415,643 bytes
- SHA-256: `ece199c110ea08cd644d1e35ac23c302933a8585fbecb2df5ce5f0b964e49611`
- Entry elements: 214,491
- Example elements: 0
- Snapshot header date: 2025-12-16
- Counts exclude XML comments.
- Format: UTF-8 JMdict XML with an internal DTD and named entities.

This English edition supplies dictionary entries, readings, and glosses; this snapshot contains no example elements. Use existing Core6K examples when available and omit missing examples. This source and its full derived database must not be included in the default app bundle. Publish the derived database as an optional CDN download initiated in Settings. Once installed, offline lookup must work without internet.

Treat this file as a pinned input to a reproducible release-pipeline conversion into an indexed, read-only database for CDN distribution. Do not load the whole XML on each application launch. Preserve reading/sense restrictions and entity meanings during conversion; disable external resource resolution.

Source project: [EDRDG JMdict](https://www.edrdg.org/dokuwiki/doku.php?id=start).
Data license: [EDRDG license statement](https://www.edrdg.org/edrdg/newlic.html), CC BY-SA 4.0. Release preparation must bundle the applicable license and attribution, record conversion changes, and provide the derived data under its applicable terms. This provenance note does not replace the license text.

## Provisional download endpoint

`https://pub-f490cbf60cc34de296f990cf9bb34d0e.r2.dev/dictionary/JMdict_e_1_09`

User-supplied endpoint, intended to change later. This is a direct artifact URL, not a manifest. Remote payload, encoding/compression, size, and checksum have not been verified against the local source snapshot. Keep URL and validated integrity metadata centralized in app configuration. Do not infer compatibility from the filename.

### Corrected endpoint validation — 2026-12-11

The corrected URL above returns HTTP 200 and advertises 61,415,643 bytes. A 4,096-byte range request returned HTTP 206 and matched this pinned XML source's prefix exactly. Full remote checksum remains unverified. The payload is raw XML, not an indexed database; offline installation must validate the complete download before conversion/installation.

### Installer implementation and user preference — 2026-12-11

The user explicitly waived source checksum verification. The installer uses complete byte count, expected source header, streaming XML/schema/entry validation, and SQLite structural validation instead. The historical source SHA-256 above remains provenance information; the app does not compute/compare it. The complete supplied download and pinned source were successfully indexed using the shared native converter. Indexed output is 90,238,976 bytes with 214,491 entries and 486,820 terms. See `../../Tools/Dictionary/README.md` for conversion instructions and attribution metadata. Generated data remains excluded from app bundle resources.
