# How Ridge looks, moves and speaks

Ridge should feel like one place: the campus under Table Mountain, at the time of day it is there right now. Read this before you change a page or a text. `test/design_consistency_test.dart` checks the parts a test can check.

## The idea

1. **One mountain.** Table Mountain's skyline is traced from elevation data and lit by the real Cape Town sun. Home shows the whole panorama; the other tabs look at a different part of it. It appears on tab headers, the welcome screen, loading and empty states, and in the painted scenes: on Home, in the academic year, and in the window of the desk that asks for a sign-in. Nowhere else.
2. **Paper and ink, with pigment.** Cream paper, peak-navy ink, soft cards. Colour comes in muted pigments and belongs to the student's own things: a course, a Jammie route, a pinned service. The same course has the same pigment on every screen.
3. **Day is paper, night is the blue hour.** Day is navy ink on cream. Night is cream ink on the indigo of the sky behind the mountain just after sunset, never grey and never black. Every screen is designed in both, and neither is worked out from the other.
4. **The answer first.** A student opens a screen with a question ("where is my next class?"). The answer is the biggest thing on it. Everything else is one step quieter, and settings or metadata are one tap away.

## Colour

Use `context.rc`. Never a literal.

| Token | Use |
| --- | --- |
| `canvas` / `surface` / `raised` | Page / cards and groups / sheets, dialogs, floating controls |
| `sunk` | Wells: tracks, skeletons, inset fields on a card |
| `line` | Hairlines between rows |
| `ink` / `ink2` / `ink3` | Primary / supporting / incidental text and icons |
| `primary`, `onPrimary` | Filled actions and selection. Navy by day, warm sand by night |
| `link` | The same idea as text or an icon. Navy by day, lavender by night |
| `sun`, `onSun` | **The present moment only**: now line, live class, countdown, today's date |
| `amber` | Caution, always with a warning icon |
| `signal` | Errors, destructive actions, Campus Protection |
| `paint(hue)` / `coursePaint(code)` | `solid` block with `onSolid` text, `tone` for text and icons, `wash` behind `tone` |

At night, light means near: a card is lighter than the page, a sheet lighter than the card, in even steps of one indigo. That does the work of the shadow by day. The seven pigments are equally light and equally strong, so no course calls louder than another, and only `sun` is allowed to glow. The night is worked out in OKLCH (`lib/theme/oklch.dart`), where equal numbers look equal. Text reaches 4.5:1 on everything it stands on, `ink3` too; `test/night_colours_test.dart` checks that.

The skies follow the theme as well. In the dark theme the daytime is painted as dusk, with plum haze at the foot of the mountain (`CampusSky.nightLook`), because a bright blue noon above a dark page looks like a hole in it. The real sunrise and sunset keep their colours.

A large area of pigment is never flat. It is a `RidgeCover`, the countdown on Home, or the one class that is on now (`RidgeClassCard`, `RidgeDaySheet`), and layers of cut paper on it show the stretch of the ridge that belongs to that course. Everything else is paper with small marks that say something, such as `RidgeCourseMark`.

Three things look cheap and are not used:

- **Coloured strips** at the edge of a card or row.
- **Tinted cards.** A card is paper, or it is the one painted thing on the page. A `wash` is for icon tiles, date leaves, tags, notes and the selected choice.
- **Marks that need a legend.** A dot or a line has its word right beside it, or it goes.

## Type

Literata speaks: the greeting, page titles, section headings and figures. Hanken Grotesk does the work: rows, labels, buttons, reading text. Row and card titles are never serif. Use the roles on `context.type`; there are no other sizes.

| Role | Use |
| --- | --- |
| `hero` | The greeting, full-screen moments |
| `title` | One per page. `RidgePage` sets it |
| `heading` | Section titles, sheet titles, the main line of a painted card |
| `lead` | Row and card titles |
| `body` | Reading text |
| `label` | Buttons, chips |
| `meta` / `micro` | Supporting text / tags and captions |
| `code` | Course codes, times and references in running text |
| `figure(size)` | Times, counts, marks. `tabular: true` where digits line up or tick |

