# Ridge

Ridge is an independent campus app for University of Cape Town students. It brings together Jammie shuttle schedules, campus maps, personal timetables, Amathuba, Outlook and student services in one place.

> **Work in progress**
>
> Ridge is still being developed and is not production ready. New features and UI changes are planned, and you can expect frequent breaking changes as the project evolves.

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

## A look around

<table>
<tr>
<td align="center" valign="top" width="25%"><strong>Home</strong><br><img src="docs/screenshots/today-v2.png" width="240" alt="Ridge home screen with today’s schedule and shortcuts"></td>
<td align="center" valign="top" width="25%"><strong>Classes</strong><br><img src="docs/screenshots/schedule-v2.png" width="240" alt="A Wednesday class timetable in Ridge"></td>
<td align="center" valign="top" width="25%"><strong>Exams</strong><br><img src="docs/screenshots/exams-v2.png" width="240" alt="Past exam timetable with course, time and venue details"></td>
<td align="center" valign="top" width="25%"><strong>Amathuba</strong><br><img src="docs/screenshots/amathuba-v2.png" width="240" alt="Amathuba learning overview and coursework shortcuts"></td>
</tr>
<tr>
<td align="center" valign="top" width="25%"><strong>Courses</strong><br><img src="docs/screenshots/courses-v2.png" width="240" alt="Amathuba course list with pinned courses"></td>
<td align="center" valign="top" width="25%"><strong>Campus</strong><br><img src="docs/screenshots/campus-v2.png" width="240" alt="Ridge campus map showing buildings and shuttle stops"></td>
<td align="center" valign="top" width="25%"><strong>Jammie</strong><br><img src="docs/screenshots/jammie-v2.png" width="240" alt="Ridge shuttle route list and journey planner"></td>
<td align="center" valign="top" width="25%"><strong>Hub</strong><br><img src="docs/screenshots/hub-v2.png" width="240" alt="Ridge Hub with pinned services and campus resources"></td>
</tr>
</table>

Screenshots were taken on an Android phone. Campus map data © OpenStreetMap contributors.

## What Ridge offers

- **Today** brings together your next classes, campus notices, the Jammie and shortcuts to the things you use most.
- **Schedule** shows your personal timetable, exam details and upcoming events. Jump to a date, explore another week and set local reminders.
- **Campus** helps you find buildings, departments and other places on the map. Search by name, save places and open walking directions.
- **Jammie** lets you browse routes and stops, save your usual route and check published departure times. The journey planner can find a direct trip or a connection when the timetable supports one.
- **Amathuba** brings your courses, assignments, marks, feedback, discussions and groups together. You can open course activity, download available files and take part in supported discussions.
- **Mail** gives you a native view of your UCT Outlook inbox, folders and messages. You can search, mark messages as read and save attachments.
- **Hub** puts results, the library catalogue, UCT services, guides and bookings within reach. Pin the shortcuts you use most.
- **Safety and personalisation** include a Campus Protection shortcut, optional biometric unlock, light and dark themes, and saved places and routes.

Connected features depend on your UCT account, available permissions and the relevant university service. Jammie times are published schedules, so check the service notice and validity dates before travelling.

## Contribute

See [CONTRIBUTING.md](CONTRIBUTING.md) for development, testing and pull requests. [AGENTS.md](AGENTS.md) gives coding agents the project conventions and architecture. The [Ridge design notes](docs/ridge-design.md) cover shared components and interactions. Report sensitive issues through the [security policy](SECURITY.md).

Ridge is maintained independently of UCT and its service providers. Ridge’s original code is licensed under [MIT](LICENSE). See [third-party notices](THIRD_PARTY_NOTICES.md) for fonts, data and upstream services.
