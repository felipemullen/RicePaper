# Development guide

Commands below run from the parent directory containing `ricepaper-swift/`. The Swift project includes its own content-pipeline inputs and does not depend on a neighboring legacy checkout. Open `ricepaper-swift/RicePaper.xcodeproj` and use either shared scheme with Debug to run locally. There is only one app project. The shared-core Swift package is at `ricepaper-swift/Package.swift`.

## Source and resource ownership

Application/UI code is in `RicePaper/`, shared code in `RicePaperCore/`, and tests in `RicePaperTests/`. Both distribution configurations compile those same sources. The app resource phase explicitly includes `RicePaper/Resources/Assets.xcassets`, `content.json`, and `Legal/`; it does not include source datasets, audits, tests, tools, or QA output.

The normalized vocabulary is produced by `Tools/Content/import_content.py`, which reads the port-owned inputs in `Data/Content/Source`. Those inputs were copied from the original user-authored legacy content. Its audit is written to `Data/Content/content-audit.json`, outside app resources. Full JMdict XML remains under `Data/JMdict`; conversion is documented in `Tools/Dictionary/README.md`.

The root privacy/third-party Markdown files and official CC license in `Data/Licenses` are maintained sources. `Scripts/sync_legal_notices.py` generates readable copies under `RicePaper/Resources/Legal`. Help opens those copies offline.

## Commands for the user's validation

```sh
swift test --package-path ricepaper-swift --scratch-path /tmp/ricepaper-core-tests
python3 -m unittest discover -s ricepaper-swift/Tools/Content -p 'test_*.py'
python3 ricepaper-swift/Tools/Content/import_content.py
python3 ricepaper-swift/Scripts/sync_legal_notices.py
```

A repeatable local runner is available at `Scripts/validate_local.py`; `--plan` prints its commands without running them. It does not launch the app, modify login items, download dictionary data, or publish a release. The runner has not been validated end to end. Historical executed results are recorded in `QA/README.md`.

Local release-structure builds use explicit ad-hoc overrides:

```sh
xcodebuild -project ricepaper-swift/RicePaper.xcodeproj -scheme RicePaper-Direct \
  -configuration Release-Direct -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ricepaper-direct-build \
  CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= build
python3 ricepaper-swift/Scripts/audit_release.py \
  /tmp/ricepaper-direct-build/Build/Products/Release-Direct/RicePaper.app --channel direct

xcodebuild -project ricepaper-swift/RicePaper.xcodeproj -scheme RicePaper-AppStore \
  -configuration Release-AppStore -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/ricepaper-store-build \
  CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= build
python3 ricepaper-swift/Scripts/audit_release.py \
  /tmp/ricepaper-store-build/Build/Products/Release-AppStore/RicePaper.app --channel app-store
```

These are local validation apps, not distributable signed releases. The audit checks channel/identifier, arm64, strict signature integrity, sandbox/network/bookmark permissions, hardened runtime, debugger/JIT exclusions, resource boundaries, and bundled notices. Distribution mode (`--distribution`) rejects ad-hoc signatures; Direct distribution additionally checks stapling and Gatekeeper. App Store submission/install verification remains separate.

## Settings and system integration

This app has not been released. Production storage is centralized in `RicePaperCore/RicePaperPaths.swift`: durable state under Application Support/RicePaper and regenerable data under Caches/RicePaper. No old development data or legacy app data is imported. Bundle identifiers are unchanged by the folder cleanup.

Launch at login uses ServiceManagement on macOS 13+ and records a default registration attempt before calling the system. System disable/rejection is respected; retry is explicit. macOS 11–12 has documented manual login setup. The provisional deployment target remains 11.0 until actual older-OS validation is available.

The dictionary download remains explicit and uses the supplied raw XML without checksum verification, as requested. Installation validates completion/size/XML and the indexed database. The full dictionary is never a build resource.

The user owns further tests/builds/runtime validation. Source/project reorganization itself was not built or run by the agent.