Change a role's colour with `copyWith(color:)`; do not change its size or weight.

## Space and shape

`RidgeSpace` for distances, `RidgeRadius` for corners. The page margin is 20 everywhere. Cards sit 12 apart, sections about 32. Inside a card, 16.

Cards get their hairline and soft shadow from `RidgeCard`; never add another, and never nest cards. Reach for a plain list or white space before a card: a card means "one object".

## Icons

Phosphor only. `Regular` for controls and navigation, `Duotone` in glyph tiles, `Fill` for selected states and status, `Bold` below 16 px. No emoji. Do not put an icon next to a label that is already clear.

## Components

All exported from `lib/ui/ridge_components.dart` unless noted. Read the doc comments.

| Need | Use |
| --- | --- |
| A pushed screen | `RidgePage`: back button, folding title, `actions`, `pinned` filters, `children` or `slivers`, `onRefresh`, `bottomBar`, `paint` for a course or route |
| A dock tab | `RidgePage.tab` with a `LandscapeView` |
| The first page | `WelcomeScene`, there only: the name behind the mountain, with the sun or the moon of the hour as the dot of its i |
| The mountain in a header of your own | `CampusLandscape(words:)` with the rectangles of all text and buttons over it, so that the sun, moon and stars keep clear of them |
| Something that folds along with the header | `RidgeHeader.foldOf(context)` |
| Margins for custom slivers | `ridgeGutters(context)` |
| Section heading | `RidgeSection` |
| Object / list | `RidgeCard`, `RidgeGroup` of `RidgeRow` and `RidgeSwitchRow` |
| A long or growing list | `RidgeSliverGroup` in the page's `slivers`: the same surface, built row by row |
| A class, exam or timed event | `RidgeClassCard` |
| A course, route or book as an object | `RidgeCover` |
| A web view, such as sign-in or Outlook | `RidgeWebPage` |
| Any link | `openLink`, which picks the viewer, the page frame, the browser or another app |
| A picture or a PDF | `RidgeViewer` |
| A public page of UCT | `UctPage`, opened by `openLink` |
| An arrow pointing out | Only where `linkLeaves` is true: a tap leaves Ridge |
| A person | `RidgeAvatar`, or `RidgeByline` with name and time |
| Something needs an account | `RidgeSignIn` for a page, `RidgeSignIn.section` for a card, `ended: true` when the session ended. One per page |
| What to type as the username | `SignInHelp`, only in the frame around UCT's own sign-in page |
| A page where a password is typed | Wrap it in `PrivateScreen`. No other page hides itself from screenshots |
| Something to read: a notice, message, announcement or post | `RidgePage(longTitle: true, paint:, seed:, header: RidgeByline(...))` with `RidgeProse` for plain text |
| The short answers on a page that explains something: cost, place, time, number | `RidgeFacts`, first on the page |
| Several subjects on one page | `RidgeFolds`: a short list whose subjects open where they stand |
| Text someone else wrote, inside a page with other things | `RidgeReading`, with "Read more" when it is long |
| A title that switches what is shown | `RidgePage(onTitleTap:)` |
| Tiles or sections side by side | `RidgeColumns` |
| A list with its detail | `RidgeListDetail` |
| Action | `RidgeButton` (one `primary` per view), `RidgeRoundButton` for icon-only |
| Filters / views of the same content | `RidgeChipBar` / `RidgeSegment` |
| One of many | `RidgeSelect`, `RidgeActionMenu` (`lib/ui/ridge_select.dart`) |
| Text input | `RidgeSearchField`, `RidgeTextField`, `RidgeActionBar` to pin a composer |
| Status word | `RidgeTag` |
| A sheet that is one question, with a picture | `showRidgeQuestion` |
| Sheet / confirmation / confirmation of a done action | `showRidgeSheet` / `showRidgeConfirm` / `showRidgeToast`. A toast stands above the page's `bottomBar`; wrap a bar of your own in `RidgeToastFloor` |
| Inline message | `RidgeNote` with a `RidgeTone` |
| How old the page is | `RidgeUpdated`, one small line. `lib/data/freshness.dart` decides when it says more |
| Asked for something newer in vain | `showRidgeTrouble`. What is on the page stays |
| Nothing could be loaded, and nothing was saved | `RidgeTrouble` |
| UCT can't be reached, but the student is still signed in | `RidgeOfflineNote` |
| Nothing here | `RidgeEmpty` |
| First load | A `RidgeSkeleton` with the shape of the content that is coming |
| Numbers | `RidgeCount`, `RidgeRing`, `RidgeBar`, `RidgeNowDot` |
| Opening a page | `ridgePush` (`lib/ui/ridge_navigation.dart`) |

