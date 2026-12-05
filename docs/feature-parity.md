# Ridge service parity with UCT Mobile

Audit target: the supplied UCT Mobile APK, package `com.ombiel.campusm.uct`, version 11.42.3, running in Waydroid. Published CampusM content was captured and checked on 14 November 2026. Only this Flutter app’s own UCT session is used for its authenticated requests.

## Coverage

All 28 current menu definitions are accounted for. The original favourites container is represented by Saved; the remaining 27 entries are navigable through All UCT services. The bottom dock includes native Amathuba alongside Today, Schedule, Campus and Hub. Reusable routing also handles future menu entries through their published actions, content trees, AEK component definitions, feeds or banners.

| Original entry | Implementation |
| --- | --- |
| Emergency | Native dialler action from the mobile-specific configuration override; the persistent Ridge safety flow is also retained |
| Campus Safety | Current UCT Campus Protection Services application, with the full campus/emergency contact list |
| Welcome | Native guide tree, including English, Afrikaans and isiXhosa |
| UCT Shuttle | Native published timetables plus the full current guide, status notices, route maps and embedded sources |
| Maps | Geographic Flutter map, six campuses, 203 published positions, categories, search, notes/photos, favourites, device location, distances and directions |
| UCT Libraries | Native catalogue search, filters, pagination, details, reading links, local saved records/history and delegated library account/renewal integration |
| UCT email | Redesigned native Outlook inbox/reader and official Outlook composer/fallback |
| Careers Service | Current configured MyCareer destination |
| Amathuba | Separate Amathuba feature module, with the official university service available as fallback |
| FAQ: Student Financial Aid | Native live FAQ categories, search, answer expansion and bookmarks |
| Career Guide | Published current banner destination |
| UCT Radio | Current guide destination and university streaming page |
| Clubs | Current configured UCT application |
| Societies | Current configured UCT application |
| UCT Writing Centre | Native guide, services/resources/contacts, booking links and PDF instructions |
| UCT Chatbot | Published WhatsApp destination |
| Quick polls | Native open polls, response form, history and configured information/results views |
| OIC Case Reporting | Native information guide and official case-reporting form |
| Resource Booker | Current configured booking application |
| UCT news | CampusM RSS reader and article navigation |
| Course Results | Native term selector and results reader; product ID follows live configuration |
| PG Events | Published postgraduate calendar destination |
| Phepha Apha-eFHS | Published handbook destination |
| Student Card | Native card guide, booking, replacement, access, discounts and FAQ pages; original place/deep links retained |
| Student / Staff Login Favorites | Saved services, places and shuttle routes |
| Fee Account | Native fee reader using UCT’s configured service |
| Timetables | Native weekly reader and Ridge schedule, calendar feeds, event details, venues and online meeting links |
| Student Wellness | Native guide and current medical/psychological appointment destinations |

Additional settings: student/staff, guest and prospective profiles; distance units; service list/grid views; show/hide/reorder with mandatory-service restrictions; bookmarks; calendar reminders (off, event time, 5/10/15/30 minutes, 1/2 hours, 1 day or 1 week); terms; privacy; feedback/problem/idea forms; sharing; account sign-out. Existing redesigned appearance, welcome, biometrics and inbox motion remain in place.

## Live updates

- `/campusm/startupmep/<profile>` supplies the catalogue, actions, component references and integration routing metadata.
- `/campusm/pg/<profile>` supplies nested guide content, current links, shuttle status and published workbooks.
- `/campusm/mapsdata/<profile>` supplies campus/category and geographic position inventories.
- Public content refreshes on launch/resume, with a 15-minute freshness window and manual refresh. Each profile has a separate cache. Incomplete replies do not partially replace the last working copy.
- New/changed shuttle workbooks and service-day tabs are discovered from the guide. Opening a route refreshes stale published departure tables. Operating dates come from the source notices.
- Library, Quick Polls and Financial Aid FAQ use native Flutter readers. The library base URL/view and FAQ/help content come from current CampusM configuration; catalogue/account data comes from Primo REST APIs, and polls/history/submissions use CampusM’s poll endpoints. Those three entries never open the legacy portal shell. Other institution-hosted booking/reporting applications retain their configured destination.
- Cookies remain in the platform WebView store; personal API responses and delegated mail tokens are excluded from the public-content cache.

## Verification

Automated coverage is in `test/uct_content_test.dart`, the existing regression suite and the read-only device audit `integration_test/service_parity_test.dart`. The content tests check every configured entry, map references, route-source discovery, live additions, routing-ID changes, per-profile caching, freshness, malformed replies, account-switch races, ordering and reminder planning. Widget tests exercise map search and navigation across narrow, large-text, landscape and tablet layouts.

The device audit requires an existing sign-in in this Flutter app. Keep the installed app and its session:

```sh
flutter test integration_test/service_parity_test.dart -d <device> --no-uninstall
```

The audit is read-only. It does not submit polls, incident reports, bookings, feedback or email. Original-app settings and guide structure were inspected in Waydroid. Live authenticated catalogue, guide and map requests returned HTTP 200. The earlier hosted-product audit passed, and has been replaced by a native-reader audit after the native-UI requirement. The final native device audit passed: library search returned 20 records on the first page; loans, requests, charges and notices endpoints loaded; open polls and two response-history records loaded; a live FAQ answer expanded natively; guide readers and geographic map details rendered; and the news API returned ten items. No WebView was present in the Library, Polls or Financial Aid screens.

## Practical limits

- PCAVAIL returned HTTP 500 during the audit. Lab categories query that source and expose an unavailable state; no occupancy numbers are invented.
- Android alert delivery uses the existing authenticated periodic background check rather than the original app’s private Firebase registration. It can be delayed by Android scheduling. Calendar reminders use local notifications, refreshed from synced events.
- Official service forms retain their institution-hosted UI and permissions. Transactional success requires a real submission and is deliberately outside the read-only audit.
- iOS location, sharing, cookie and notification bridges are included but need Apple-device runtime testing.
