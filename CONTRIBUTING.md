# Contributing to Ridge

Thanks for helping improve Ridge. You can contribute from visitor mode without a UCT account. Please follow the [code of conduct](CODE_OF_CONDUCT.md) in project spaces.

## Open an issue

Search [open and closed issues](https://github.com/Calosis/ridge/issues?q=is%3Aissue) first. Add any new details to an existing issue when it covers the same problem. Open one issue per bug or feature so each can be tracked independently.

- **Bug reports.** Give the issue a descriptive title, such as “Jammie forgets my boarding stop after refresh”. Include the Ridge version or commit, device and OS, steps to reproduce, and what you expected and observed. Mention visitor mode or sign-in when it matters. [Open a bug report](https://github.com/Calosis/ridge/issues/new?template=bug.yml).
- **Feature requests.** Describe the campus task, who needs it, and what makes the current workflow difficult. Include an example or a possible improvement if you have one. [Open a feature request](https://github.com/Calosis/ridge/issues/new?template=feature.yml).
- **Security and privacy.** Follow [SECURITY.md](SECURITY.md) to report a vulnerability or exposure privately. Use synthetic examples or visitor-mode screenshots in public issues and remove student details, session information and credentials from anything you share.

Open an issue before starting a large change, changing an upstream integration, or revising an established Ridge interaction. Small fixes and documentation corrections can go straight to a pull request.

## Development

1. Fork the repository, clone your fork and branch from the current upstream default branch. Use a short branch name such as `fix/remember-boarding-stop`.
2. Set up Flutter and the target platform using the [README](README.md). Run `flutter pub get --enforce-lockfile`.
3. Follow the existing project structure and Ridge components. [AGENTS.md](AGENTS.md) describes conventions for human and AI-assisted contributions.
4. Format modified Dart files with `dart format <paths>`, then run these checks.

```sh
flutter analyze
flutter test
```

Run a focused test with `flutter test test/<file>_test.dart`. For Android platform changes also run `flutter build apk --debug`. Check iOS changes on macOS with Xcode. For interface changes, include visitor-mode or synthetic screenshots and check light mode, dark mode, and large text.

## Upstream and device checks

The regular tests use synthetic fixtures. The optional shuttle audit needs network access and a local timetable snapshot with authorised source links. The service audit needs a connected device.

```sh
flutter test test/shuttle_sources_live_test.dart --dart-define=VERIFY_LIVE_SHUTTLES=true
flutter test integration_test/service_parity_test.dart -d <device> --no-uninstall
```

Use a dedicated test session where possible. Some device checks write screenshots to the device’s cache, which may contain private course data. Use `research/private/` for local captures and keep them out of issues and pull requests.

## Write commits

Use `type(scope): short imperative summary`. The scope is optional. Choose a scope that identifies the affected feature, such as `shuttles`, `amathuba` or `android`.

- `fix(shuttles): keep the boarding stop after refresh`
- `feat(campus): add recent places to search`
- `docs: explain how to run the device checks`

Use `feat` for features, `fix` for bug fixes, `perf` for performance, `refactor` for internal changes, `test` for test changes and `docs` for documentation. Use `build`, `ci` or `chore` for tooling and maintenance. Keep each commit focused. Add a body when the reason, a migration, or a compatibility decision needs more context.

## Open a pull or merge request

GitHub is Ridge’s upstream. From the [pull request page](https://github.com/Calosis/ridge/pulls), choose **New pull request**, then **compare across forks**. Use Ridge’s default branch as the base and your fork’s topic branch as the head. For a GitLab fork, select the corresponding target project and branch in **New merge request** and include the same information.

1. Push your branch to your fork and open the request with a title in the same style as a commit. Use a draft while you want early feedback.
2. Describe the problem and behaviour change using the [pull request template](.github/pull_request_template.md). Link related issues. Use `Fixes #123` when merging should close the issue, or `Refs #123` when the issue still has work left.
3. List the checks you ran and any platform or integration you could not verify. Include visitor-mode or synthetic screenshots for visible changes. For parser, sign-in, cache or navigation changes, extend the nearest regression test when current tests miss the affected case.
4. Mark the request ready once the checks pass and the description is current. Respond to review on the same branch. Update the description if the scope changes.

Keep one clear purpose per request. Maintainers can squash related commits into a single commit using the request title. Keep separate commits when their history helps explain or review the change.

Submit work you have permission to contribute under the repository’s MIT license. Identify upstream assets or data separately and include their source and applicable reuse terms. Follow [SECURITY.md](SECURITY.md) for sensitive reports.