A widget used by one feature lives in that feature. When two features need it, move it to `lib/ui/components`.

## Text that is easy to follow

The page background carries titles, section headings, filters and one short line under them. Everything a student reads or taps stands on a surface: a card, a group of rows, a note, a sheet, a painted header. Text that lies loose on the background looks unfinished and is hard to follow.

- The answer comes first, the explanation after it. Somebody who reads only the first screen knows what to do.
- One subject, one surface. A page with more than three subjects is a list of folds, not a scroll of paragraphs.
- Turn sentences into what they are: a price or an opening time is a fact, a phone number is a button that calls, a place opens the map, a link is a row that says where it goes, an order of actions is a list of steps, a choice is a row of chips.
- At most four lines of running text before something else. Longer text folds away behind "Read more", except when the text itself is what was opened, such as a message.
- Say a thing once. No sentence that repeats the title, explains the page or describes how Ridge works.
- Never fold away a warning, a price or a deadline, and never shorten or reword what UCT wrote so that its meaning changes. Lay it out better, keep the source next to it.

`shoot` in `test/gallery/gallery.dart` fails when three or more lines of text lie on the background.

## Asking for a sign-in

- One card: a painted desk (`DeskScene`), what the student gets, and the button. In sight without scrolling on a phone of 384 by 832.
- Two to four things, a few words each, and only what Ridge does today. Work is handed in on Amathuba's own page, so nothing here promises it.
- The same desk stands under the same window on every page, and another thing lies on it. Nothing on it can be read, so nobody takes it for their own marks or mail. `RidgeSignIn.section` shows the thing from close by.
- After an ended sign-in the card only says what comes back.
- Usernames and the word about the password stand where somebody types, in `SignInHelp`, and only once UCT's page waits for it. `test/sign_in_test.dart` refuses them anywhere else.
- One screen never asks twice.

## Home

Home answers "what now?" and is a pleasure to open. It is not a second menu. The page is called Home everywhere a student can read or hear it; "today" only ever means the day. In the code it is called `today`.

