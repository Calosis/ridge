import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/portal/student_portal.dart';
import '../../app/campus_store.dart';
import '../../core/calendar_reminders.dart';
import '../../core/campus_clock.dart';
import '../../core/home_widgets/home_widgets.dart';
import '../../data/live/official_pages.dart';
import '../../data/portal/student_models.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/common.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';
import '../services/service_pages.dart';
import '../student/student_login_page.dart';
import '../student_card/student_card_page.dart';
import 'appearance_card.dart';
import 'reminder_words.dart';
import 'reminders_page.dart';
import 'saved_page.dart';
import 'sign_out.dart';
import 'unlock_setting.dart';

/// The account, and everything about how Ridge behaves on this phone.
class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key, required this.store, this.reminders});

  final CampusStore store;

  final CalendarReminders? reminders;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  static const _projectUrl = 'https://github.com/Calosis/ridge';

  /// Whether this phone can have Ridge's widgets.
  bool _widgets = HomeWidgets.addable;

  CampusStore get store => widget.store;

  @override
  void initState() {
    super.initState();
    HomeWidgets.canAdd().then((can) {
      if (mounted && can != _widgets) setState(() => _widgets = can);
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      store,
      store.content,
      store.studentPortal,
      store.security,
      store.personal,
      widget.reminders,
    ]),
    builder: (context, _) {
      final c = context.rc;
      // Large type needs more of them for the same words.
      final lines = MediaQuery.textScalerOf(context).scale(1) > 1.3 ? 5 : 2;
      final portal = store.studentPortal;
      final reminders = widget.reminders;
      final session = portal.session;
      // The same student, also when UCT ended the session or cannot be reached.
      final known = session != StudentSession.visitor;
      final parts = [
        Column(
          key: const ValueKey('account'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Identity(
              name: switch (session) {
                StudentSession.active => portal.displayName,
                StudentSession.visitor => null,
                _ => portal.firstName,
              },
              session: session,
            ),
            const SizedBox(height: RidgeSpace.xl),
            if (switch (session) {
                  StudentSession.visitor => RidgeSignIn.section(
                    title: 'Your classes, marks and mail',
                    onSignIn: () => StudentLoginPage.open(context, portal),
                  ),
                  StudentSession.ended => RidgeSignIn.section(
                    ended: true,
                    message: 'What you added yourself is still here. Sign in again for your classes, marks and mail.',
                    onSignIn: () => StudentLoginPage.open(context, portal),
                  ),
                  StudentSession.unconfirmed when portal.offline =>
                    RidgeOfflineNote(
                      waiting: 'Your classes, marks and mail',
                      onRetry: portal.restore,
                    ),
                  _ => null,
                }
                case final note?) ...[
              note,
              const SizedBox(height: RidgeSpace.xl),
            ],
            RidgeGroup(
              children: [
                if (known)
                  RidgeRow(
                    title: 'Student card',
                    subtitle: 'Your student number',
                    subtitleLines: lines,
                    icon: PhosphorIconsDuotone.identificationCard,
                    color: c.kelp,
                    onTap: () =>
                        ridgePush(context, StudentCardPage(store: store)),
                  ),
                RidgeRow(
                  title: 'Saved',
                  icon: PhosphorIconsDuotone.bookmarkSimple,
                  color: c.atlantic,
                  subtitle:
                      SavedPage.summary(store) ??
                      'Places, Jammie routes and services you saved',
                  subtitleLines: lines,
                  onTap: () => ridgePush(context, SavedPage(store: store)),
                ),
                if (reminders != null)
                  RidgeRow(
                    title: 'Reminders and notifications',
                    subtitle: _nextReminder(reminders, ClockScope.now(context)),
                    subtitleLines: lines,
                    icon: PhosphorIconsDuotone.bell,
                    color: c.disa,
                    onTap: () =>
                        ridgePush(context, RemindersPage(reminders: reminders)),
                  ),
                if (_widgets)
                  RidgeRow(
                    title: 'Home screen widgets',
                    subtitle: 'See your day without opening Ridge',
                    subtitleLines: lines,
                    icon: PhosphorIconsDuotone.squaresFour,
                    color: c.restio,
                    onTap: () => _addWidget(context),
                  ),
              ],
            ),
          ],
        ),
        _Part('Appearance', child: AppearanceCard(store: store)),
        if (portal.authenticated && UnlockSetting.shows(store.security))
          _Part('Security', child: UnlockSetting(security: store.security)),
        _Part(
          'Help and about',
          child: RidgeGroup(
            inset: RidgeSpace.l,
            children: [
              RidgeRow(
                title: 'Send feedback to UCT',
                onTap: () => openServiceLink(
                  context,
                  store,
                  '${OfficialPage.uctMobile.address}#feedback',
                  title: 'Feedback',
                ),
              ),
              RidgeRow(title: 'Share Ridge', onTap: () => _share(context)),
              RidgeRow(
                title: 'Terms of use',
                onTap: () => openServiceLink(
                  context,
                  store,
                  '${OfficialPage.uctMobile.address}#terms-of-use',
                  title: 'Terms of use',
                ),
              ),
              RidgeRow(
                title: 'Privacy policy',
                onTap: () => openServiceLink(
                  context,
                  store,
                  '${OfficialPage.uctMobile.address}#privacy-policy',
                  title: 'Privacy policy',
                ),
              ),
              RidgeRow(title: 'About Ridge', onTap: () => _about(context)),
            ],
          ),
        ),
      ];
      return RidgePage(
        title: 'You',
        maxWidth: RidgeSpace.maxWide,
        // The parts arrive one by one instead of the columns all at once.
        animateContent: false,
        children: [
          RidgeColumns(
            flow: true,
            gap: RidgeSpace.xl,
            runGap: RidgeSpace.xl,
            children: [
              for (final (index, part) in parts.indexed)
                RidgeEntrance(key: part.key, order: index, child: part),
            ],
          ),
          // Last on every screen, never in the middle of a column.
          if (known)
            Padding(
              padding: const EdgeInsets.only(top: RidgeSpace.xl),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: context.window.compact ? double.infinity : 300,
                  ),
                  child: _SignOutButton(store: store),
                ),
              ),
            ),
        ],
      );
    },
  );

  /// The answer the page behind the row opens with.
  static String _nextReminder(CalendarReminders reminders, DateTime now) {
    // The campus clock is SAST wall time, reminders are planned in instants.
    final next = reminders
        .upcoming(now.subtract(const Duration(hours: 2)))
        .firstOrNull;
    if (next != null) {
      return '${reminderDay(uctTime(next.at), now)} at ${hhmm(next.at)}: ${next.title}';
    }
    final portal = reminders.briefing.portal;
    if (!reminders.settings.values.any((lead) => lead >= 0)) {
      return portal.authenticated
          ? 'No reminders yet'
          : 'Before classes, exams and what you add';
    }
    return portal.authenticated && reminders.briefing.updatedAt != null
        ? 'Nothing coming up'
        : 'Your classes haven’t loaded yet';
  }

  Future<void> _addWidget(BuildContext context) async {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return _showWidgetSteps(context);
    }
    final kind = await showRidgeSheet<HomeWidgetKind>(
      context,
      title: 'Add a widget',
      subtitle: 'Your phone asks before it adds one.',
      builder: (sheet) => RidgeGroup(
        inset: RidgeSpace.l,
        children: [
          for (final kind in HomeWidgetKind.values)
            RidgeRow(
              title: kind.title,
              subtitle: kind.description,
              onTap: () => Navigator.pop(sheet, kind),
            ),
        ],
      ),
    );
    if (kind == null || await HomeWidgets.add(kind) || !context.mounted) return;

    showRidgeToast(
      context,
      'The widget wasn’t added. Try adding it from your home screen.',
      icon: PhosphorIconsRegular.warningCircle,
    );
  }

  /// iOS lets nobody but the student add a widget. The words are those of iOS,
  /// so that they can be found on the screen.
  Future<void> _showWidgetSteps(BuildContext context) => showRidgeSheet<void>(
    context,
    title: 'Add a widget',
    subtitle: 'You add widgets from the Home Screen itself.',
    builder: (sheet) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RidgeGroup(
          inset: RidgeSpace.l,
          children: [
            for (final (index, (title, detail)) in const [
              (
                'Touch and hold an empty spot',
                'On your Home Screen, until the apps jiggle.',
              ),
              (
                'Tap Edit, then Add Widget',
                'At the top left. Before iOS 18 it is the + there.',
              ),
              ('Look for Ridge', 'Then pick a widget and a size.'),
            ].indexed)
              RidgeRow(
                leading: SizedBox(
                  width: MediaQuery.textScalerOf(sheet).scale(16),
                  child: Text('${index + 1}', style: sheet.type.heading),
                ),
                title: title,
                subtitle: detail,
                subtitleLines: 4,
              ),
          ],
        ),
        const SizedBox(height: RidgeSpace.l),
        Text(
          'Up next and Jammie also fit on the Lock Screen. Touch and hold it, '
          'then tap Customise.',
          style: sheet.type.body.copyWith(color: sheet.rc.ink2),
        ),
      ],
    ),
  );

  Future<void> _share(BuildContext context) async {
    try {
      await const MethodChannel('ridge/session').invokeMethod<void>(
        'shareRidge',
        'Ridge is an app for UCT students, with classes, Jammie times and a '
            'campus map. $_projectUrl',
      );
    } on MissingPluginException {
      if (context.mounted) {
        await openServiceLink(context, store, _projectUrl, title: 'Ridge');
      }
    }
  }

  void _about(BuildContext context) => showRidgeSheet<void>(
    context,
    title: 'Ridge',
    subtitle: 'Version 1.0',
    builder: (sheet) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Ridge isn’t made or run by UCT.', style: context.type.body),
        const SizedBox(height: RidgeSpace.l),
        const RidgeFacts([
          RidgeFact(
            icon: PhosphorIconsDuotone.cloudSlash,
            label: 'Works offline',
            value: 'Timetables and places',
          ),
          RidgeFact(
            icon: PhosphorIconsDuotone.bank,
            label: 'Needs you to sign in',
            value: 'Results, mail and calendar',
          ),
        ]),
        const SizedBox(height: RidgeSpace.m),
        RidgeGroup(
          inset: RidgeSpace.l,
          children: [
            RidgeRow(
              title: 'See the code',
              external: true,
              onTap: () => openLink(sheet, _projectUrl),
            ),
            RidgeRow(
              title: 'Open source licences',
              onTap: () => showLicensePage(
                context: sheet,
                applicationName: 'Ridge',
                applicationVersion: '1.0',
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

class _Part extends StatelessWidget {
  _Part(this.title, {required this.child}) : super(key: ValueKey(title));

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [RidgeSection(title, first: true), child],
  );
}

/// Who is using Ridge. A name and a state, nothing to manage.
class _Identity extends StatelessWidget {
  const _Identity({required this.name, required this.session});

  final String? name;
  final StudentSession session;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final connected = session == StudentSession.active;
    // Why there is no session is said below, once.
    final state = switch (session) {
      StudentSession.active => 'Signed in with UCT',
      StudentSession.unconfirmed => name == null ? null : 'Your UCT account',
      _ => 'Not signed in',
    };
    final initial = name?.trim().characters.firstOrNull?.toUpperCase();
    return MergeSemantics(
      child: Row(
        children: [
          ExcludeSemantics(
            child: Container(
              width: 60,
              height: 60,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: connected ? c.primary : c.surface,
                shape: BoxShape.circle,
                border: connected ? null : Border.all(color: c.line),
              ),
              child: initial == null
                  ? Icon(
                      PhosphorIconsRegular.user,
                      size: 26,
                      color: connected ? c.onPrimary : c.ink2,
                    )
                  : Text(
                      initial,
                      textScaler: TextScaler.noScaling,
                      style: RidgeType.figure(
                        27,
                        color: connected ? c.onPrimary : c.ink,
                      ),
                    ),
            ),
          ),
          const SizedBox(width: RidgeSpace.l),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name ??
                      (session == StudentSession.visitor
                          ? 'Visitor'
                          : 'Your UCT account'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.type.heading,
                ),
                if (state != null) ...[
                  const SizedBox(height: 3),
                  Text(state, style: context.type.meta),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SignOutButton extends StatefulWidget {
  const _SignOutButton({required this.store});

  final CampusStore store;

  @override
  State<_SignOutButton> createState() => _SignOutButtonState();
}

class _SignOutButtonState extends State<_SignOutButton> {
  bool busy = false;

  Future<void> signOut() {
    final store = widget.store;
    return confirmSignOut(
      context,
      account: store.studentPortal.account,
      added: addedDataOf(store),
      signOut: () async {
        if (mounted) setState(() => busy = true);
        try {
          await store.signOut();
        } finally {
          if (mounted) setState(() => busy = false);
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) => RidgeButton(
    label: 'Sign out',
    variant: RidgeButtonStyle.outline,
    expand: true,
    loading: busy,
    onPressed: signOut,
  );
}
