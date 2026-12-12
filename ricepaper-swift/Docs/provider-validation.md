# Dictionary provider validation — 2026-12-11

## Jisho JSON endpoint

Configured centrally in `RicePaperCore/DictionaryLookup.swift`:
`https://jisho.org/api/v1/search/words`.

A live HTTPS GET for the ordinary sample word 言葉 returned HTTP 200, 6,332 bytes of JSON, `meta.status = 200`, and ten results. The first result's slug was 言葉 and reading was ことば. Response SHA-256: `06de06134e777d1836ca312eca5bb9a65be471a30d4c1d52b241121ec863baee`. Sample response is temporary validation material, not a bundled resource. No custom user list was queried during this check.

This validates sample availability/schema, not a service guarantee, every word, or runtime sandbox networking in the built app. The implementation remains replaceable and tolerates HTTP errors, no matches, invalid JSON, oversized bodies, cancellation, and timeouts. No HTML scraping or request fan-out/prefetch is implemented. Current provider operational/commercial terms still need a documented release review; the API forum/about pages could not be retrieved by the web tool in this session. Do not infer a service contract from a successful request.

Only exact written-word or reading matches are eligible, ranked by written match, common flag, then slug. Original input text is retained. Only JMdict-attributed entries are used; Wikipedia definitions and senses restricted to another writing/reading are omitted. Romaji reuses the legacy user-authored conversion table with safe handling of unknown kana. Bundled details/examples remain first priority.

Cache policy: 256 records, 30-day positive freshness, 10-minute negative freshness, stale-positive fallback on network failure/offline preference. Disk cache loading is capped at 4 MB; response bodies at 1 MB. Fresh local/cache hits do not send provider requests. One-second request spacing is a conservative implementation choice, not a published provider rate limit. HTTP 429 imposes a minimum one-minute cooldown. Requests are explicit current-word lookups; local data/cache are used first.

## Provisional offline CDN

Configured centrally as a direct artifact URL, never treated as a manifest:
`https://pub-f490cbf60cc34de296f990cf9bb34d0e.r2.dev/japanese-support-cdn/dictionary/JMdict_e_1_09`.

Both HEAD and a GET (requested range 0–1023, hard 1 MB download cap) returned HTTP 404. The server did not honor the range for its error page; the bounded GET received 27,150 bytes of error content. It is not a usable dictionary payload. No dictionary format/schema/hash/size metadata can be pinned from this error page. Do not use the error page checksum as artifact metadata or enable installation from it.

The supplied local JMdict source remains available as conversion-pipeline input. A later slice can prepare the indexed artifact locally, but a working controlled HTTPS artifact endpoint is required before completing download integration. No CDN fetch occurs in the current app.

## Validation status

Sandboxed arm64 Release build and strict signature verification pass with outgoing-network entitlement. App-level online/offline/cache/cancellation behavior remains for user verification. Four new pure parser/cache/romaji tests are added but not run; earlier test-command permission refusal remains respected. Offline installation, indexed conversion, manifest/integrity validation, and both signed distribution channels remain separate gates.

## Corrected endpoint — 2026-12-11

The user corrected the artifact URL to:
`https://pub-f490cbf60cc34de296f990cf9bb34d0e.r2.dev/dictionary/JMdict_e_1_09`.

This supersedes the missing-endpoint blocker above. HEAD returned HTTP 200 with Content-Length 61,415,643 and application/octet-stream. A range GET for bytes 0–4095 returned HTTP 206 and exactly 4,096 bytes. Those bytes match the pinned local JMdict XML source prefix byte-for-byte; the advertised total size also matches. It is raw XML, not a prebuilt indexed database or manifest. Full remote SHA-256 has not been verified; matching size/prefix is not integrity validation. The pinned local source hash remains the expected candidate, not a verified remote checksum.

App configuration and current roadmap/source documentation now use the corrected URL. Offline download/conversion/indexing and integrity validation remain implementation work; the app still performs no dictionary download automatically.

## Offline implementation and checksum preference — 2026-12-11

The user confirms previous validation finished and authorizes offline implementation, then explicitly states checksum verification is unnecessary because this is their file. Checksum validation is therefore omitted from the installer; older checksum requirements in this document/roadmap are superseded by that instruction. No source checksum was computed or compared during this slice.

The full source transfer completed with HTTP 200 and exactly 61,415,643 bytes. The native converter successfully parsed/indexed both the downloaded and pinned local source: 214,491 entries, 486,820 indexed terms, 90,238,976-byte SQLite output, quick_check ok. Repeated builds were byte-identical with the current toolchain. See `Tools/Dictionary/README.md`. This is format/index construction validation, not a source-checksum claim.

The app now supports explicit download, staging, byte-count/header/XML/schema/structure validation, local conversion, atomic replacement, cancellation/retry, installed version/usage, and removal. Installed lookup precedes online cache/provider and never sends unmatched offline words online. Startup only checks the installed database/cleans stale staging; no automatic data download/update occurs. Runtime installer/network-isolation/failure checks remain pending user validation.