- **One thing leads.** Under the mountain stands the class that is on or comes next, an exam that is close, or the days until the next big date. Only the class that is on now and the countdown are painted. In the vacation the lead, the student card and the pins stand on the first screen of a phone of 384 by 832, where the dock may cover the names of the pins; on a smaller one the page scrolls, and nothing above is squeezed for it.
- **A fixed frame.** After the lead come the student card, the pins and the rest of the day. The tiles follow in groups that keep their order: the student's own things, On campus, Coming up, notices. `today_moment.dart` decides the order in plain Dart, with tests.
- **A tile has something to say, or it isn't there.** No tile for a feature, no empty tile, never money or marks. What the student has pinned with its answer has no tile as well.
- **Nothing moves while somebody looks.** Tiles find their place in the first seconds. After that, or after a touch, the order stays until the page is opened again or pulled down.
- **The countdown is a walk over the mountain.** Words, mountain and names are three zones that never touch. The sun stands at today, and the ridge behind it has had the light. Where two names would meet, the less important one goes, and its mark with it.
- **A button says what one gets.** "Add an event or task" is the last row of the card that shows the day, or stands alone when there is no such card. "Edit Home" ends the page, and its sheet has the pins and what is on Home. Both stay on the phone.
- **Dates come from UCT.** Exams, holidays and events are read from UCT's pages, never typed in. A series shows its next time, an exhibition how long it is on. In a list a date stands on a `DateLeaf`, in the long lists of the academic year and of events on a `plain` one, and only today's is on the sun.
- **On campus is painted.** Weather, libraries and the Jammie are three scenes by one hand, all under the sky of the same minute, and the answer stands on paper below. In the reading room the lamps are lit while a library is open. One library leads, on the campus chosen for the weather if one is open there, and the others follow by closing time.
- **The bus is a picture of the published time.** It is the closer to the stop the sooner it leaves, and never says where a bus is. Without a published time it stands in the bay without lights, or the road is empty. `jammie_bus.dart` is one of UCT's own buses, measured from photographs: change it against a photograph, not from memory.
- **A scene moves once,** when it comes into view, and then stands still. Without motion it is there at once. For a screen reader each tile is one button with the whole answer.
- **Coming up is a row of posters.** Each is painted in Ridge's own hand, with the date in its calm upper left corner. They are in `lib/ui/landscape/posters/`. The row rests where a poster begins, the next one looks in at the edge, and on a wide screen they hang side by side. Nothing on them moves, and no title is cut. From 105 % text on, the date stands on paper under the picture.
- **A poster never claims what nobody has said.** `event_sort.dart` finds the kind in UCT's title and category, and in the summary only where it says what the event itself is. Two kinds at once, or none, give the quiet mountain. A clock shows the published hour or is not there. Outside, it is evening only for what begins after dark.
- **The date can be read on every poster.** `coming_posters_test.dart` measures each word against every pixel behind it, in both looks. A new poster goes into `PosterKind`, and with that into the test.
- **No event pictures from UCT.** Most have words in them that break when they are cut to a tile. The event's own page shows the picture whole.
- **Opening Home is quiet.** Saved copies come first, only what has aged is asked for, and a hidden page asks for nothing. What never loaded has no tile. Only missing classes are said, because a student would take the gap for free time.

## The academic year

- **The top is where the year is today.** The beach in the summer vacation, campus with red creepers in autumn, the exam hall while exams are written, all under the sky of this minute. In the calm of it stands the one answer: how many days until what, and when that is.
- **Each quarter and vacation is a chapter** with a picture of its season. Its light belongs to the season, not to the hour. One without dates is only its picture, and the one that is on has the top of the page as its picture. So a missing month is said in the chapter itself, and what couldn't be loaded stands before all of them.
- **Words need sky.** Name and length stand in the upper left of a banner, one line each. No tree, roof, cloud or mountain comes near them. From 105 % text on, or when a line would break, they stand on paper under the picture. `academic_dates_look_test.dart` measures them against every pixel, at every hour and in every weather.
- **A row is recognised before it is read.** It shows a piece of the poster that the same date has on Home (`PosterPiece`), and so does the list of events. A public holiday gets its own picture only if that is true for the day and respectful. Days of remembrance have the protea.
- The pictures are in `lib/ui/landscape/year/`, and what is shown when in `academic_pictures.dart`. A new one is recorded once, like the posters.

## Motion

Motion explains where something came from or that something changed. It is quick, and it stops.

- Content arrives with `RidgeEntrance` or `ridgeCascade`. Rows inside a list share one cascade.
- State changes animate in place: `AnimatedSwitcher`, `RidgeResize`, `AnimatedContainer`, `TweenAnimationBuilder` with `RidgeMotion` durations and curves. Nothing pops in or jumps. `AnimatedSize` fails when motion is reduced, so use `RidgeResize`.
- An object that opens into a page may carry its colour with it (`ZoomSource`, painted headers).
- `RidgePress` gives every touchable thing the same response. Add `haptic: true` for selection.
- Animate transforms and opacity, not layout, on anything that scrolls. Put continuous motion behind a `RepaintBoundary`, stop it when `TickerMode` is off, and prefer finite pulses started by a timer over endless controllers.
- Honour `context.reduceMotion`: keep the state change, drop the travel.

## Words

Write as a friendly fellow student would say it to someone who is walking, in a hurry, and may read English as a second or third language.

