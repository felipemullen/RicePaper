# Overlay feasibility acceptance matrix

## User verification sign-off — 2026-12-11

The user states “verification is done” and authorizes the next implementation step. This supersedes the earlier pending runtime checks for the delivered overlay, settings/persistence, and static-wallpaper spike on the user's test setup. Detailed OS/display configurations were not supplied, so this sign-off does not establish an oldest supported OS, distribution signing, or dynamic/video/inactive-Space restoration support. Historical pending rows below describe the matrix before this sign-off. New linked-file checks remain separate.


## Build evidence — 2026-12-11

Host: Apple Silicon, macOS 15.7.1, Xcode 16.0 (16A242d), Swift 6.0 compiler in Swift 5 language mode, macOS 15.0 SDK. Release build succeeded targeting arm64/macOS 11.0. `codesign --verify --strict` passed; embedded entitlements include app sandbox. LaunchServices accepted a launch request; the user reports that things are working well so far. This is general positive feedback, not confirmation of every matrix row.

Supported minimum OS: **not established**. macOS 11.0 is only a compile/deployment target. Older hardware/OS validation and distribution signing are pending. A user-supplied legacy settings screenshot is available in the chat for visual reference; no working legacy build has been run.

## User verification

Run from Xcode; use the **Rice Paper icon** menu to toggle/rebuild/quit. Record Pass/Fail, OS, display configuration, and notes in the last column. Pending is not a pass.

| Check | Expected result | Result / evidence |
| --- | --- | --- |
| Plain desktop | Fixture text visible above wallpaper, below Finder icons | Pending |
| Desktop icon interaction | Click, double-click, drag, selection rectangle, and context menu work through text | Pending |
| Focus | Launch/rebuild/wake never activates overlay or steals keyboard focus | Pending |
| Normal apps | Opaque application windows cover the text; overlay never floats above apps | Pending |
| Full-screen apps | No overlay text over full-screen apps, including transitions | Pending |
| Spaces | Text on every ordinary Space on every display; no duplicate/stale windows after repeated switching | Pending |
| Show Desktop | Text remains part of desktop presentation; icons usable; returns cleanly | Pending |
| Mission Control | No extra selectable app/window tiles or unwanted text over application previews | Pending |
| Stage Manager | Text stays at desktop level, with Stage Manager enabled and disabled | Pending |
| Multiple displays | One correctly positioned overlay per screen, including negative origins and different primary displays | Pending |
| Retina/mixed scales | Text crisp and unclipped on 1x/2x displays; move/change resolutions | Pending |
| Reconnect/resolution | Disconnect, reconnect, rearrange, and change resolution without orphaned or missing overlays | Pending |
| Sleep/wake | Correct windows restored without focus changes or duplicates | Pending |
| Static wallpaper | Change image/options while running; desktop remains live and selection survives quit | Pending |
| Dynamic/video wallpaper | Native animation/changes remain live while running and after quit | Pending |
| Toggle/rebuild | Repeatedly toggle/rebuild; no extra windows or focus changes | Pending |
| Normal quit | Text disappears; wallpaper selection/options remain unchanged | Pending |
| Force quit / Xcode Stop | Text disappears immediately; no files/state require restoration | Pending |
| Sandboxed Release | Repeat behavior checks using Release, not only Debug | Pending |
| Oldest/current OS | Repeat matrix on proposed minimum and current macOS; document differences | Pending |

## Remaining phase/release gates

| Gate | Status |
| --- | --- |
| Overlay feasibility accepted | Pending behavioral matrix above |
| Optional wallpaper rotation/restoration spike | Static-image apply/journal/conditional restore/recovery implemented; runtime validation pending. Scheduled rotation remains unimplemented. |
| Login startup across supported OS versions | Not implemented; establish fallback before minimum-OS decision |
| Mac App Store signed sandbox build | Pending developer signing and distribution validation |
| Direct signed/notarized sandbox build | Pending developer signing and distribution validation |
| Legacy comparison and production release acceptance matrix | Pending; this matrix covers the overlay spike only |

Do not mark phase 1 complete until documented supported behavior and restoration results exist. Record limitations and resolve any product-impacting failures before production implementation.

## Static wallpaper test — added 2026-12-11

Release build and strict signature verification pass with sandbox, user-selected read-only file access, and app-scoped bookmark entitlements. Four automated journal tests pass: ownership includes image options, round-trip persistence/removal, corrupt/future versions remain untouched, and failed encoding preserves the previous journal. These tests do not verify NSWorkspace behavior or security-scoped access across relaunch.

