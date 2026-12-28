<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/ridge-night.png">
  <img src="docs/screenshots/ridge.png" alt="The word Ridge behind Table Mountain, with a blue Jammie on the road in front">
</picture>

Ridge is an app for students at the University of Cape Town. Open it in the morning and it tells you which class is next, where it is and when the Jammie leaves. Your Amathuba work, your mail and the campus map are a tap away.

<img src="docs/screenshots/home.png" alt="Four phones with Home: the day with the class that is on now, the Jammie and the weather further down, the same page in the dark theme, and the events that are coming up">

The light on the mountain follows the time of day in Cape Town. The animal sitting on Ridge's name is a dassie, and after dark an owl takes its place.

Ridge isn't made or run by UCT, and it is still being worked on. [What isn't finished](#what-isnt-finished) says what that means for you.

## What you can do with it

**See what comes next.** Home starts with the class you are in or the next one, an exam that is close, or the days until term starts. Further down are the rest of your day, what is due, the next Jammie, the weather and what is coming up on campus. You decide what stays there.

**Plan your week.** Schedule has your classes and exams, and you can add your own things between them. If you like, Ridge reminds you before they start. On Sunday it shows you the week ahead, and the evening before an exam it shows the way there and what to bring.

**Keep up with your courses.** Ridge shows what is due on Amathuba, what your lecturers posted and the marks they released. You can read and answer your UCT mail as well. To hand something in, Ridge takes you to Amathuba. When something doesn't open, "Is it down?" tells you whether it's UCT or you.

<table>
<tr>
<td align="center" width="25%"><img src="docs/screenshots/schedule.png" alt="Schedule on a Tuesday, with the lecture that is on now"><br>Schedule</td>
<td align="center" width="25%"><img src="docs/screenshots/exams.png" alt="The next exam, with its date, time, venue and seat"><br>Exams</td>
<td align="center" width="25%"><img src="docs/screenshots/amathuba.png" alt="Amathuba work that is due, the student's courses and what is new"><br>Amathuba</td>
<td align="center" width="25%"><img src="docs/screenshots/mail.png" alt="The inbox of a UCT mail account"><br>Mail</td>
</tr>
<tr>
<td align="center" width="25%"><img src="docs/screenshots/course.png" alt="The page of a course, with a computer lab as its picture, its news and the work to hand in"><br>A course</td>
<td align="center" width="25%"><img src="docs/screenshots/results.png" alt="Course results as five mountains, each as high as its mark"><br>Course results</td>
<td align="center" width="25%"><img src="docs/screenshots/week.png" alt="Next week with ten classes, two deadlines and a task, over Table Mountain at sunset"><br>The week ahead</td>
<td align="center" width="25%"><img src="docs/screenshots/down.png" alt="A notice board with a problem that UCT has posted about Amathuba"><br>Is it down?</td>
</tr>
</table>

**Get around.** Choose the stop where you catch the Jammie and see when the next ones leave, or let Ridge plan the trip. The map finds buildings, computer labs and parking, and shows you the way.

**Find out how things work.** Which library is open now, and until when? How do I get onto the Wi-Fi, print something or pay my fees? Ridge reads the answers from UCT's own pages and says where they come from. There is a list for the start of the year, and there are events, term dates, and a list of clubs and societies with what they cost to join.

<table>
<tr>
<td align="center" width="25%"><img src="docs/screenshots/dates.png" alt="Academic dates, with the days until exams start and Jameson Hall in spring"><br>Academic dates</td>
<td align="center" width="25%"><img src="docs/screenshots/libraries.png" alt="The libraries that are open now, sorted by when they close"><br>Library hours</td>
<td align="center" width="25%"><img src="docs/screenshots/weather.png" alt="The weather on Upper Campus, hour by hour"><br>Weather</td>
<td align="center" width="25%"><img src="docs/screenshots/events.png" alt="Events at UCT in the next months"><br>Events</td>
</tr>
</table>

**Keep your student number at hand.** It is on a card in the app, ready to copy. Exams and doors still need the real card.

<table>
<tr>
<td align="center" width="25%"><img src="docs/screenshots/jammie.png" alt="The next Jammies from Upper Campus South"><br>Jammie</td>
<td align="center" width="25%"><img src="docs/screenshots/campus.png" alt="A map of Upper Campus with buildings, stops and parking"><br>Campus map</td>
<td align="center" width="25%"><img src="docs/screenshots/clubs.png" alt="Clubs and societies, with the ones the student follows first"><br>Clubs and societies</td>
<td align="center" width="25%"><img src="docs/screenshots/card.png" alt="A card with the student's name and student number"><br>Student card</td>
</tr>
</table>

Ridge also works on tablets, and it has widgets for the home screen on Android and iPhone, so you can see your day without opening the app.

<p align="center"><img src="docs/screenshots/tablet.png" width="640" alt="Home on a tablet, with today's classes on the left and what is due on the right"></p>
<p align="center"><img src="docs/screenshots/widgets.png" width="640" alt="The Android widgets: Today, Up next, Coursework and Jammie"></p>

The student in these pictures is made up, and so are the classes, marks, messages and prices, and the problem with Amathuba. The map is a drawing, too. The app shows the real one from OpenStreetMap.

## Do I need a UCT account?

Not for everything. Without one you can look up library hours, events, term dates, clubs, UCT's buildings and the guides, and keep a calendar and a list of tasks of your own. The emergency numbers are always there.

You need to sign in for your classes, exams, results, fees and notices, and also for Amathuba and mail. UCT gives most Jammie times and the places on the map only to people who are signed in. The Jammie times for the vacations are open to everyone.

## What happens to your data

- You sign in on UCT's own page. Ridge doesn't read or save your password.
- There is no Ridge server, and no ads or tracking. The app on your phone talks to UCT and to the services UCT uses, such as Amathuba and Outlook.
- What Ridge saves stays on your phone. When you sign out, it removes what came from UCT. What you added yourself is hidden until you sign in again, or deleted if you ask for that.
- If other people use your phone, you can lock Ridge with your fingerprint, your face or the phone's screen lock.
- The map comes from OpenStreetMap and the weather from Open-Meteo. Which map to use stands in [a small file](config/map.json) here on GitHub, and Ridge reads it about once a day. If you search for an address in the trip planner, the words you typed go to Photon, a public place search. Ridge tells none of them who you are. Directions open in Google Maps.

## Try it

There is no download yet, so you have to build the app yourself. You need [Flutter](https://docs.flutter.dev/get-started/install) 3.50.4. Run `flutter doctor` to see whether anything is missing.

```sh
git clone https://github.com/Calosis/ridge.git
cd ridge
flutter pub get --enforce-lockfile
```

**Android** (7 or newer). You also need JDK 17 and Android SDK Platform 37. Connect your phone with USB debugging turned on, then run `flutter run --release`.

**iPhone** (iOS 15 or newer). You need a Mac with Xcode 26. Open `ios/Runner.xcworkspace`, choose your own team for the targets Runner and RidgeWidgets, and give both the App Group `group.za.ridge`. Then run `flutter run --release`.

## What isn't finished

- Ridge changes often, and things break now and then.
- The iPhone version is built and tested on GitHub's Macs, but nobody has used it on a real iPhone yet.
- Jammie times are the ones in UCT's timetable. Ridge can't see where a bus is, so leave yourself some time.
- Ridge reads UCT's pages and services. When UCT changes one of them, that part of Ridge can stop working until somebody fixes it. If something matters, such as an exam venue, check it with UCT too.

## Help out

Found a mistake, or miss something? [Open an issue](https://github.com/Calosis/ridge/issues). You don't have to be a programmer, and you don't need a UCT account to work on Ridge. [CONTRIBUTING.md](CONTRIBUTING.md) explains how to change and test the app, and [SECURITY.md](SECURITY.md) what to do about a security problem.

## Licence

Ridge's own code is under the [MIT licence](LICENSE). The fonts, the map, the weather and UCT's names and content have their own terms, listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