- Short sentences with one thought each, usually under 12 words. The answer comes first, then what to do. If a text can go, delete it.
- Contractions are fine. No filler, slogans, exclamation marks, or dashes between half sentences.
- A button is a verb and a thing ("Copy trip"). The same action has the same word everywhere, and the confirmation uses it too.
- One word, one meaning. Home is the page, today is the day. Work is "overdue". Students sign in and out, and "connection" is only the internet.
- An error says what happened, then what to do. An empty state is kind, takes a line, and names the next step.
- Warmth only where nothing is at stake. Never with marks, fees, exams, safety or wellness.

| Not like this | Like this |
| --- | --- |
| Times are UCT's published schedule in SAST, not live bus positions. | These are UCT's timetable times. Buses can run late. |
| No timed connection found | No more buses tonight |
| The order follows the time of day until you drag something. | Drag to change the order. |
| Your home screen did not take the widget. | The widget wasn't added. Try adding it from your home screen. |
| Place search couldn't connect. Campus places and stops are still available. | Can't search Cape Town right now. You can still choose a stop or a place on campus. |

Short words still have to be true:

- A failed request never reads as "nothing here". "A free day" needs an answer from UCT, and "No more buses tonight" needs a last bus that has left.
- Timetable times are not where the bus is. An estimate is called one. Closed, unknown and unreadable hours are three different things.
- Safety, fees, exam rules and deadlines keep every fact. What UCT wrote is shown as UCT wrote it.

`lib/data/trouble.dart` has the usual words for errors, and `test/plain_words_test.dart` catches the words students should not have to read.

## Every phone and tablet

Ridge is one design at every size, not a phone layout stretched over a tablet. Decide from the space available, with `context.window` (or a `LayoutBuilder` inside a component), never from the device or its orientation.

| Space | `context.window` | What changes |
| --- | --- | --- |
| Phone upright, narrow split screen | `compact`, under 600 wide | One column. |
| Small tablet, opened foldable | `medium`, 600 to 839 | Two columns of tiles or sections. Sheets float. |
| Tablet | `expanded`, 840 and up | Up to three columns, or a list beside its detail. |
| Phone on its side, half a split screen | `short`, under 480 high | Headers fold small, no hero above the content, pinned controls stay in one row. |

- `RidgePage(maxWidth: RidgeSpace.maxWide)` widens the title and content together. Keep the default 640 for anything that is read. In slivers, pass the same width to `ridgeGutters`.
- `RidgeColumns` for tiles and covers; `RidgeColumns(flow: true)` for sections of different heights. State survives a change in columns.
- `RidgeListDetail` with `RidgeListDetail.open(context, page, id:)` for anything with a list and a detail. The item covers the list on a phone and sits beside it on a tablet, and keeps its state when the device turns or unfolds. Close it with `RidgeListDetail.close`. Use it for whole pages, not inside a dock tab. Mark the open row with `RidgeRow(selected:)`.
- `ridgeGutters` clears camera cutouts and rounded corners. A raw `RidgeSpace.gutter` as a page margin does not.
- `showRidgeSheet` is full width on a phone and floats, centred, with more room.
- Large text counts as less space. Text wraps or the layout stacks; it is never squeezed until words break.
- The dock stays at the bottom on every size.
- Nothing is reachable only by swipe, long press or hover. Keyboard focus follows reading order.

`galleryDeviceTest(name, page)` in `test/gallery/gallery.dart` renders a page on nine screens in both appearances and fails on any overflow.

## Before a page is done

Look at all of these, or say which you couldn't.

- Loading, empty, partial, error, expired-session and full states, in day and night.
- 320 px wide, and text at 150%, without clipping or overlap. Tablets keep a readable column.
- Tap targets of at least 44 px, screen-reader labels on icon-only controls, 4.5:1 text contrast.
- Scrolls without dropping frames: lazy lists for anything unbounded, no blur or `saveLayer` in rows.

The files in `test/gallery/` draw each page with a made-up student. Run one with `--dart-define=RIDGE_SCREENSHOTS=true` and look at the pictures in `build/gallery`. Never use a real account for pictures.
