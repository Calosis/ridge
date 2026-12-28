# Working on Ridge

For everybody who changes Ridge or builds on it, people and coding agents alike. Ridge is a Flutter app for students at the University of Cape Town, and it isn't made or run by UCT. It should make a day on campus easier: find the building, catch the Jammie, know what is due.

Much of Ridge works without a UCT account. Keep it that way, and always say clearly how fresh and how certain something is.

## Where things are

| Path | What is in it |
| --- | --- |
| `lib/main.dart`, `lib/app/` | Start, the shared store, the account, the tabs and links into the app |
| `lib/features/` | The pages, one folder for each thing a student does |
| `lib/api/` | Everything that talks to UCT and other services |
| `lib/data/` | Models, reading what the services send, saving it on the phone |
| `lib/data/live/` | Reading UCT's public pages while the app runs |
| `lib/core/` | The campus clock, reminders, device security, the feed for the home screen widgets |
| `lib/theme/`, `lib/ui/` | Colours, type, shared components, page transitions |
| `lib/ui/landscape/` | Table Mountain, the sky, the weather and the painted scenes |
| `android/`, `ios/` | The native parts: sign-in sessions, files, alerts and widgets |
| `test/`, `test/gallery/` | Tests, and pictures of the pages |
| `integration_test/`, `tools/` | Checks on a signed-in device, and scripts that make artwork and fonts |

Home is called `today` in the code. Its tiles are in `lib/features/today/tiles`, the pins in `lib/features/today/pins`, and `today_moment.dart` decides what stands first.

Before you add something new, follow a feature that is like it from its page to its store and its client. Keep things in their feature until a second feature needs them.

## Where the information comes from

| What | From | Code |
| --- | --- | --- |
| Classes, results, fees, notices, polls, map places, term Jammie times | CampusM, the service behind UCT Mobile. Mostly for signed-in students | `lib/api/portal/student_portal.dart`, `lib/data/campus/uct_content.dart` |
| Courses, work, marks, discussions | Amathuba (Brightspace) | `lib/api/amathuba/` |
| Mail | Outlook | `lib/api/mail/` |
| Exam timetable and seats | UCT's exam timetable site | `lib/api/exams/` |
| Library hours, events, term dates, clubs, guides, buildings, holidays | Public pages of UCT and the government | `lib/data/live/`, and the sources of each feature |
| Vacation Jammie times | PDFs on UCT's shuttle page, read on the phone | `lib/data/shuttles/` |
| Library catalogue and loans | Primo | `lib/api/library/` |
| Map, weather, address search | OpenStreetMap, Open-Meteo, Photon | `lib/api/maps/`, `lib/api/weather/`, `lib/api/shuttles/` |

- What changes from term to term is read from the official page while the app runs, never typed in. Add a `LiveSource`, and put it in `test/support/live_sources.dart`. A phone number or a building name may be typed in, next to a comment with the page it was checked on.
- Use official sources only, and ask for as little as possible.
- The map keeps to [OpenStreetMap's rules](https://operations.osmfoundation.org/policies/tiles/): the credit is always readable, Ridge says who it is, and nothing is downloaded for later or for offline use. `config/map.json` says which map every installed Ridge uses, so a change there reaches students within a day.
- A failed request never means that there is nothing. Keep loading, empty, partial, old and failed apart.
- A timetable is not a live position, and an estimate is called an estimate. If a file can't be read completely, show the file, not a guess.

## Code

- Format with `dart format`. In `lib`, import Ridge's own files with relative paths. Tests use `package:ridge/`.
- Keep reading and planning in plain Dart, so that it can be tested without widgets. Copies that an older version saved on the phone must still open.
- An answer that arrives after the student switched account or page is thrown away. Dispose of controllers, listeners, timers and clients.
- Take the time from the campus clock (`lib/core/campus_clock.dart`). Every time a student sees is Cape Town time.
- The app ID is `za.ridge` on both platforms and stays that way, so that installed versions can be updated.

## Looks and words

[docs/ridge-design.md](docs/ridge-design.md) describes how Ridge looks, moves and speaks. Read it before you change a page or a text. In short: take colours from `context.rc`, type from `context.type` and components from `lib/ui/ridge_components.dart`. Check day and night, a small phone, a tablet, large text, a screen reader and reduced motion.

The words for errors are in `lib/data/trouble.dart`. When a page says something about its own age is decided in `lib/data/freshness.dart`, and shown with `RidgeUpdated`, `RidgeTrouble` and `showRidgeTrouble`.

Some tests watch over these rules. If one is wrong about your line, say why in a comment on that line or the one above.

| Test | What it catches | Exception |
| --- | --- | --- |
| `test/design_consistency_test.dart` | Colours, sizes and widgets that aren't Ridge's own | `// design: reason` |
| `test/plain_words_test.dart` | Words students shouldn't have to read, such as "server" or "sync" | `// plain: reason` |
| `test/live_facts_test.dart` | Opening hours, prices and dates typed into the code | `// fact: reason` |
| `shoot` in `test/gallery/gallery.dart` | Three or more lines of text lying loose on the background | `loose: 'reason'` |

## Home screen widgets

Ridge writes the coming days into a file on the phone (`lib/core/home_widgets/`), and the widgets draw from that file alone. Android draws them with the `Widget*.kt` files in `android/app/src/main/kotlin/za/ridge`, the iPhone with `ios/RidgeWidgets`. Change both together.

Both carry copies of Ridge's colours and landscape, and tests notice when a copy is old.

- The pictures on both: `test/gallery/home_widget_scenes_test.dart` says how to draw them again.
- The colours and sky of the iPhone: `flutter test test/ios_widgets_test.dart --dart-define=RIDGE_WRITE=true` writes them again.

## Accounts and privacy

- Students sign in on the services' own pages. Keep the checks of hosts and redirects on every request that carries a session. Ridge never reads or saves a password.
- Test with made-up students only. Never commit screenshots of a real account, passwords, cookies, tokens, signing keys or recorded traffic.
- If you change how sessions work, test what happens when one ends, on sign-out, when another student signs in, and with answers that come late.
- Ask the maintainer before Ridge asks for a new permission or writes to a service in a new way.

## Before you are done

1. Run `flutter pub get --enforce-lockfile` with the Flutter version from the [README](README.md#try-it).
2. Format the Dart files you changed. Run `flutter analyze`, the tests of what you changed, then `flutter test`. They must not depend on today's date or the internet.
3. If you touched native code, build for that platform. [CONTRIBUTING.md](CONTRIBUTING.md) says how to run the Android tests, and how GitHub builds for the iPhone when you have no Mac.
4. Say what changed, what you checked and what you couldn't check. Leave other people's unfinished changes alone.

Commits and pull requests are described in [CONTRIBUTING.md](CONTRIBUTING.md).
