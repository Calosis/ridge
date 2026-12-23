# Helping with Ridge

Good to have you here. You don't need a UCT account to work on Ridge, and you don't have to write code to be useful. Please be kind to each other; the [code of conduct](CODE_OF_CONDUCT.md) says what that means.

## Tell us about a problem or an idea

Look through the [issues](https://github.com/Calosis/ridge/issues?q=is%3Aissue) first. Somebody may have had the same thought. If not, open [a bug report](https://github.com/Calosis/ridge/issues/new?template=bug.yml) or [an idea](https://github.com/Calosis/ridge/issues/new?template=feature.yml), one for each problem.

Issues are public. Before you add a screenshot, make sure that it doesn't show your name, your student number, your marks or your mail. If you found a security problem, don't open an issue. [SECURITY.md](SECURITY.md) says how to report it in private.

## Change something

Small fixes can go straight into a pull request. If you plan something big, open an issue first, so that you don't build something that can't go in. That is also true for everything that writes to UCT's services or asks for a new permission.

1. Fork the repository, clone your fork and make a branch, for example `fix/remember-boarding-stop`.
2. Set up Flutter as the [README](README.md#try-it) describes.
3. Look at [AGENTS.md](AGENTS.md). It shows where things are and which rules the code follows, for people and for coding agents. If you change a screen or a text, read [the design notes](docs/ridge-design.md) too.
4. Format the files you changed with `dart format`, then run the checks.

```sh
flutter analyze
flutter test
```

GitHub runs the same two commands on every push and pull request. They need no account and no internet. To run a single test file, use for example `flutter test test/today_page_test.dart`.

If you change the Android widgets or alerts, run their tests as well.

```sh
cd android
./gradlew :app:testDebugUnitTest
```

## See what it looks like

The files in `test/gallery` draw the app's pages with a made-up student, by day and by night. This writes the pictures of Home to `build/gallery`.

```sh
flutter test test/gallery/today_gallery_test.dart --dart-define=RIDGE_SCREENSHOTS=true
```

If you change how something looks, put a picture from before and one from after in your pull request. Check large text and a small phone too.

The pictures in the README are made the same way. This draws them again, straight into `docs/screenshots`.

```sh
flutter test test/gallery/readme_pictures_test.dart --dart-define=RIDGE_SCREENSHOTS=true
```

## iPhone

You need a Mac to build Ridge for the iPhone. If you don't have one, GitHub can do it. The workflow [Ridge on iOS](.github/workflows/ios.yml) builds the app, runs the Swift tests and draws the widgets in Apple's simulator. It starts when you push a branch whose name begins with `ios-check/`, or by hand under **Actions** in your fork. When it is done, the logs and pictures are in the download called `ios` at the bottom of the run.

The README's picture of the iPhone widgets is made from that download. Unpack it, and add `--dart-define=RIDGE_IPHONE_PICTURES=` with the path of its folder `pictures` to the command above.

A new permission or a change to signing also needs a look on a real iPhone. Say in the pull request if nobody has done that yet.

## Checks with real services

A few tests ask UCT's public pages whether Ridge can still read them. They are off by default. Run them only when you work on that part, and not again and again.

```sh
flutter test test/live_sources_live_test.dart --dart-define=VERIFY_LIVE_SOURCES=true
flutter test test/shuttle_pdfs_live_test.dart --dart-define=VERIFY_LIVE_SHUTTLES=true
```

The tests in `integration_test` run on a device where you are signed in to Ridge. They only read, but their pictures can show your own courses. Keep those to yourself.

## Commits and pull requests

Start a commit with what kind of change it is and, if it helps, the part of the app. Then say in a few words what it does.

- `fix(shuttles): keep the boarding stop after refresh`
- `feat(campus): add recent places to search`
- `docs: explain how to draw the pictures`

The other kinds are `perf`, `refactor`, `test`, `build`, `ci` and `chore`.

Keep a pull request to one subject. Say what was wrong or missing, what is different now and what you checked, and also what you couldn't check. `Fixes #123` closes the issue when the change is merged. A draft is fine if you want to hear early whether you are on the right track.

What you add is shared under the [MIT licence](LICENSE). If you bring in a font, a picture or data from somebody else, add where it comes from and its terms to [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