| Check | Expected result | Result / evidence |
| --- | --- | --- |
| Default launch | Text-only operation, no wallpaper changes or automatic rotation | Pending |
| Cancel / invalid original | Cancel image/authorization panels or reject unsupported original; no changes applied | Pending |
| Apply static test | Original URL/options journaled before each display changes; one selected image applied | Pending |
| Restore / normal quit | Original image and scaling/clipping/fill restored only on owned displays | Pending |
| Manual change | Choose another image or change its options; preserve that choice on restore and quit | Pending |
| Force quit / Xcode Stop | Relaunch offers recovery; choosing recovery restores only still-owned states | Pending |
| Disconnect during test | Recovery entry retained while disconnected; reconnect then restore | Pending |
| Original missing / stale bookmark | Clear error, journal retained, no guessed replacement wallpaper | Pending |
| File access after relaunch | Bookmarks restore access in sandboxed Release without a new selection | Pending |
| Partial apply / write failure | Earlier applied displays recoverable; no mutation without a saved record | Pending |
| Multiple Spaces | Establish public API limits before supporting wallpaper rotation across Spaces | Pending |

Dynamic/video and inactive-Space restoration are not supported by this static-image spike. The test requires explicit acknowledgement of its static-image scope; the product's full rotation behavior is still gated on validation and supported-limit decisions.

## Foundation slice — 2026-12-11

The existing development target now renders actual bundled content and hosts SwiftUI Settings/Excluded Words windows. Nine lists, 5,897 parsed vocabulary records, atomic versioned settings/progress, and the shared text renderer are implemented. This does not mark the production foundation or overlay feasibility phases complete.

| Check | Expected result | Result / evidence |
| --- | --- | --- |
| Domain/persistence/content tests | First item, ordered wrap, random no-repeat, stale progress, empty/all-excluded lists, raw fallback, invalid-state retention, real bundled data decoding, wallpaper journals | 10 Swift tests pass |
| Import parser tests | BOM, quotes, embedded newlines, missing terminal newline, invalid fields, duplicates, blank records | 3 Python tests pass |
| Reproducible generation | Running importer twice produces identical content and audit bytes | Pass |
| Menu/settings | Settings, Next Word, Exclude, Excluded Words respond without activating overlay | Pending user runtime check |
| Content layout | Six toggles, all anchors, scales, preview/desktop consistency, all-hidden state | Pending user runtime check |
| Persistence UI | Preferences, exclusions, per-list current word survive Stop/relaunch | Pending user runtime check |
| Exclusions UI | All-excluded clears text and disables Next; restoring recovers | Pending user runtime check |
| Text-only operation | Settings and vocabulary actions never mutate wallpaper | Pending user runtime check |
| Custom lists, scheduling, login, network providers | Future slices | Not implemented |

## Linked custom files — 2026-12-11

Sandboxed arm64 Release build and strict signature verification pass. Fifteen Swift tests pass, including five new linked-file cases for encoding/normalization, rejected input/limits, read stability, real on-disk atomic replacement/deletion/recovery, and backward-compatible snapshot persistence. File monitoring is off the main actor; sandbox bookmarks require the manual checks below.

| Check | Expected result | Status |
| --- | --- | --- |
| Link / cancel | First valid list selected only after both file/folder authorization and validation; cancelling preserves previous state | Pending new slice |
| Relaunch access | Linked file reopens through folder bookmark; saved current word retained | Pending new slice |
| In-place and atomic edits | Stable valid edits update; replaced file is reopened by the same linked path | Pending new slice |
| Invalid / empty / missing file | Error shown; last valid snapshot retained, including across relaunch | Pending new slice |
| File recreated | Monitoring recovers automatically at the original path | Pending new slice |
| Stale bookmark | Relink prompt/status; no loss of saved words or automatic path substitution | Pending new slice |
| Relink / unlink | Late results from old monitor cannot replace new data; source file never modified | Pending new slice |

## Linked-list acceptance and image-folder slice — 2026-12-11

The user reports linked-list verification is good and authorizes continuing. Earlier linked-file pending checks are superseded by this acceptance on their setup. Hardware/OS coverage is not inferred.

