# Local QA checkpoint and implementation handoff

Date: 2026-12-11. Host: Apple M4 Pro, 24 GB RAM, macOS 15.7.1, Xcode 16.0. No hardware identifiers are included.

## Executed checkpoint

- 50 Swift XCTest cases passed; log: `swift-tests.log`.
- Three Python CSV/list parser tests passed.
- Native renderer generated 15 fixtures in `render-fixtures/`. The nine-anchor contact sheet, long Japanese/English cases at text scales 0.5/1.0 and backing scales 1x/2x, and blank all-hidden output were inspected.
- Layout tests cover 800×500, 1440×900, and 3840×2160 bounds, preserving six enabled fields and preventing overlap/out-of-bounds frames. Long fields are line-limited and ellipsized. Short right-anchored text uses its measured width.
- Repository/transport tests use local stub responses, not internet queries. They cover offline misses with zero provider calls, invalid installed data failing closed, cache relaunch, clearing during in-flight lookup, cancellation, HTTP/MIME/size errors, completed-but-invalid XML, truncated downloads, index cancellation, SQLite-full behavior, failed replacement, old readers, and removal.
- Native index build profile: 6.29 seconds elapsed, 196,313,088-byte maximum RSS, 185,500,344-byte peak footprint, zero swaps on this host. This measures indexing only, not long-running UI resource use.
- Both release configurations and the development Release target built locally at the checkpoint. Signing remains ad-hoc; user confirms distribution certificates are not ready.

The cache-test failure discovered at the start was a test-clock mistake: a newly inserted negative record was timestamped older than the records already in a full LRU cache. The test now uses increasing timestamps and unwraps the expected record safely.

## Changes after that checkpoint

The user explicitly took over further testing/validation and asked the agent to focus on implementation. No subsequent test/build/validation is claimed for:

- Light/dark/backed text style controls and persistence.
- Back-up-and-reset recovery for unreadable settings, preserving wallpaper recovery/downloads/system login items.
- Production naming (`WallpaperService`) and the package's `RicePaperCore` name/imports.
- Final notice/documentation synchronization.
- Pausing automatic image changes after application/progress-save errors, with explicit manual retry/resume.

The included full CC BY-SA 4.0 license was fetched successfully. The separate EDRDG documentation fetch and end-to-end QA-script run were declined; the official EDRDG link remains available, and those operations were not retried. The existing 50-test log is genuine but predates the final handoff changes/module rename.

## Reproducing fixtures

From the repository root, when ready to validate:

```sh
xcrun swiftc -swift-version 5 -O -module-cache-path /tmp/ricepaper-pipeline-module-cache \
  ricepaper-swift/RicePaperCore/*.swift \
  ricepaper-swift/RicePaper/Rendering/OverlayContentView.swift \
  ricepaper-swift/Tools/Rendering/RenderFixtures.swift -lsqlite3 -o /tmp/ricepaper-render-fixtures-tool
/tmp/ricepaper-render-fixtures-tool /tmp/ricepaper-render-fixtures
```

`../Scripts/validate_local.py` documents a one-command tests/builds/bundle-audit run; `--plan` prints its commands. The runner was not completed end to end. User validation now owns new appearance/reset behavior, installer UI, login/Dock behavior, keyboard/VoiceOver, real displays/Spaces/sleep/reconnects, oldest-OS evidence, and long-running UI use. Signing/notarization/store distribution remains deferred by the user.


## Publishing layout reorganization

Source code now lives in `RicePaper/` and `RicePaperCore/`, with tests in `RicePaperTests/` and support tools in `Tools/`. The single project is `RicePaper.xcodeproj`; package/test commands use the root `Package.swift`. Earlier log paths and module names are historical evidence and were not rewritten. No new test/build/runtime result is claimed for the reorganization.
