# Ridge

Ridge is an independent campus app for University of Cape Town students. It brings together Jammie shuttle schedules, campus maps, personal timetables, Amathuba, Outlook and student services in one place.

The app uses Flutter and a design inspired by Table Mountain. Use visitor mode to find links to official campus resources. When campus data is available, Ridge shows the directory, map places and shuttle schedules in the app. Sign in through the university’s sign-in pages to use connected services.

## Get started

Use Flutter 3.50.1 (Dart 3.14), Android SDK Platform 37 and JDK 17 for Android, or Xcode on a Mac for iOS. Run `flutter doctor` to check your tools.

```sh
git clone https://github.com/Calosis/ridge.git
cd ridge
flutter pub get --enforce-lockfile
flutter devices
flutter run
```

Android has been tested on Waydroid. The iOS project is included and still needs on-device verification. Ridge currently has Android and iOS app targets.

Ridge’s source ships without copies of the university’s campus data. The app uses available upstream responses and saved data. Use the links to UCT’s service portal, maps and timetables if a feed is unavailable. The native directory and journey planner need their corresponding data.

The offline test suite uses synthetic fixtures. Local builds can include authorised campus snapshots under `assets/data/`. See the filenames and sources in the [third-party notices](THIRD_PARTY_NOTICES.md).

## What you can do

- **Today and Schedule** show campus notices, upcoming classes and exams. Connected schedule views use South African Standard Time.
- **Campus** offers a searchable directory, campus maps, saved places and walking directions.
- **Jammie** shows published departure times and plans journeys, including a transfer where the timetable supports one. Check the displayed service dates before travelling.
- **Amathuba** shows course activity, assignments, marks, feedback, discussions and groups when your account supports them.
- **Hub** brings together UCT services, including library search, campus guides, mail, results and fees.

## Contribute

See [CONTRIBUTING.md](CONTRIBUTING.md) for development, testing and pull requests. [AGENTS.md](AGENTS.md) gives coding agents the project conventions and architecture. The [Ridge design notes](docs/ridge-design.md) cover shared components and interactions. Report sensitive issues through the [security policy](SECURITY.md).

Ridge is maintained independently of UCT and its service providers. Ridge’s original code is licensed under [MIT](LICENSE). See [third-party notices](THIRD_PARTY_NOTICES.md) for fonts, data and upstream services.