The new image-folder repository, static manual Next Image cycle, per-display pause, and repeated-advance recovery are implemented. Current sandboxed arm64 Release build and strict signature validation pass; there are no Swift compiler warnings in that build. Four new regression tests are added but unexecuted: the user declined the compiler-cache permission request. Existing 15-test results predate this revision.

| Check | Expected result | Status |
| --- | --- | --- |
| Link only / default launch | Folder link persists; no wallpaper mutation until Enable | Pending new slice |
| Directory contents | Stable numeric order; nested/hidden/symlink/corrupt images skipped; updates appear after refresh | Pending new slice |
| Repeated Next / wrap | Every image advance preserves the first original for restoration | Pending new slice |
| Manual display change | Affected display pauses; other owned displays continue; manual choice survives stop/quit | Pending new slice |
| Empty / inaccessible folder | Disable Next, display status, retain current wallpaper | Pending new slice |
| Interrupted advance / recovery | Prior and next owned states recover to the first original | Pending new slice |
| Relaunch | Folder bookmark/progress retained; explicit enable required after any recovery | Pending new slice |
| New regression suite | Directory scan, order/wrap, repeated/retried transitions, state/schema retention | Added, not run |

## Scheduling slice — 2026-12-11

Independent persisted word/image intervals and due dates, five-second main-actor polling, wake/launch catch-up, per-stream manual reset, image cancellation/latest-result checks, and retry throttling are implemented. Current sandboxed arm64 Release build and strict signature validation pass, with no Swift compiler warnings. Six new scheduler tests are added but unexecuted; the earlier image-folder tests also remain unexecuted.

| Check | Expected result | Status |
| --- | --- | --- |
| Fresh install | First word shown; daily defaults; no wallpaper mutation | Pending new slice |
| Independent schedules | Word and enabled folder-image streams advance at their own intervals | Pending new slice |
| Manual Next | Only the corresponding deadline resets | Pending new slice |
| Missed intervals / wake | One update per eligible overdue stream, never one per missed interval | Pending new slice |
| Relaunch | Word deadline/progress restored; folder mutation requires explicit enablement | Pending new slice |
| Paused/failed inputs | All-excluded, empty folder, manual display choice, and save errors do not cause overlapping or destructive updates | Pending new slice |
| Cancel pending scan | Stop or changed/disabled schedule prevents stale scheduled image results | Pending new slice |
| Regression suite | Boundary/catch-up/independence/validation/retry/persistence tests | Added, not run |

## Scheduling sign-off and online dictionary slice — 2026-12-11

The user reports validation finished for the delivered scheduling slice and authorizes continuing. This supersedes its pending runtime checks on their setup; it does not imply automated tests were executed or unsupported OS/distribution coverage.

Jisho sample GET returned HTTP 200 with expected JSON fields. CDN HEAD and bounded GET returned 404; download remains disabled. Current sandboxed arm64 Release build and strict signature validation pass; outgoing-network entitlement is present. Four new pure parser/cache/romaji tests are added but not executed. See `provider-validation.md`.

| Check | Expected result | Status |
| --- | --- | --- |
| Bundled-first | Bundled words use local definitions/examples without provider calls | Pending new slice |
| Online missing word | Raw word visible immediately; exact reading/definition appears asynchronously | Pending new slice |
| Missing/error/timeout | Raw word retained; status recoverable | Pending new slice |
| Late result/cancellation | Next/list edit/online-off prevents stale details from publishing | Pending new slice |
| Cached offline/relaunch | Previously fetched details work without networking | Pending new slice |
| Online preference off | Only bundled/cache data; no new provider calls | Pending new slice |
| Cache clear/Retry | Clear removes cached records without immediate request; Retry intentionally refreshes | Pending new slice |
| CDN artifact | Valid data/hash/schema before installation | Corrected endpoint reachable; full integrity/conversion/installer pending |
| Provider terms/distribution | Document current terms and signed networking behavior | Release validation pending |

## Online validation sign-off and offline install slice — 2026-12-11

The user confirms previous validation finished and authorizes the next step. This supersedes prior online/runtime pending checks on their setup. They explicitly waived source checksum validation; no source checksum was computed/compared in this slice.

Native conversion/indexing was exercised successfully on the full downloaded source and pinned source. Both produced identical 90,238,976-byte databases containing 214,491 entries and 486,820 terms. SQLite quick_check and covering-index query-plan checks pass; written/kana/missing sample queries behaved as expected. Current sandboxed arm64 Release build and strict signature verification pass; app resources still contain only icons and lightweight normalized content. Four offline regression tests are added but XCTest execution remains pending.

