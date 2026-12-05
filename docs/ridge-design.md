# Ridge in Flutter

Ridge uses a Flutter design system inspired by Table Mountain. Existing CampusM, Outlook, alerts, shuttle and directory integrations remain the data sources. The prototype’s example student, grades, assignments, weather and live feeds are not presented as real account data.

## Where to change the design

| Concern | Source |
| --- | --- |
| Day/night semantic colours, course colours, fonts, dimensions, Material defaults | `lib/theme/ridge_theme.dart` |
| Buttons, press feedback, cards, rows, glyph tiles, chips, segments, notes, empty states, entrances and page headers | `lib/ui/ridge_components.dart` |
| Landscape contours, sandstone faces, sky phases, solar calculations, stars and ridge loader | `lib/ui/campus_landscape.dart` |
| Floating dock, sun hop, modal route motion | `lib/ui/ridge_navigation.dart` |
| Activation-aware entrances, replay and shared cascade | `lib/ui/ridge_motion.dart` |
| Shimmering skeletons and shared card loading states | `lib/ui/ridge_skeleton.dart` |
| Inbox rows, skeleton, partial-sync note | `lib/features/mail/mail_widgets.dart` |
| Pull-to-rise threshold and refresh haptic | `lib/ui/ridge_refresh.dart` |
| Grade rings and results summary | `lib/ui/results_summary.dart` |
| Tab state, scroll retention and notification routing | `lib/app/ridge_shell.dart` |
| Shared SAST clock | `lib/core/campus_clock.dart` |
| Biometric system integration and preferences | `lib/core/device_security.dart` |
| Personal timetable and notices shared between Today and Schedule | `lib/data/schedule/campus_briefing.dart` |
| Live catalogue, nested guides, map models and profile caches | `lib/data/campus/uct_content.dart` |
| Reusable service routing, native HTML guide reader and official web applications | `lib/features/services/` |
| Geographic campus map and place details | `lib/features/campus/live_campus_page.dart` |
| Calendar reminder planning and local scheduling | `lib/core/calendar_reminders.dart` |

Use `context.rc` for colours and `RidgeType.display(...)` / `RidgeType.mono(...)` for specialised typography. UI text uses bundled Geist; display uses Fraunces with the reference’s optical/softness axes. Font licences live alongside the assets. Phosphor Icons 3 replaces the original prototype’s Flutter icon package, which cannot compile against this SDK's final `IconData` class. `figma_squircle` provides the continuous corners; `flutter_slidable` provides mail swipe actions; `local_auth` provides native biometrics.

A button's shape, colour, padding and press behaviour come from `RidgeButton`, rather than being duplicated per screen. `RidgeGroup` and `RidgeRow` similarly define the common services/settings list treatment. Material defaults also style the existing authenticated service readers and forms.

## Implemented interactions

