# Rice Paper: native Swift porting roadmap

Status: implementation is handed off for user validation. The executed local QA checkpoint passed 50 Swift tests and 3 parser tests; final contrast/reset/naming changes are not revalidated. Signing is deferred by the user. Hardware/OS, interactive acceptance, and release gates remain open. Updated 2026-12-11.

## Scope and evidence

This roadmap is based on static inspection of `../RicePaper`: the solution/project, shared C# library, AppDelegate, settings controllers and Main.storyboard, rendering and backup code, dictionaries, bundled resources, entitlements, and documentation. The legacy app has not been built or run; behavior below describes implementation intent and code paths, not verified runtime behavior. No automated test suite was found. The Swift destination was empty before this document.

This is a Xamarin.Mac desktop app, not a Xamarin.Forms or mobile app. The shared library already calls AppKit/CoreGraphics/Foundation, so this is a native macOS rewrite with reusable content and behavior specifications. No C# runtime should be required in the new app.

## Confirmed product direction

- macOS only, Apple Silicon only. Choose the oldest deployment target that reliably supports the agreed functionality on Apple Silicon; establish it through the overlay prototype and the supported build toolchain.
- Primary goal: display text using transparent desktop windows on all displays and all desktop Spaces without disturbing the user's settings. On exit, the desktop must be as the user expects it without Rice Paper. Prototype this approach before production implementation.
- Keep wallpaper selection/rotation as an optional feature, disabled by default. Separate it from text rendering; the text overlay must not require wallpaper modification. When rotation is enabled, preserve and restore the original desktop state. A manual wallpaper change pauses rotation for that display and becomes the desktop state to preserve; never overwrite it with the older snapshot on exit.
- Ship through both the Mac App Store and direct download. The user plans to renew Apple Developer membership. No legacy data migration is required: the app has been unreleased for years. Confirm release identifiers and signing configuration during packaging.
- Default installation is small and uses online dictionary lookup; internet is required for definitions not already cached or available in lightweight bundled content. Settings offers an explicit download for offline dictionary access from a CDN. The full JMdict source/database is excluded from the app bundle. This supersedes mandatory bundled offline lookup.
- At lookup time, check for a valid installed offline dictionary. If installed, use it locally (after existing lightweight local content); otherwise use the online provider. Preserve the raw word when lookup fails. Do not require an internet check before using installed data.

- The user confirms they created all content; reuse the existing content and artwork.
- Respect manual wallpaper changes: pause automatic rotation on the affected display and do not restore an older wallpaper over that choice.
- Custom word lists remain linked to the chosen file and reflect subsequent edits. Handle atomic file replacement, temporary invalid edits, deletion, and stale bookmarks without losing the last valid list.
- Keep all six text-content toggles, nine placement anchors, independent text scales, and the separate kana reading line. Include a compact live preview in settings; avoid a large separate preview surface.
- Text is visible only as part of the desktop; do not display it above app windows or full-screen apps.
- Keep launch at login and default the app preference to enabled. Registration is subject to macOS permission/status; reflect system rejection or user disabling it rather than claiming success or re-enabling it repeatedly.
- Manage excluded words in an app-owned window with controls to restore excluded words; external blacklist editing is not required.
- Scheduling defaults: start with the first word; wrap ordered lists; shuffle without immediate repeats; advance once after missed intervals on wake; manual Next resets only the relevant timer.
- Modernize the UI; exact layouts and feature scope remain to be defined. SwiftUI is a proposed implementation choice, not a reason by itself to raise the minimum OS.

## Desktop presentation decision — investigate overlay first

Prefer a transparent, borderless, non-activating, mouse-transparent AppKit window per display, positioned at an appropriate desktop level, if a prototype proves it reliable. This could render text without reading, copying, or replacing the wallpaper. Closing or terminating the process would remove its windows rather than depend on restoration callbacks. This is a candidate approach, not a verified guarantee for all macOS configurations or App Store approval.

