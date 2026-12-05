# Ridge agent guide

Use this file when changing Ridge or adapting it in a fork. Ridge is an independent Flutter campus companion for University of Cape Town students. The goal is to make daily tasks such as finding a building, catching the Jammie, and checking a timetable easier. Keep visitor features usable without an account and make connected features clear about what data they have.

## Find the right layer

| Path | Role |
| --- | --- |
| `lib/main.dart`, `lib/app/` | Entry point, startup, shared store, account lifecycle, navigation and tab state |
| `lib/features/` | Feature screens and widgets, grouped by what a student is doing |
| `lib/api/` | Upstream requests, request validation and session boundaries |
| `lib/data/` | Parsing, models, caching and repositories |
| `lib/core/` | Shared services such as the campus clock, reminders and device security |
| `lib/theme/`, `lib/ui/` | Ridge theme, shared widgets, navigation, motion and illustration |
| `android/`, `ios/` | Native builds and bridges for sessions, files and platform capabilities |
| `assets/data/`, `tools/` | Reference data and maintenance tooling |
| `test/`, `integration_test/` | Offline tests and opt-in device checks |

Follow an existing feature from screen to store, repository or client before adding an abstraction. Keep feature-specific state and widgets in their feature. Share code once there is a clear shared behaviour to preserve. Public feeds use the existing transport in `lib/api/transport/`; signed-in services own their credentials and destination rules. For upstream service coverage, see [the parity notes](docs/feature-parity.md).

## Dart and Flutter conventions

- Use the Dart formatter and the repository’s `flutter_lints`. Production Dart commonly uses relative imports for Ridge code, while tests use `package:ridge/`.
- Keep parsing and scheduling logic in ordinary Dart so it can be tested without building widgets. Prefer existing models, repositories and error types. Preserve compatibility with older cached data and supported upstream response variants.
- Keep async state scoped to the active account, profile and selected view. Reject stale responses after selection or account changes and release controllers, listeners, timers and owned clients.
- Reuse the campus clock and keep user-facing campus times in South African Standard Time. Preserve separate loading, empty, partial, expired and failed states. A failed request cannot establish that a user has no results.
- For campus data, preserve source URLs, published service dates and distinctions between schedules, estimates and real observations.
- Use **Ridge** in user-facing text. Keep the institution’s actual names for UCT Mobile, Amathuba, CampusM and other upstream services. Keep existing platform application IDs stable during branding work so installed versions can be upgraded.

## Design and accessibility

Use `context.rc` for semantic colours and `RidgeType` for specialised typography. Start with components in `lib/ui/ridge_components.dart`, `ridge_navigation.dart`, `ridge_motion.dart` and `ridge_skeleton.dart`. New screens should fit the existing day/night palettes, Fraunces display type, Geist body type and Table Mountain artwork. Preserve focus, tap targets, screen-reader controls and reduced-motion behaviour. Check narrow screens and large text, as well as both appearances. See [the design notes](docs/ridge-design.md).

## Accounts and upstream data

Keep sign-in in the existing institutional flows and apply the existing host and redirect checks to authenticated requests. Never commit account screenshots, credentials, cookies, tokens, signing keys or debug captures. Mock service responses with synthetic examples. Changes to session behaviour should cover expiry, sign-out, account switching, and late responses. Discuss changes to upstream integrations with the maintainer before introducing new permissions or write actions.

## Check your work

1. Use the Flutter version in the README and resolve the committed lockfile with `flutter pub get --enforce-lockfile`.
2. Format changed Dart files. Run `flutter analyze`, the affected tests, then `flutter test`.
3. For platform changes, build for the affected platform and check its real entry points when hardware is available. Keep tests deterministic. Live source checks and device tests are opt-in.
4. Summarise what changed, what was verified and any remaining platform or upstream limits. Preserve unrelated changes already in the working tree.

Follow the issue, commit and pull or merge request conventions in [CONTRIBUTING.md](CONTRIBUTING.md) when preparing contributions.