| Check | Expected result | Status |
| --- | --- | --- |
| Explicit install / progress | Download/index only following action; installed version/usage shown | Pending new slice |
| Offline/no-match/relaunch | Installed data used without provider calls or connectivity checks; unmatched word raw | Pending new slice |
| Cancellation/retry | Partial download/build never installed; old valid data preserved | Pending new slice |
| Interrupted/replacement | Atomic final installation; old readers safe; stale staging cleaned on launch | Pending new slice |
| Corruption/schema/disk errors | Recoverable error, no guessed install or silent provider fallback | Pending new slice |
| Remove vs cache clear | Remove returns to saved online mode; cache clear preserves offline data | Pending new slice |
| Native indexed artifact | Full source conversion, row counts, restrictions stored, index use, reproducibility | Pass; runtime matching samples checked |
| Automated regression tests | Four offline cases plus previous suite | Added, not run |

## Application preferences and Help/About — 2026-12-11

Added optional Dock visibility, native app/Edit/Window/Help menus, Dock reopen-to-Settings, and version/attribution About information. Launch-at-login uses SMAppService on macOS 13+, with the default one-time request marker persisted before registration, real system status, explicit retry/unregister, and no automatic re-enabling after system disable. macOS 11–12 has a manual System Preferences fallback; the deployment target remains 11.0, not a tested OS commitment.

Current sandboxed arm64 Release build and strict signature verification pass with no Swift compiler warnings. Built Info.plist reports Rice Paper, version 0.1.0/build 1, deployment 11.0, LSUIElement true, AppIcon. Three new policy/default/optional-field tests are added but not executed. The agent did not launch this revision or modify system login items. Offline installer checks above remain pending separately; no sign-off for them was inferred.

| Check | Expected result | Status |
| --- | --- | --- |
| Dock preference/relaunch | Saved visibility applied; menu bar app remains usable in accessory mode | Pending new slice |
| Dock reopen | Clicking the app icon opens/focuses Settings despite desktop windows being visible | Pending new slice |
| Initial login request | One attempt, real result, approval status reflected | Pending signed/runtime check |
| System disable/rejection | No repeated automatic registration; toggle/status reflect macOS | Pending signed/runtime check |
| Explicit toggle/retry | Only requested register/unregister operation; failures visible | Pending signed/runtime check |
| Login/logout/app replacement | App launches when approved; system choice preserved through replacement | Pending release validation |
| macOS 11–12 fallback | Manual instructions and public System Preferences opening work | Pending older-OS validation |
| Help/About/main menu | Local guide/version/icon/credits; keyboard and window actions work | Pending new slice |
| Regression tests | Defaults, no auto-retry policy, earlier settings decode | Added, not run |

## Production project and release-structure checks — 2026-12-11

Added `../RicePaper.xcodeproj` referencing the same implementation, shared Direct/App Store schemes, separate release configurations, release entitlements with debugger/JIT permissions absent, and a repeatable bundle audit. The original development project/sandbox identifier remains available. The legacy release identifier is provisional pending final packaging confirmation.

Both release configurations build with explicit local ad-hoc overrides and pass strict recursive signature, architecture, channel, sandbox/runtime, entitlement, resource allowlist, and bundled-notice checks. Distribution audit mode correctly rejects the local ad-hoc artifact. No distribution signing, notarization, upload, or publication was performed. Both projects now bundle Privacy Policy and Third-party Notices, accessible as local Help sheets. The original development Release build also passes.

| Check | Expected result | Status |
| --- | --- | --- |
| Direct/App Store local build | Correct channel/identifier, arm64, no debugger/JIT, correct resources | Pass: local structure only |
| Ad-hoc distribution rejection | Local signature never reported distributable | Pass: expected rejection |
| Legal resource packaging | Offline notices bundled in both projects | Pass: bundle audit |
| Help notice UI | Open/read/close with keyboard; inspect wrapping/VoiceOver | Pending new slice |
| Real signed archives | Correct team/certificate/profile and signed runtime behavior | Pending release signing |
| Minimum OS and full manual matrix | Exact tested environments recorded | Pending |

See `release-readiness.md` for the consolidated remaining gates. Existing offline/login/runtime and accumulated XCTest checks remain pending; local release builds do not imply their acceptance.
