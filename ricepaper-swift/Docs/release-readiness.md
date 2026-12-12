# Release readiness

Updated 2026-12-11. Current artifacts are local validation builds, not distributable releases.

| Area | Evidence/status | Remaining gate |
| --- | --- | --- |
| Production project | Shared code, Debug/Direct/App Store configurations and shared schemes | Final identifier/team/version confirmation |
| Both release configurations | Local ad-hoc arm64 builds pass | Blocked/deferred by user: signing certificates are not ready |
| Bundle audit | Channel, architecture, signature, sandbox, runtime, debugger/JIT exclusions, resource allowlist pass | Run distribution mode on real signed exports |
| Small default bundle | Only icons, normalized lightweight content, legal notices; no full dictionary | Recheck final exported artifacts |
| Notices | Privacy/attribution/conversion notices bundled and accessible offline in Help | Full CC license bundled; separate EDRDG documentation fetch declined; final provider/data review pending |
| Offline installer | Converter/indexed artifact previously validated | User installer/cancel/disk/corruption/replacement/removal/network-isolation checks |
| Login/Dock/Help | Implementation/build verified | User runtime and signed login/system-disable/logout/app-replacement checks |
| Automated suite | Core/repository/transport/storage/render/policy suite executed | 50 Swift + 3 parser tests passed at checkpoint; user to rerun after final UI/rename changes |
| Visual/accessibility | Existing controls/preview implemented; new notice sheets keyboard-dismissable | 15 baseline render fixtures inspected; new styles and manual keyboard/VoiceOver pending |
| Desktop hardware | Earlier user sign-offs recorded in acceptance matrix | Document exact tested OS/display/Spaces/sleep/reconnect configurations |
| Minimum OS | Compiles targeting macOS 11; automatic login API guarded to 13+ | Actual older-OS test evidence and fallback acceptance |
| Direct distribution | Developer ID config and audit path prepared | Sign, notarize, staple, assess, install/replace on clean system |
| Mac App Store | Distribution config and audit path prepared | Signed archive validation, store packaging/submission/install |

The user's earlier validation statements remain accepted for their stated slices/setup. They are not expanded into unknown OS/hardware coverage or new offline/login/notice checks. No credentials, team selection, provisioning changes, upload, or publication is implied by these local builds.


User instruction update: complete local QA with signing deferred; then stop agent-driven testing/validation and focus on implementation. The executed checkpoint is recorded in `QA/README.md`. Final appearance controls, unreadable-settings recovery, automatic-image error pause, and production/core renames are implemented and await user validation. This supersedes older “tests unexecuted” entries while preserving their history. No remaining external/release gate is checked off by inference.


Publishing layout: one Xcode app project, `RicePaper.xcodeproj`. Code, bundled resources, core, tests, tools, input data, documentation, and QA evidence are separated as described in the root README. Source locations, Xcode navigator/build references, package paths, fixture paths, content import outputs, and legal-notice generation paths have been updated. The duplicate project is not included. Further validation remains assigned to the user.
