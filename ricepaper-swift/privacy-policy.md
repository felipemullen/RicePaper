# Rice Paper native development build: privacy

Updated 2026-12-11. This describes the current Swift implementation; it supersedes legacy claims that no third-party services are used. Final distribution disclosures remain part of release preparation.

## Vocabulary lookup

Rice Paper uses bundled vocabulary first. If a valid offline dictionary is installed, it resolves other words locally and does not query a provider, including for unmatched words. Without an installed dictionary, it checks a local cache and, with **Look up missing definitions online** enabled (the default), sends that word as an HTTPS query to `jisho.org`. This includes custom-list words. Jisho receives the query, normal network metadata such as your IP address, and a Rice Paper application User-Agent. Rice Paper does not upload the list file, surrounding words, wallpaper, bookmarks, or settings. Only the current word is requested; there is no bulk lookup/prefetch or sentence scraping.

Settings → Dictionary & Privacy lets you disable online lookup, retry a lookup, and clear cached definitions. Disabling online lookup cancels pending work and uses bundled/cached details. A request already sent cannot be recalled. Retry explicitly refreshes an uncached/non-bundled word when online lookup is enabled. Clearing the cache does not itself issue another lookup. Online queries are paced at no more than one start per second, with a one-minute cooldown after HTTP 429. Requests time out and have a 1 MB response cap; redirects, cookies, shared URL caching, and saved credentials are not used.

## Local data

Small preferences, list progress, exclusions, linked-file/folder bookmarks, and the last valid custom-word snapshot are stored in the sandbox's Application Support directory. Original wallpaper URLs/options and bookmarks are recorded there for recovery during an explicitly enabled wallpaper session. If unreadable settings are explicitly reset, a local backup of that settings file is kept before replacement; it can include the last valid linked-word snapshot. Linked files/images remain at their selected locations and are read, not edited.

The dictionary cache in the sandbox's Caches directory contains queried words, positive definitions or negative results, and fetch/access times. It is limited to 256 records. Positive results are refreshed after 30 days; negative results expire after 10 minutes. Previously cached positive definitions remain usable when online lookup is disabled or a refresh fails. Caches may be removed by macOS or by Clear Cached Definitions. No application analytics, telemetry, or query logging has been added. System/network service diagnostics remain outside the app's control.

## Sources and offline downloads

Online dictionary results are selected from Jisho's JMdict-attributed data; Wikipedia-only/non-JMdict results are excluded. JMdict is credited to the Electronic Dictionary Research and Development Group under CC BY-SA 4.0. Rice Paper selects/formats senses and converts readings to romaji locally. See [Jisho](https://jisho.org/about) and the [EDRDG license statement](https://www.edrdg.org/edrdg/newlic.html).

Settings offers an explicit offline dictionary download from `pub-f490cbf60cc34de296f990cf9bb34d0e.r2.dev/dictionary/JMdict_e_1_09`. The CDN receives your IP address and normal request metadata, but no vocabulary query or list content. The source download is 61.4 MB and is indexed locally. No CDN request or download happens on launch or lookup; reinstall/update is explicit. The source and incomplete staging data are removed after success/cancellation/failure; abandoned staging data is cleaned on relaunch.

The installed indexed dictionary (about 90.2 MB for this snapshot) is durable data in Application Support, not Caches. Installed version/disk usage and Remove Download are available in Settings. Clear Cached Definitions does not remove the installed dictionary. Removal returns lookups to the saved online preference and cache behavior. An invalid installed database yields a recoverable error instead of silently sending that word online.

## Application integration

Dock visibility and the desired launch-at-login preference/initial-attempt marker are stored with local settings. On macOS 13+, Rice Paper uses Apple's ServiceManagement API to register its own main app, subject to macOS approval/status. It attempts the default request once and respects later system disabling; retries are explicit. This is local macOS integration and does not send the vocabulary list to a service. On macOS 11–12, login setup is manual in System Preferences. Help/About are local windows; source/license links open external pages only when clicked.
