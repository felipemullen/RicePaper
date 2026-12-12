# Reproducible offline dictionary pipeline

The app and conversion tool use the same streaming converter and SQLite schema. No third-party Swift dependencies are required. Build from the repository root:

```sh
xcrun swiftc -swift-version 5 -O -module-cache-path /tmp/ricepaper-pipeline-module-cache \
  ricepaper-swift/RicePaperCore/*.swift \
  ricepaper-swift/Tools/Dictionary/BuildDictionary.swift \
  -lsqlite3 -o /tmp/ricepaper-build-dictionary
/tmp/ricepaper-build-dictionary ricepaper-swift/Data/JMdict/JMdict_e /tmp/new-ricepaper-dictionary.sqlite
```

The output path must not exist. Generated databases are pipeline artifacts, never Xcode app resources. Both the downloaded source and pinned local source were converted successfully in this session. Repeated native builds produced byte-identical databases using this toolchain/SQLite version; no source checksum was computed or compared, as requested by the user.

Validated source contract: raw UTF-8 JMdict XML, 61,415,643 bytes, snapshot header 2025-12-16, 214,491 entries. Source size, expected header, XML parse completion, entry structure/count, schema, row counts, lookup structure, and SQLite quick_check are checked. Internal entities are handled by XMLParser; external entity declarations/resolution are rejected. English glosses, writings, readings, priority flags, no-kanji flags, and reading/sense restrictions are retained. Examples are absent in this source and are not fabricated.

Schema 1 stores JSON entry payloads and a covering exact-term index. Matches prefer written forms, common entries, then numeric entry ID; compatible readings and sense restrictions are applied before returning a definition. The original input word is retained. No runtime XML parsing occurs during lookup; conversion occurs once during the explicit install/reinstall operation.

Observed output: 90,238,976 bytes, 214,491 entry rows, 486,820 term rows. quick_check returned ok and query-plan inspection used the covering term index plus entry primary key. Sample written/kana queries returned expected readings; an unmatched word returned no match. Database metadata includes snapshot, schema, source byte count, attribution, license URL, and conversion notice. Binary reproducibility is scoped to the current toolchain/SQLite version, not promised across arbitrary SQLite releases.

Data attribution: JMdict, Electronic Dictionary Research and Development Group, CC BY-SA 4.0. Selection/indexing/JSON formatting and local romaji conversion are Rice Paper transformations. See [EDRDG license statement](https://www.edrdg.org/edrdg/newlic.html) and [source provenance](../../Data/JMdict/README.md). Preserve these metadata/attribution terms when publishing a derived database.