Apple exposes [desktop window levels](https://developer.apple.com/documentation/coregraphics/cgwindowlevelkey), [window collection behaviors](https://developer.apple.com/documentation/appkit/nswindow/collectionbehavior-swift.struct?language=objc), and [mouse-transparent windows](https://developer.apple.com/documentation/appkit/nswindow). These provide the building blocks; documentation alone does not prove the desired ordering relative to Finder icons, Stage Manager, Show Desktop, full-screen apps, or modern wallpaper layers.

Prototype requirements:

- Text above wallpaper, below ordinary app windows; desktop icons remain usable and text never steals focus or clicks.
- Verify Show Desktop, Mission Control, all ordinary Spaces, Stage Manager where available, multiple displays, display reconnects, sleep/wake, and force quit.
- Leave static/dynamic/video wallpaper selections and their options untouched. Verify that user wallpaper changes remain live while the app runs.
- Use public APIs and test sandboxed release builds for both distribution channels. Avoid screen capture solely to choose text contrast; prefer a configurable style or text backing until another need is established.
- Compare OS/toolchain availability after choosing the window approach. Modern appearance can be built with AppKit; SwiftUI and login-startup conveniences must not silently impose an arbitrary macOS 13 floor. Document the oldest tested supported OS and any fallbacks.

If this succeeds, remove the compositor/backup/recovery machinery from the text-only path. The user has requested optional wallpaper rotation, disabled by default; implement it as an independent service with backup and restoration. Image files need no baked-in text. An overlay fallback that modifies wallpaper would require a separate decision. Do not silently change wallpaper to compensate for overlay failure. If image rotation remains, its restoration obligations require separate validation.

## Existing behavior inventory

| Area | Implementation and behavior | Swift destination |
| --- | --- | --- |
| Application shell | `RicePaper.MacOS/AppDelegate.cs`: status menu, Next/Refresh Image, Next Word, add/view blacklist, Settings, About, Help, Quit; accessory app with optional Dock presence | AppKit lifecycle and status menu; SwiftUI settings hosted in native windows |
| Word settings | `View Controllers/GeneralTabController.cs`, storyboard: nine bundled lists plus one-word-per-line custom file; six independent text visibility options | Typed settings and word-list repository |
| Image settings | `ImagesTabController.cs`, `Enums.cs`: keep existing wallpaper, macOS image directory, custom folder; nine text positions and two size controls | Image repository, file picker, layout options |
| Scheduling | `RiceScheduler.cs`: independent image/word intervals in minutes/hours/days, default one day; 60-second polling; ordered images, ordered/random words; manual changes | Serialized scheduler with injectable clock and explicit state transitions |
| Vocabulary | `Dictionary/RiceDictionary.cs`: bundled Core6K lookup first, otherwise Jisho JSON; kana-to-romaji conversion; Tatoeba HTML scraping for examples; prefetch ten entries | Local vocabulary repository, optional network providers, bounded cache |
| Rendering | `WallpaperMaker.cs`, `Model/FontParams.cs`: image scaling/cropping, contrast color, text block with headings/definitions/examples; generated image per connected screen | Native overlay text layout; separate optional wallpaper image service |
| Wallpaper lifecycle | `Model/DesktopBackup.cs`: original URL metadata by screen, re-render on display and active Space changes, restore on quit | Per-display overlay windows; optional wallpaper service with durable restoration journal |
| Persistence | `AppSettings.cs`: JSON string under UserDefaults key `RP_DATA`; numeric enums, indices, dates, paths; `_rp_blacklist.txt` in LocalApplicationData | Versioned Codable settings, atomic progress persistence, file access bookmarks |
| Preferences | Optional Dock icon and login startup; legacy startup uses AppleScript/System Events and hardcoded app path | Activation policy and ServiceManagement login integration |

Defaults: MostFrequent1000, ordered words, existing wallpaper, upper-left text, all six text fields enabled, both scales 0.75 (range 0.5–1), hidden Dock icon, startup disabled. The stored dictionary default is JapanDict, but lookup code uses Jisho and the storyboard dictionary picker is disabled; there is no implemented JapanDict provider.

### Resources and packaging

- `RicePaper.Lib/Content/WordLists`: MostFrequent100, MostFrequent1000, HeisigRTK, JLPTN5–N1, Core6K. Names do not establish completeness or actual entry counts; audit content before shipping.
- `Content/core6k.csv` supplies local readings, romaji, definitions, and Japanese/English examples. It has 5,896 newline characters; parse records rather than assuming 6,000 complete entries. Test CSV quoting, duplicates, empty records, and missing terminal newlines.
- Bundled images are fallback images. README claims of predetermined image sets do not match the active enum/resources; do not promise missing image collections.
- Existing icons, logo, position graphics, and original graphics are available for reuse subject to confirming rights. No license file was found in the inspected tree. The user subsequently confirmed authorship of all content, so existing content is approved for reuse; add appropriate ownership notices during release preparation.
- Existing bundle ID: `com.fathoms.RicePaper`; plist version 2.1.0/build 6; old deployment target 10.12; project targets x86_64. Release enables sandbox, user-selected read/write files, outgoing network, and JIT. Native Swift should not carry forward the Mono JIT entitlement. Outgoing-network access is required for default online lookup and the optional CDN dictionary download.
- Dependencies: Newtonsoft.Json → Codable; HttpClient → URLSession; HtmlAgilityPack → remove scraping if possible, or isolate behind a replaceable provider. No third-party Swift dependency is assumed initially.

## Defects and risks to resolve during porting

1. `RiceDictionary.CacheNextWords` indexes `Index + i` without wrapping or bounds checks. The sentence fallback checks the earlier null `sentence` instead of `tatoebaSentence`, so fetched examples are not assigned in that branch.
2. `ListIterator` trusts persisted/reloaded indices; smaller lists can invalidate them. Empty lists, blank words, missing folders, deleted images, and all-excluded lists need explicit non-destructive states. Selecting the first word versus immediately incrementing it needs a defined policy.
3. Timer updates, forced updates, rendering, and prefetch can overlap. Some AppKit work is dispatched inconsistently; synchronous network calls can block a scheduled main-thread update. Use awaited operations, isolation, cancellation, and latest-result validation.
4. `WallpaperMaker` writes JPEG data with a `.png` extension and deletes generated files solely by age. Produce matching extensions and retain every image still referenced by the desktop or restoration state.
5. Rendering uses screen frame dimensions without explicit backing-scale handling. Define Retina output, long-text wrapping, Japanese font fallback, safe bounds, and maximum memory use. “Furigana” is currently a separate reading line, not ruby attached to individual kanji.
6. Backups primarily retain original paths, not image copies or complete desktop state. Metadata parsing trusts fields; restoration is exit-dependent. Persist original URL and options before applying wallpaper; recover after crashes without adopting a generated composite as an original. Protect a user's subsequent manual wallpaper changes.
7. Saved custom paths have no security-scoped bookmark implementation. Relaunch access in a sandbox must be proved. Old macOS desktop directory assumptions, including one relative path, should be replaced or retired.
8. Several UI handlers change selections or schedules without consistently saving the resulting model. Persist validated changes and progress immediately, rather than depending on normal termination.
9. Tatoeba integration scrapes historical Angular markup; current provider compatibility and usage terms are unverified. Local Core6K does not cover every custom word. Define offline/missing-result behavior and a provider policy before implementing networking.
10. The privacy policy says there are no third-party services and no execution logging, while code makes external vocabulary requests and prints diagnostics. Update disclosures to match the new app, particularly custom-word queries.

## Architecture direction (overlay approved for prototyping)

Use an Xcode macOS app target with SwiftUI settings and AppKit integration for NSStatusItem, screen notifications, Dock activation, and desktop APIs. Keep domain logic in a Swift package or separate testable module; avoid reproducing designer-generated C# and storyboard wiring.

Current layout under `ricepaper-swift/`:

```text
RicePaper.xcodeproj/           # single app project; Direct/App Store schemes
Package.swift                 # RicePaperCore and RicePaperCoreTests
RicePaper/App/                # lifecycle and application model
RicePaper/Features/            # menu-bar panel, settings, help, feature models
RicePaper/Platform/            # wallpaper and linked-file integration
RicePaper/Services/            # schedule coordination
RicePaper/Rendering/           # desktop and preview drawing
RicePaper/Resources/           # assets, lightweight vocabulary, legal notices
RicePaperCore/                # shared models, persistence, lookup, indexing, layout
RicePaperTests/               # automated core/transport/storage/layout tests
Configuration/               # app metadata and signing entitlements
Data/                        # pipeline inputs/provenance; never app resources
Tools/                       # import, dictionary build, render-fixture tools
Scripts/                     # publishing/local-QA support
Docs/                        # acceptance and development/release documents
QA/                          # historical logs and visual evidence
```

Keep AppKit/UI access on the main actor. Take immutable screen/settings snapshots, perform decoding and rendering off the UI thread using suitable thread-safe APIs, then apply only current results on the main actor. Use a single coordinator to serialize scheduled/manual updates; a settings change must invalidate stale rendering. Commit progress only according to a documented successful-update policy. Preserve the last valid wallpaper on failures.

Use versioned Codable models for new settings. Do not implement legacy settings, blacklist, progress, or backup import; migration is explicitly out of scope. Store durable restoration data in Application Support and regenerable images in Caches, with retention based on references. UserDefaults can hold small preferences. Prefer read-only custom-file access unless editing is a deliberate feature.

For macOS 13+, propose `SMAppService.mainApp` for login startup, subject to the selected deployment target. Apple documents this ServiceManagement approach for macOS 13 and later. See [SMAppService](https://developer.apple.com/documentation/servicemanagement/smappservice).

Use the public [NSWorkspace desktop API](https://developer.apple.com/documentation/appkit/nsworkspace/setdesktopimageurl(_:for:options:)) on the main thread. Its per-screen contract is not a guarantee of control over every inactive Space, dynamic wallpaper, or video wallpaper; establish supported behavior through a prototype. Persistent sandbox access requires bookmark handling; see [Apple bookmark guidance](https://developer.apple.com/documentation/professional-video-applications/enabling-security-scoped-bookmark-and-url-access).

## Delivery phases and exit criteria

Check off tasks only after implementation and the stated verification are complete. Product decisions are recorded separately below; they do not imply working code.

### Completed preparation

- [x] Inspect Xamarin code, resources, dependencies, persistence, and platform integration.
- [x] Document legacy defects and porting risks.
- [x] Clarify product direction and record the agreed defaults.
- [x] Copy and verify the supplied JMdict source; record provenance and checksum.
- [x] Record the provisional CDN URL and distinguish pipeline input from app resources.

### 0. Resolve scope and freeze acceptance criteria

- [x] Record agreed features, defaults, distribution channels, and migration scope.
- [x] Capture legacy screenshots or compare a working legacy build if available. The user supplied the legacy settings screenshot in chat; screenshot evidence satisfies this alternative.
- [x] Create the release acceptance matrix. See `Docs/acceptance-matrix.md` and `Docs/release-readiness.md`; actual minimum-OS support is a separate open gate.

Answer the decision register below, resolve the remaining provider, typography, scheduling, and validation decisions. Distribution, Apple Silicon, no migration, content authorship, and UI modernization are confirmed; determine the minimum OS through the prototype. Capture screenshots or run a known-working legacy build if available. Record confirmed choices in this document; distinguish intentional changes from regressions.

- [ ] **Phase acceptance:** agreed feature matrix, defaults, supported environments, and release acceptance checklist. Do not assign a reliable calendar estimate before these choices and the wallpaper prototype.

### 1. Prove desktop overlay and sandbox feasibility

- [x] Prototype transparent, non-activating, mouse-transparent desktop windows. Implemented and accepted in earlier user verification on their setup.
- [ ] Verify text layering, usable desktop icons, and no visibility over normal/full-screen apps.
- [ ] Verify all displays and desktop Spaces, Show Desktop, Mission Control, and Stage Manager.
- [ ] Test Retina scaling, display reconnects, sleep/wake, and normal/forced termination.
- [x] Prove text-only operation leaves wallpaper settings untouched. Text rendering is separate from explicit wallpaper mutation; earlier user validation accepted this path.
- [x] Prototype optional wallpaper rotation backup/restoration and respect for manual changes. Static-image service and journal transitions implemented; user sign-offs and core recovery tests recorded. Unsupported static/dynamic/Space cases remain documented.
- [ ] Test sandboxed builds and determine the oldest viable Apple Silicon deployment target.
- [x] Document supported behavior and limitations. Current static-image and manual-old-OS-login fallbacks are documented; final release acceptance remains open.

First prototype the overlay approach above and record the oldest viable deployment target. Do not implement the compositor path unless the overlay fails agreed acceptance criteria or image rotation is retained. For a required wallpaper fallback, create a disposable native spike that reads desktop URL/options, journals originals, renders one word, sets/restores wallpaper, and retains file access across relaunch. Exercise two displays, Retina scaling, Space switches, screen reconnects, sleep/wake, manual wallpaper changes, and forced termination. Test the intended sandbox/signing configuration early. Investigate dynamic/video wallpaper limits and removal of macOS image-directory selection.

- [ ] **Phase acceptance:** documented support matrix and reproducible restoration results; explicit user-approved limitations where public APIs cannot provide parity. This is the main technical gate.

### 2. Establish app foundation and data layer

- [x] Create the native project and Apple Silicon build configurations for both channels. Production schemes and local ad-hoc builds/audits completed; real signing is separate.
- [x] Implement the menu shell, typed settings, repositories, and versioned persistence. Core tests and earlier user validation recorded.
- [x] Import lightweight resources and validate/normalize existing local CSV. Reproducible importer/audit, actual bundled artifact validation, and parser tests pass; imported into the development target.
- [x] Keep full JMdict source and generated dictionary out of app bundle resources. Development target has an explicit resource allowlist; release packaging must retain this boundary.
- [x] Implement safe linked-list/folder loading and persistent sandbox file access. Earlier linked-file user verification and bounded-file/folder tests recorded.
- [x] Implement ordered/shuffled iteration, exclusions, and malformed/empty input handling. Domain tests passed at the local QA checkpoint.
- [x] Verify fresh defaults and settings/progress persistence across relaunch. Earlier user validation and Codable/store regression cases recorded.

Create the production project with Apple Silicon release builds for both distribution channels, targets, build settings, native menu shell, settings model, persistence, repositories, and resource import. Prepare an indexed JMdict artifact for optional CDN distribution; exclude `Data/JMdict` and the generated full dictionary from app target resources. Normalize local CSV with reproducible validation and provenance. Implement safe list loading, stable image ordering, wraparound/random rules, blacklist persistence, and malformed-input handling. Start with fresh settings and progress. No legacy importer is required.

- [x] **Phase acceptance:** app launches with bundled data; validated settings/progress and linked-file access survive relaunch; fresh defaults disable wallpaper mutation. Accepted in earlier development-target user validation; production signed-install acceptance remains phase 6.

### 3. Implement renderer and desktop lifecycle

- [x] Implement per-display overlay lifecycle with clean normal/forced-exit behavior. Earlier user verification recorded; additional hardware/OS matrix coverage remains separate.
- [ ] Implement Japanese typography, six content toggles, nine positions, scales, and contrast.
- [x] Implement the compact live preview using the same layout engine. Shared measured layout and preview source are implemented; layout tests and baseline fixtures passed.
- [x] Implement optional wallpaper rotation independently from text rendering. Static-image folder/service, scheduling, and manual pause are implemented.
- [x] Implement durable original-state journaling, conditional restoration, and recovery. Journal/ownership/transition tests passed; original-source deletion remains a documented limitation.
- [x] Protect active wallpaper files during cleanup and preserve manual wallpaper choices. User wallpaper files are read-only and never deleted; non-owned display choices are retained.
- [ ] Verify layout and desktop lifecycle across the supported display/Spaces matrix.

For the preferred overlay path, implement native text layout and per-display window lifecycle without writing wallpaper settings; prove clean removal on normal exit and force quit. The following image-compositing tasks apply only to an approved wallpaper-changing feature or fallback. Implement aspect handling, nine positions, independent scales, Japanese typography, readings, definitions, examples, and contrast. Use one layout engine for any preview and actual output. Add atomic image writes, reference-aware cleanup, original/options journaling, conditional restoration, and recovery UX. Avoid private APIs for Spaces.

- [ ] **Phase acceptance:** representative visual fixtures verified at multiple resolutions; no repeated text compositing; no deletion of active wallpapers; originals recover after normal quit and interrupted sessions within the supported matrix.

### 4. Implement online lookup and optional offline dictionary

- [x] Validate the online dictionary provider and implement asynchronous lookup/cache. Sample HTTP validation, earlier user acceptance, and repository/transport tests recorded; provider operational terms remain a release review gate.
- [x] Keep raw words visible on missing definitions or network failures. User verification and no-match/error/cancellation cases recorded.
- [x] Validate the corrected CDN payload, format, and size. Full transfer and native conversion succeeded. User explicitly waived checksum verification; no checksum comparison is required for this flow.
- [x] Implement reproducible JMdict conversion/indexing and deterministic local matching. Native pipeline output and representative indexed lookups verified; app-level offline behavior remains in the acceptance matrix.
- [x] Centralize the replaceable CDN URL and validated source/schema metadata. Corrected endpoint, source size/snapshot/count, and schema are pinned in configuration; checksum verification waived by user.
- [x] Implement explicit dictionary download with progress, cancellation, retry, and disk checks. Core download/index/storage cases passed; installer UI validation is assigned to the user.
- [x] Validate staged downloads and atomically install a compatible database. Native conversion and atomic replacement/failure/old-reader cases passed.
- [x] Prefer installed dictionary data without online lookup; support offline relaunch. Repository installation checks and no-provider offline-miss tests passed; interactive relaunch acceptance is assigned to the user.
- [x] Implement installed version/disk usage, safe updates, and Remove Download. UI is implemented; storage replacement/removal tests passed.
- [x] Include dictionary attribution/license and update network privacy disclosures. Full CC license and local notices are bundled; separate EDRDG documentation fetch was declined and remains a release follow-up.
- [ ] Verify download failures, corruption, cancellation, disk exhaustion, replacement, and removal.
- [x] Verify the default app bundle excludes the full dictionary and both channels permit networking. Local release audits passed for both configurations; signed networking acceptance remains phase 6.

Default lookup: lightweight existing local content/cache → asynchronous online dictionary provider (initial candidate: legacy Jisho JSON endpoint, validate during implementation). The default install does not include the full dictionary. Without internet, show cached/local details when available and otherwise retain the raw word; never block the desktop UI waiting for connectivity. English definitions only; examples appear only when available. Remove legacy Tatoeba HTML scraping rather than assuming it remains compatible.

Offline lookup: check for a valid installed dictionary at each lookup through the repository's installation state. If present, resolve locally after lightweight bundled content and avoid network requests for dictionary lookups. An unmatched offline word still displays its original text; do not silently send it online. Installed offline mode must work after relaunch without internet. Preserve local examples where available; the supplied JMdict snapshot contains no example elements. Generate romaji locally from readings.

Settings includes a compact Offline Dictionary section with not-installed/downloading/installed/error states; display download size, progress, cancellation/retry, installed version, disk usage, and a Remove Download action. Download only following the user's action. Removal returns lookup to online mode. No automatic dictionary download on launch, login, or first lookup. Updates are explicit for the initial release unless a later preference is agreed.

Build an indexed, read-only database from the pinned English JMdict source at `Data/JMdict/JMdict_e`; source metadata and SHA-256 are in `Data/JMdict/README.md`. This repository file is release-pipeline input, not an app resource. Keep conversion reproducible, preserve reading/sense restrictions, handle internal XML entities without external resolution, and rank exact/common matches deterministically. Avoid parsing full XML at runtime.

The selected initial distribution flow downloads the user-hosted raw XML directly from `https://pub-f490cbf60cc34de296f990cf9bb34d0e.r2.dev/dictionary/JMdict_e_1_09` and builds the indexed database locally during explicit installation. A compressed prebuilt artifact/hosted manifest is a future option, not an unimplemented requirement of this chosen flow. The corrected endpoint and complete source were inspected and converted successfully. Source size (61,415,643 bytes), expected snapshot header (2025-12-16), entry count (214,491), supported format, and SQLite schema are centralized; source checksum verification is omitted by explicit user instruction. Do not infer schema or integrity from the filename. Download through URLSession into staging, validate completion/size/XML and the generated database, then atomically install into Application Support. Partial/invalid/cancelled candidates never become installed. Existing valid data remains available until replacement; downloaded durable data is separate from Caches. No automatic download/update is initiated at launch or lookup. Attribution, license, provenance, and conversion notices remain accessible locally in Help and database metadata.

EDRDG lists English-only editions in its [official downloads overview](https://www.edrdg.org/dokuwiki/doku.php?id=start). The [current EDRDG dictionary license](https://www.edrdg.org/edrdg/newlic.html) is CC BY-SA 4.0. Include attribution, license, source provenance, and conversion notices with the downloadable artifact and make required data terms accessible in the app. This third-party dataset has its own terms, separate from user-authored legacy content.

- [ ] **Phase acceptance:** a fresh app bundle contains no full JMdict artifact; online lookup remains responsive and handles errors; explicit download installs a verified dictionary; subsequent lookups work without internet and make no provider calls. Verify interrupted/truncated downloads, invalid XML/schema/database, disk exhaustion, cancellation, retry, update compatibility, offline relaunch, removal, and concurrency with active lookups. Checksums were explicitly waived and no manifest is used in the selected flow. Update privacy disclosures for provider queries and CDN requests, and validate outgoing-network sandbox permissions in both release channels.

### 5. Integrate scheduler and settings UI

- [x] Implement independent image/word schedules and manual Next actions. Earlier user acceptance and clock/domain tests recorded.
- [x] Implement agreed first-word, wraparound, shuffle, catch-up, and timer-reset behavior. Tests and earlier user validation recorded.
- [x] Implement the excluded-words window and all-excluded pause/recovery state. User acceptance and domain tests recorded.
- [x] Integrate linked-file updates, text controls, wallpaper options, and download settings. Implementation is complete; final contrast/reset controls are handed to the user for validation.
- [x] Implement optional Dock visibility, About, Help, and login startup requested-on by default. Automatic login uses macOS 13+; macOS 11–12 manual fallback is documented. User runtime acceptance remains open.
- [x] Respect system login approval/status and user overrides. One-time policy and actual-status integration implemented; policy tests passed. Signed system interaction is user/release validation.
- [ ] Verify serialization/cancellation prevents overlapping updates and stale results.
- [ ] Verify keyboard navigation, accessibility labels, and recoverable validation errors.

Implement independent schedules, manual next actions, exclusion controls, all content toggles, file/folder selection, text layout, Dock visibility, login startup, About, and Help. Reconcile elapsed time on wake and launch. Catch-up is one update per overdue stream, as confirmed. Inject clock/random sources for deterministic verification.

- [ ] **Phase acceptance:** no overlapping updates or stale commits; word-only/image-only refresh behaves correctly; invalid settings are visible and recoverable; keyboard navigation and accessibility labels work.

### 6. Validate and release

- [x] Run meaningful domain, persistence, parsing, download, and restoration tests. Executed checkpoint: 50 Swift cases and 3 Python cases pass; final UI/rename changes are unvalidated by user instruction.
- [x] Inspect visual fixtures for all anchors, long text, hidden content, and display scales. Fifteen baseline fixtures were generated/inspected; new contrast choices are assigned to user validation.
- [ ] Exercise hardware/Spaces, sleep/wake, login startup, offline mode, and crash recovery.
- [ ] Check long-running resource use and manual wallpaper-change behavior.
- [ ] Validate fresh installation and app replacement on minimum/current supported macOS.
- [ ] Finalize licenses, attribution, privacy statements, and documented platform limitations.
- [ ] Validate signing and sandbox permissions for Mac App Store and direct releases.
- [ ] Produce and verify installable release artifacts for both channels.

Run unit tests for rotation/exclusion, schedule boundaries, parsing, versioned settings decoding, bookmark failure, and restoration journal transitions. Use render fixtures for all nine anchors, all-hidden content, long Japanese/English, and mixed display scales. Manually exercise the hardware/Spaces matrix, launch-at-login, long-running resource use, offline mode, app replacement, crash recovery, and user changes to wallpaper. Build release configurations for agreed architectures and distribution channel; validate signing, sandbox permissions, resource licenses/attribution, privacy statements, and installation/upgrade.

- [ ] **Phase acceptance:** acceptance matrix passes on minimum and current supported macOS, packaged build is installable, fresh installation is verified for both channels, and known platform limitations are documented.

## Decision register

Confirmed decisions:

- macOS only; Apple Silicon only; choose oldest feasible supported OS after prototyping.
- Transparent desktop windows are the approved approach to try; text appears on all displays and all desktop Spaces.
- Optional wallpaper rotation remains, disabled by default, independent from the text overlay.
- Both Mac App Store and direct download; modern UI.
- No legacy data migration.
- Online dictionary lookup by default, with optional CDN download for offline access. Prefer an installed valid dictionary during lookups; show raw word on failure. Full JMdict is excluded from the app bundle.
- Retain text toggles, nine positions, independent scales, and separate kana reading line.
- In-app excluded-words window replaces external blacklist editing.
- Scheduling defaults confirmed: first word, ordered wraparound, shuffle without immediate repeats, single catch-up on wake, manual Next resets its stream.
- Preserve manual wallpaper choices and pause rotation for the affected display.
- Custom word lists stay linked and reflect file edits.

Decision details and implementation follow-up:

### Vocabulary and content

1. Resolved and superseded: online lookup by default; optional offline dictionary download in Settings. English definitions only, examples when available. The supplied JMdict snapshot remains data-pipeline input for CDN distribution, not a bundled app resource. A provisional direct CDN artifact URL is recorded in phase 4; validate its payload and configure integrity metadata during download integration; online provider initially follows the legacy Jisho approach pending validation.
2. Resolved: user confirms authorship of all content; reuse existing datasets and artwork.
3. Resolved: keep six toggles, separate reading-line furigana, romaji, nine anchors, and independent scales. A compact live preview is requested. True ruby/localization are not established requirements.

### Wallpaper behavior

4. Resolved: respect manual wallpaper changes. Pause rotation for the affected display and preserve the user's new selection on disable/exit. Snapshot originals before optional rotation starts; restore only state still owned by Rice Paper. Verify change detection and guard against mistaking the app's own updates for user changes.
5. Define rotation ordering, image folder source, and expected handling for dynamic/video wallpapers when rotation is explicitly enabled. The text-only path must leave these untouched.

### Lists and scheduling

6. Resolved for word lists: link to the selected file and reflect edits. Retain the last valid list during partial writes; watch replacements as well as in-place edits and re-establish access when needed. Image-folder rotation should read the selected folder without copying it. Resolved: use an app-owned excluded-words window; allow restoring excluded words.
7. Resolved: first item on fresh load; wrap ordered lists; shuffle without immediate repeats; one update after missed intervals; manual Next resets only its own stream. For a single eligible word, retaining that word is the only possible result.
8. Resolved: show the raw word if no definition exists. If all words are excluded, clear the vocabulary overlay and pause word advancement until a word is restored or a different list is selected. Show an explanation with a link to the excluded-words window; optional wallpaper rotation remains independent.

### Validation and release

9. Resolved: text is only visible when viewing the desktop, never above normal or full-screen apps. Validate all desktop Spaces and desktop-icon interaction. Apple Silicon hardware/older macOS test availability remains to be established.
10. Resolved: launch at login is an option enabled by default; respect system approval and user overrides. Determine the oldest feasible implementation during the deployment-target spike. Release timing remains unspecified. Developer membership renewal/signing will be needed for final distribution validation.

No blocking product questions remain for the feasibility prototype. Resolve minimum macOS version, window layering, sandbox behavior, login registration, and display/Spaces reliability through that prototype rather than asking the user to predict platform behavior. Use current local romaji conventions, existing defaults except where superseded above, and linked image folders. Exact UI layout and release timing can be refined later. The early overlay work has been consolidated into `RicePaper.xcodeproj`; the current layout is documented in `README.md`. Its arm64 sandboxed Release build passes local signature validation on macOS 15.7.1/Xcode 16.0; runtime acceptance remains pending user verification. See `Docs/development.md` and `Docs/acceptance-matrix.md`. macOS 11.0 is a provisional compile target, not a tested support commitment. The provisional CDN artifact URL is supplied. Payload validation and integrity metadata remain implementation tasks for download integration, not blockers for the overlay prototype.


## Historical implementation notes

These entries describe the project at the time of each change. References to removed layouts/projects are history, not current build instructions; use the root README.

## Implementation log — 2026-12-11

The user reports the initial overlay is working well and authorized continuing. This is not treated as blanket acceptance of all hardware/Spaces cases. The next phase-1 slice adds an opt-in static wallpaper test, original URL/options journaling before mutation, persistent bookmarks, per-display conditional restoration, external-change polling, and explicit recovery after force quit. Original app/menu icons are reused. See `Docs/development.md` for Xcode usage and `Docs/acceptance-matrix.md` for verification. Agent checks: sandboxed arm64 Release build, strict code signature validation, and four passing journal tests. The agent did not launch this revision or mutate wallpaper. Minimum OS, dynamic/video/inactive-Space behavior, distribution signing, and complete phase acceptance remain unresolved.


## Implementation log — first foundation slice, 2026-12-11

Continued in the existing `Prototype/RicePaperOverlay.xcodeproj` so the same Xcode workflow remains usable while feasibility gates stay open. Added typed versioned Codable settings with atomic save-before-publication, stable per-list word progress, global exclusions and a restore window, safe empty/all-excluded/stale-progress behavior, ordered wraparound and random no-immediate-repeat selection. Default first word/list/scales/toggles/anchor match the agreed behavior. An invalid settings file is retained and editing is disabled instead of overwriting it.

The AppKit menu now exposes Settings, Next Word, exclusion, and excluded-word management. SwiftUI settings includes actual list counts, order mode, six visibility controls, nine anchors, independent scales, and a compact preview using the same renderer as the overlay. Bundled data decoding/validation occurs off the UI thread; UI services are main-actor isolated. A local exact-headword match supplies details; unmatched words remain raw until phase-4 providers are implemented.

Reproducible CSV/list normalization produced 5,897 six-field vocabulary records and nine lists. Audit/provenance/checksums live in `Data/Content/content-audit.json`. Unique counts: Core6K 5,897; HeisigRTK 2,200; JLPT N1 132, N2 849, N3 1,209, N4 512, N5 528; MostFrequent100 99; MostFrequent1000 991. These are the supplied content, not completeness claims. No duplicate vocabulary headwords or empty fields were found. The normalized 1.8 MB JSON plus icon assets are the only target resources; full JMdict remains pipeline-only input.

Validation: 10 Swift domain/persistence/content/journal tests and 3 Python parser tests pass; regeneration is byte-for-byte deterministic. UI/desktop behavior remains for user verification in Xcode. This slice does not implement linked custom files, folder repositories, schedules, login registration, online lookup/downloads, or final distribution configurations. All phase acceptance gates remain open where their stated runtime checks are pending.


## Implementation log — linked custom lists, 2026-12-11

The user confirms “verification is done” for the delivered overlay, settings/persistence, and static-wallpaper spike and authorizes proceeding. Recorded as user acceptance on their test setup; no extra hardware/OS coverage or unsupported wallpaper behavior is inferred.

Implemented one linked custom UTF-8 word list with file selection and explicit read-only containing-folder authorization. Persistent app-scoped bookmarks reopen the linked path across atomic file replacement and relaunch. A bounded background reader polls approximately once a second and adopts only consecutive matching valid reads. Invalid/empty/deleted files preserve the durable last valid snapshot and current-word progress, show a recoverable status, and recover when a valid file reappears. Stale folder bookmarks require relinking without discarding words. Relink/unlink cancel and invalidate old monitoring results. Switching to bundled lists retains the custom link and its progress. Existing version-1 settings remain decodable with the new optional custom-list field.

Added UTF-8/BOM/line-ending/duplicate normalization, 2 MB and 512-character-entry limits, and regular-file validation. Tests exercise real atomic replacements, deletion/recreation, stability/error transitions, malformed input, old settings, and saved custom snapshots. Fifteen Swift tests and the sandboxed arm64 Release build pass; strict code-signature verification passes. New manual bookmark/editor tests are in `Docs/acceptance-matrix.md`. Image-folder repositories and scheduling remain next implementation work; full phase-2 acceptance is not yet complete.


## Implementation log — image-folder repository/manual rotation, 2026-12-11

The user confirms linked-list verification is good and authorizes the next roadmap step. Added read-only bookmarked image-folder selection, persistent folder/filename state, background metadata-cached directory refresh, deterministic numeric filename ordering with wraparound, and Settings/menu Next Image controls. Only supported, bounded, decodable static images are candidates; nested/hidden/symlink files are skipped. Missing/empty/invalid folders never replace the current wallpaper.

Explicit session enablement applies the selected image using the existing independent wallpaper service; linking/scanning alone does not mutate desktop state. Repeated advances preserve the first original URL/options/bookmark per display. Journal transitions retain previous/proposed owned states across interruptions; retry uses the actual current state. Manual changes remove ownership for that display and pause further advances there. New displays are not enrolled without a new explicit session. Folder changes are blocked until current restoration/recovery is resolved. Relaunch retains folder/progress but never silently re-enables mutation.

The current sandboxed arm64 Release build and strict signature validation pass. Four new image-folder/recovery tests are added but not executed because the user declined the compiler-cache permission request. Manual acceptance for this slice remains pending in `Docs/acceptance-matrix.md`. Scheduled advancement is deliberately the following slice; minimum OS/distribution validation and the static-wallpaper limitations remain as previously documented.


## Implementation log — independent scheduling, 2026-12-11

Implemented daily-default word and image schedules with persisted optional Codable interval/due-date fields, preserving earlier development settings. Settings exposes automatic enable/pause, 1–999 minute/hour/day intervals, next-due labels, and paused-state explanations. Days are elapsed 86,400-second intervals. Fresh load seeds a deadline while showing the first word; ordered/shuffle behavior remains unchanged. Selecting/linking a word list resets that stream to avoid immediately skipping its first word.

A single main-actor coordinator polls every five seconds and on wake/Space changes. Word launch catch-up waits for validated bundled content; multiple missed intervals collapse to one advance. Each successful update resets only its stream's deadline, co-saved with word progress/image filename. Wallpaper sessions still require explicit enablement; opening the app or configuring an image schedule never starts wallpaper mutation. Manual changes and empty/all-excluded states preserve their pause behavior. Failed updates retain deadlines and retry no more often than once a minute.

Image work is serialized with busy state and operation identity. Stop & Restore cancels pending work; automatic schedule edits invalidate older scheduled scans before mutation. Scheduled wallpaper failures update status rather than showing repeated modal alerts. A single eligible item can complete an interval without changing its content.

Validation: current sandboxed arm64 Release build and strict signature verification pass with no Swift compiler warnings. Six scheduler tests are provided but not run; the previous compiler-cache permission refusal is respected. New manual schedule/wake/cancellation checks are in `Docs/acceptance-matrix.md`. No app launch or wallpaper mutations were performed by the agent. Image-folder runtime verification, new scheduling acceptance, provider/download integration, login startup, supported minimum OS, and final distribution configuration remain open.


## Implementation log — online lookup/cache, 2026-12-11

The user reports scheduling validation finished and authorizes continuing. Implemented a replaceable async Jisho repository, cancellable bounded ephemeral URLSession transport compatible with the provisional macOS 11 target, exact/common deterministic selection, reading/sense restrictions, JMdict-only attribution filtering, and local romaji using the legacy conversion table. Bundled content remains first; raw words remain visible through missing definitions, network errors, and pending work. No Tatoeba scraping or bulk prefetch is ported.

Added a bounded 256-entry persistent cache with positive/negative freshness and stale-positive offline/error fallback, request pacing, timeout/body limits, HTTP 429 cooldown, and generation/cancellation checks. Settings offers online lookup enabled by default, Retry, Clear Cache, source attribution/license links, and explicit disclosure of custom-word queries. `privacy-policy.md` describes the current Swift data flow. The app now has outgoing-network permission; full JMdict is still excluded.

Live sample Jisho GET returned HTTP 200 and expected JSON. The supplied CDN URL returned HTTP 404 for HEAD and bounded GET; no payload format/hash/schema was guessed, no offline download is enabled, and the endpoint stays centralized in `RicePaperCore/DictionaryLookup.swift`. Full evidence/limitations are in `Docs/provider-validation.md`. Preparing a local indexed artifact can proceed separately; working artifact hosting is required for download acceptance. Provider operational/commercial terms still require release review.

Validation: current sandboxed arm64 Release build and strict signature validation pass with no Swift compiler warnings. Four new parser/cache/romaji tests are added but not run under the earlier test-access constraint. App-level lookup/cache/privacy/cancellation checks remain for user verification. No app launch or wallpaper mutation was performed by the agent. Offline conversion/install/download failures, login integration, minimum OS and final distribution gates remain open.


## Endpoint correction — 2026-12-11

The user supplied the corrected direct URL `https://pub-f490cbf60cc34de296f990cf9bb34d0e.r2.dev/dictionary/JMdict_e_1_09`. Configuration and current endpoint documentation are updated. HEAD returns 200 with 61,415,643 bytes; a 4 KB range GET returns 206 and matches the pinned local JMdict XML prefix exactly. This resolves the earlier incorrect-path 404 blocker. Full remote SHA-256 validation and raw-XML-to-indexed-database conversion/installation remain required; size/prefix equality is not full integrity validation. Historical 404 observations refer to the earlier incorrect URL.


## Implementation log — optional offline dictionary, 2026-12-11

The user confirms previous online validation finished and authorizes continuing. They then explicitly waive source checksum verification because the supplied file is theirs. This supersedes checksum requirements elsewhere in this roadmap for the current direct-artifact flow. The installer does not compute/compare a source checksum; it still validates transfer completion, source byte count/header, XML structure/entry count, schema, and the generated SQLite database before installation.

Implemented shared native streaming JMdict conversion into schema-1 SQLite entry/term indexes, preserving writing/reading/no-kanji/sense restrictions and English glosses, with deterministic exact/common/entry-ID matching and local romaji. External entity resolution is disabled; full XML is parsed only once during explicit indexing, not at lookup. `Tools/Dictionary/README.md` documents reproducible builds and data attribution/conversion metadata. Full downloaded and pinned sources both converted successfully: 214,491 entries, 486,820 terms, 90,238,976-byte SQLite output. SQLite validation/index-plan checks and representative written/kana/missing lookups passed; repeated outputs were identical using the current toolchain. No source checksum was computed or compared.

Settings now has explicit download/reinstall, download/indexing progress, cancellation/retry, installed version/usage, and Remove Download. The installer requires 512 MB free space, stages outside the installed path, retains an existing dictionary until replacement validates, atomically renames the final database, and cleans interrupted staging on launch. No automatic download/update is scheduled. Installed data is durable Application Support data; source XML and full generated DB remain excluded from app resources. Cache clear does not remove installed data.

The repository checks installed metadata/schema before online cache/provider access on each lookup. Installed data works without internet/preflight; misses remain raw with no provider calls. Invalid installed databases fail closed with a repair/remove error. Installation/removal invalidate in-flight UI lookups; read-only SQLite handles remain safe through atomic replacement/removal.

Current sandboxed arm64 Release build and strict signature checks pass with no Swift compiler warnings. Four offline XCTest cases are added but unexecuted under the earlier test-access constraint. New app-level progress/cancel/disk/corruption/offline-network-isolation/replacement/removal checks remain for user validation. Remaining roadmap work includes login startup/Dock/preferences/help polish, complete accessibility/render/release validation, minimum OS evidence, and final distribution configurations/signing.


## Implementation log — launch/Dock/Help/About, 2026-12-11

Added saved Dock visibility (default hidden), regular/accessory activation-policy integration, Dock reopen-to-Settings, native app/Edit/Window/Help menus, a local user guide, and version/build/original icon/content/dictionary credits in About. New optional Codable application preferences preserve existing version-1 development settings.

Launch-at-login defaults to requested-on. On macOS 13+, SMAppService.mainApp status is read directly. A first registration attempt is durably recorded before the call; rejection, requires-approval, or later system disable never trigger repeated automatic re-registration. Settings exposes actual system state, Open Login Items, explicit retry of the saved preference, and register/unregister toggles. No helper, AppleScript, private deep link, or hardcoded application path is used. On macOS 11–12, automatic registration is unavailable and Help/Settings provide manual System Preferences → Users & Groups → Login Items setup. The deployment target stays 11.0; older-OS support and this fallback still need hardware/runtime evidence.

Validation: sandboxed arm64 Release build, strict signature validation, and bundle icon/name/version/deployment inspection pass without Swift compiler warnings. Three new policy/default/backward-compatibility tests are added but not run under the prior test-access constraint. The agent did not launch this revision or change system login items; the one-time default request occurs when the user runs it. Signed/login/logout/system-disable/app-replacement behavior, Dock/UI accessibility, and both distribution channels remain verification gates. Offline installer runtime checks remain pending separately; no acceptance was inferred from the request to continue.


## Implementation log — production configurations and release audit, 2026-12-11

Added root `RicePaper.xcodeproj` with one app target referencing the shared implementation under `Prototype/`, shared RicePaper-Direct/RicePaper-AppStore schemes, Debug, Release-Direct, and Release-AppStore configurations. The original development project remains intact. Debug uses a distinct development identifier; release identifiers provisionally reuse `com.fathoms.RicePaper`. Team/release identifier/version confirmation is still a packaging gate; no data migration was introduced.

Direct release signing intent is Developer ID Application/manual; App Store intent is Apple Distribution/automatic. Both are sandboxed, arm64-only, hardened, and disable base debugger injection/get-task-allow; no JIT exceptions are carried forward. Local validation uses explicit ad-hoc overrides, never distribution-signing claims. Both release configurations build and pass the new repeatable audit for channel, architecture, strict signatures, entitlements/runtime, explicit resource allowlist, and bundled notices. Distribution mode rejects ad-hoc artifacts. Actual team/profile signing, notarization/stapling, App Store validation and installation remain unperformed release gates.

Added maintained third-party notices and a reproducible sync script for small readable offline notices. Both projects bundle Privacy Policy and Third-party Notices, available from Help with keyboard-dismissable sheets. Full JMdict XML/indexes remain outside app resources. The original development Release build also succeeds with the shared Help/resource changes. `README.md` documents development vs release workflows/containers; `Docs/release-readiness.md` consolidates remaining evidence without converting pending manual checks into passes. The automated domain suite remains unexecuted under the earlier test-access constraint. No app was launched and no login, wallpaper, provisioning, upload, or publication state was changed by the agent.


## Implementation/validation handoff — 2026-12-11

The user authorized remaining local QA but explicitly deferred signing because certificates are not ready. After the executed checkpoint they took ownership of further testing/validation and directed the agent to focus on implementation. No subsequent validation is claimed for the final controls/refactors.

Executed checkpoint: 50 Swift cases and 3 parser cases passed. Added meaningful repository/transport/storage coverage for offline no-provider misses, corrupt installations, cache persistence/clear races, cancellation, HTTP/MIME/body limits, complete-but-invalid XML, incomplete transfers, interrupted conversion, SQLite-full failures, atomic replacement/old readers, and removal. A mistaken test timestamp was corrected. Streaming indexing profiling measured 6.29 seconds and approximately 196.3 MB maximum RSS on the M4 Pro host, not a long-running UI benchmark. Fifteen baseline render fixtures and bounds tests cover anchors, long text, hidden content, multiple sizes, and 1x/2x output. Shared layout now reserves space for every enabled field and uses ellipses instead of pushing later fields out of view.

Final implementation adds light/dark/backed text appearance, accessible preview values and contextual controls, and explicit backup/reset of unreadable settings without altering wallpaper recovery/downloads/system login state. Production names are `WallpaperService` and `RicePaperCore`; network/storage implementations are in the testable core. Official CC license text is bundled. The separate EDRDG documentation download was declined; the group/source/license links remain available and no alternate fetch was attempted. The end-to-end QA-runner invocation was also declined; the runner exists but is not claimed validated as a whole.

Implementation checkboxes above now reflect actual code/evidence. Acceptance, hardware/oldest-OS, interactive installer/login/VoiceOver, extended resource use, final legal/provider documentation, and signed distribution gates intentionally remain open. See `QA/README.md` for exact checkpoint scope and `Docs/release-readiness.md` for the remaining user/external gates. The roadmap is not falsely marked entirely complete.


Final implementation detail: automatic image advancement now pauses after an application/progress-persistence error. The user can resume through a successful manual Next Image or an explicit schedule change; failure no longer permits repeated desktop advances against an uncommitted progress file. Final controls, resets, error-pause policy, and module/service renames await user validation by explicit instruction. No further test/build run was performed after that instruction.


## Menu-bar presentation correction — 2026-12-11

The user supplied the current flat menu and legacy control-panel screenshot, and explicitly requested the latter presentation. Implemented an icon-anchored native NSPopover with dark vibrant material, the existing large logo/name/version/author header, aligned image/word selectors and Choose buttons, six stacked text checkboxes, a nine-button graphical placement grid, independent size sliders, text appearance, ordered/random radio controls, compact schedule rows, a collapsible compact preview, and pinned Next Word/Next Image actions. The popover fits available display height and scrolls its controls when needed. Saved values and existing model actions are shared with the full Settings window.

The primary status icon no longer opens an NSMenu. Prototype diagnostics (static wallpaper test, overlay toggle, display rebuild) are removed from its presentation. Additional app/dictionary/login/privacy/exclusion/Help/About/Quit controls remain accessible via the footer gear and the existing Settings window. Settings use immediate persistence; no inert legacy Apply button is added. The active image picker reflects whether folder wallpaper changes are actually enabled, with an explicit Enable action after linking a folder. Menubar clicks are explicit foreground actions; desktop overlay windows retain their non-key/click-through behavior.

Both production and development project references include the shared popover source. No test/build/app launch was performed, respecting the user's instruction to own validation. The new popover/UI layout and system presentation await user validation.


## Publishing folder reorganization — 2026-12-11

The user explicitly requested a publishing-ready structure and rejected the unnecessary separate-development-project organization. Moved all app code/resources into `RicePaper/`, shared logic into `RicePaperCore/`, tests into `RicePaperTests/`, and support code into `Tools/`. The root `Package.swift`, `Configuration/Development.entitlements`, docs, content-audit output, legal generation, fixture references, and Xcode navigator/file/build paths now use the single production layout. `RicePaper.xcodeproj` is the only app project. The redundant project/duplicate configuration were removed from the publishing tree; a temporary rollback copy is outside the project at `/tmp/ricepaper-layout-before-publishing`.

No application source, icon, vocabulary, dictionary input, test, tool, or QA evidence was discarded. Bundle identifiers and settings schema were not changed. Historical logs retain their original recorded paths; current instructions use the new structure. This is a source organization change, not a new app implementation. No tests, builds, app launch, or runtime validation were performed, respecting the user's ownership of validation.


Content-pipeline portability: copies of the approved raw Core6K CSV and word lists now live under `Data/Content/Source`. The importer reads those local inputs and writes the content audit outside app resources, so the Swift project no longer needs a neighboring C# checkout to regenerate lightweight content. Existing recorded provenance values were retained; no content or checksum validation was run.


First-release clarification: the user reiterated that no user migration is needed because the app has never been released. Storage paths are now centralized in `RicePaperCore/RicePaperPaths.swift` using Application Support/RicePaper and Caches/RicePaper. There is no importer, migration routine, or compatibility fallback for earlier development storage. No existing on-disk app data was read, copied, or deleted by this cleanup.