- Today / Schedule / Campus / Amathuba / Hub floating dock, separate global search, 440 ms amber-dot hop, selection haptics, fade between tabs, retained tab state and scroll positions; re-tapping a scrollable tab returns to the top.
- 0.97 press scale in 160 ms; 400 ms entrances with 35 ms staggering, capped at eight delay steps; inactive tabs wait for activation and replay on re-entry; animated filter colours and segmented thumbs.
- 400/240 ms page pushes/exits with a 22% retreat and 8% dimming of the underlying page, native back gestures, rising search/safety/welcome modals, animated sheets and expanding Campus place details. Reduced motion uses fades and suppresses spatial animation, hops, parallax, sun rise and twinkling.
- SAST sky sampled by one minute clock; 600 ms colour interpolation; seasonal Cape Town sunrise/sunset; an arcing sun/crescent; independently animated stars; header/sun/back-ridge parallax.
- 2.4 second welcome sun rise. Detailed peak/plateau contour with clipped low-contrast cliff faces and a distinct foreground foothill, avoiding overlapping copies of the same silhouette.
- 90 px pull-to-rise threshold with light haptic, ridge loading indicator and refreshed content entrances.
- 900 ms grade-ring draw, stable course colour hashing, numeric-only unweighted results summary and explicit provisional wording.
- Mail follows the prototype’s large collapsing title, address subtitle, compact All/Unread/Flagged chips, tinted initials, text-inset dividers, semibold unread senders and Atlantic dots. A compact folder sheet and expanding search retain the original services. Initial loading shimmers; fresh rows cascade; refresh errors preserve the last readable inbox. Swipe actions mark read and flag/unflag through Graph. Infinite pagination and the attachment readers remain available. Compose opens Outlook’s composer.
- 1.2 second safety hold with progress ring, haptics at start/400/800/1200 ms and release/move-out cancellation. Screen-reader activation opens a confirmation. It opens the dialler; it does not automatically share location. CPS number verified against [UCT emergency contacts](https://www.uct.ac.za/contacts-maps/emergency-contacts) on 14 November 2026.
- Optional native biometric offer for enrolled devices, breathing glyph with expanding scan rings, success confirmation, app-wide gate over the Navigator, automatic initial prompt and re-lock after five minutes away. Personal content is covered in the app switcher when biometric unlock is enabled. The institutional SSO flow remains authoritative; no password form or simulated token store was added.

The Amathuba learning snapshot uses a warm semantic surface beneath a quiet section heading, neutral counters with local time-window labels, a published next-deadline preview and a View work link for undated activities. Nonzero overdue counts get a small attention marker; zero and unknown counts remain visually neutral. Metrics stack at larger text sizes and retain explicit screen-reader actions.

## Data and platform boundaries

- Schedule uses a compact agenda with start/end times in a left rail, borderless compact rows, small course-colour markers, readable lecture/workshop labels, duration and published venues. Empty hours and missing-location separators are omitted; overlapping events remain separate, and every row opens the full published detail.
- Schedule requests all configured calendar feeds for the selected SAST week rather than filtering Today’s current fortnight. Previous/next week and Go to date support historical and future dates; Today returns to the current date. A bounded in-memory week cache clears on session changes and rejects stale responses from other weeks/accounts. The event parser supports UCT’s live `desc1`/`desc2`/`desc3` fields alongside modern description aliases, and retains published location codes/addresses. Course titles supply a missing course-code field for the Classes filter. Failed/partial loads expose errors and retry rather than claiming an empty calendar.
- Campus uses `flutter_map` with UCT’s real geographic positions and campus/category inventory. A compact search/campus/category toolbar and dismissible place preview leave the map visible; no place is selected automatically. Nearby pins cluster at fixed zoom levels in world coordinates, with cached membership and geographic centres, stable marker keys and a small zoom-boundary dead band. Fractional zoom, panning and rotation do not reshuffle bubbles; groups split or merge only when crossing a zoom band. Co-located places open a list. Campus-wide search matches names, published notes and categories; a keyboard-aware directory includes All, Saved, Recent (the last 12 opened places, stored on-device) and Nearby. Nearby requests device location only after an explicit tap and sorts mapped places by straight-line distance. Campus/category changes fit the visible map area. Full details retain published notes/photos, external walking directions, bookmarks, a copyable place/map link and official maps. Map-tile failures offer retry while the bundled directory stays usable. The PCAVAIL availability endpoint is queried for live lab categories; failures are shown without fabricating occupancy.
- Jammie uses a stop-first departure board with SAST countdowns, combined route patterns, date/holiday planning, remembered boarding stops, saved-route priority, published stop-order sheets, copyable trips and complete timetable access. Public sources refresh on entry/resume and every five minutes while visible; failed refreshes retain readable cached data. Guide notices update service periods independently of table download timestamps, and out-of-period schedules suppress the next-bus card. This is a published-schedule feed; vehicle GPS, arrival predictions and notifications are not supplied.
- Jammie journey planning connects offline campus/stop search, explicit Photon place search and optional device location to published same-row trips and one same-stop transfer. A timeline shows real boarding/alighting times, changes and final walking links; the route table cannot silently establish an untimed return leg. Geographic stop matching uses straight-line proximity, with community stop pins distinguished from nearby campus landmarks. Place details can open the planner with their destination selected. No bus road geometry or walking time is fabricated.
- Library catalogue search, filters, details, reading list/history, account and renewal use native Flutter readers backed by the live Primo APIs. Quick Polls and Financial Aid FAQ also use native screens with live UCT data. Other institutional forms retain their configured service destination; no library occupancy numbers are fabricated.
- Today uses real upcoming timetable entries and campus notices when connected. Amathuba has a separate feature module. Its ongoing Pulse integration is documented in that module; no mock assignment records are presented as live data.
- The Student Card entry retains UCT’s published card guides, bookings, replacement/access information and FAQs. The original entry did not provide a digital card barcode. Radio opens the current university streaming destination. Unavailable service content is reported rather than guessed.
- Android debug builds are validated. iOS configuration includes Face ID permission and navy launch colour, but iOS runtime/biometrics require testing on Apple hardware. Real biometric prompts, UCT SSO and phone dialling require device verification; automated tests do not place calls or access a real account.

## Validation

Run `flutter analyze`, `flutter test`, and `flutter build apk --debug`.

The suite covers existing session/mail/content/data behaviour plus redesigned navigation, real-directory search, saved routes, theme persistence, small/landscape/tablet layouts at 150% text, seasonal solar times, overlapping schedule entries, safety cancellation and refresh threshold behaviour.

To regenerate visitor-mode rendered previews with the bundled fonts:

```sh
flutter test test/widget_test.dart --dart-define=RIDGE_SCREENSHOTS=true
```

Previews are written to `/tmp/ridge-*.png`. Reviewed copies are under `research/ridge-previews/`. Campus previews contain visitor content only; inbox previews and entrance frames use synthetic test messages.


To capture the inbox, including its actual stagger frames:

```sh
flutter test test/mail_design_test.dart --dart-define=RIDGE_SCREENSHOTS=true
```

The animation lifecycle regression tests are in `test/ridge_motion_test.dart`. They check deferred activation, replay, the 35 ms cascade and reduced motion. `test/mail_design_test.dart` checks the mailbox layout, flag updates, filters, skeleton-to-row entrance, failed-refresh retention and narrow/night layouts.
