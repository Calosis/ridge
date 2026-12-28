import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../data/freshness.dart';
import '../../data/trouble.dart';
import '../../theme/ridge_theme.dart';
import '../landscape/desk_scene.dart';
import 'ridge_buttons.dart';
import 'ridge_messages.dart';
import 'ridge_posted.dart';
import 'ridge_surfaces.dart';

export '../landscape/desk_scene.dart' show DeskScene;

/// An account a student or staff member already has at UCT. Ridge has none of
/// its own.
///
/// | Account | Opens |
/// | --- | --- |
/// | [uct] | Timetable, exams, results, fees, notices, polls, reminders and library loans. Mail needs it first. |
/// | [outlook] | Mail, once, when UCT has not linked the mailbox yet |
/// | [amathuba] | Everything in Amathuba. Independent of [uct] |
///
/// The usernames are the ones UCT publishes for that sign-in, read in December
/// 2026:
/// - [uct]: icts.uct.ac.za/services-student-computing/uct-mobile, "enter your
///   studentnumber@myuct.ac.za" and "enter your staffnumber@wf.uct.ac.za".
/// - [outlook]: icts.uct.ac.za/services-student-computing/email-students, "Sign
///   in using your studentnumber@myuct.ac.za".
/// - [amathuba]: cilt.uct.ac.za/sites/default/files/media/documents/ched_uct_ac_za/1429/Amathuba%20Getting%20Started%20Student%20Guide.pdf,
///   "your normal UCT studentnumber@wf.uct.ac.za and password".
enum RidgeAccount {
  uct(
    name: 'UCT account',
    action: 'Sign in with UCT',
    ended: 'Your UCT sign-in ended',
    student: '@myuct.ac.za',
  ),
  outlook(
    name: 'Outlook',
    action: 'Sign in to Outlook',
    ended: 'Your Outlook sign-in ended',
    student: '@myuct.ac.za',
  ),
  amathuba(
    name: 'Amathuba',
    action: 'Sign in to Amathuba',
    ended: 'Your Amathuba sign-in ended',
    student: '@wf.uct.ac.za',
  );

  const RidgeAccount({
    required this.name,
    required this.action,
    required this.ended,
    required this.student,
  });

  final String name;

  /// The button that starts this sign-in, everywhere.
  final String action;

  /// What to say when it worked before and no longer does.
  final String ended;

  /// What a student types after their student number.
  final String student;

  /// What a member of staff types after their staff number.
  String get staff => '@wf.uct.ac.za';
}

/// One thing that signing in gives: a few words, and only what Ridge does.
class RidgeBenefit {
  const RidgeBenefit(this.icon, this.words, this.hue);

  final IconData icon;
  final String words;
  final RidgeHue hue;
}

/// Asks for a sign-in: what the student gets, and one button that goes
/// straight there.
///
/// [RidgeSignIn] fills a page that has nothing to show without the account.
/// [RidgeSignIn.section] is a card among things that work without one. Never
/// put two of them on one page.
///
/// Set [ended] when the student was signed in and UCT ended it. That reads
/// differently from never having signed in: it only says what comes back.
///
/// What to type as the username stands in [SignInHelp], around UCT's own page,
/// and nowhere else.
///
/// The page opens the sign-in from [onSignIn] and stays underneath, so signing
/// in returns to where the student was.
class RidgeSignIn extends StatelessWidget {
  const RidgeSignIn({
    super.key,
    this.title = '',
    required this.onSignIn,
    required this.scene,
    this.message,
    this.gives = const [],
    this.account = RidgeAccount.uct,
    this.ended = false,
    this.signedIn = false,
  }) : assert(ended || title != '', 'Say what signing in gives here'),
       assert(gives.length <= 4, 'Nobody reads more than four'),
       _section = false;

  const RidgeSignIn.section({
    super.key,
    this.title = '',
    required this.onSignIn,
    this.scene = DeskScene.timetable,
    this.message,
    this.ended = false,
  }) : assert(ended || title != '', 'Say what signing in gives here'),
       account = RidgeAccount.uct,
       gives = const [],
       signedIn = false,
       _section = true;

  /// What signing in gives here, in the student's words: "See your marks as UCT
  /// releases them". With [ended] the component writes the title itself.
  final String title;

  /// One more sentence when the title is not enough. With [ended]: what signing
  /// in again brings back, or what is still on screen from before.
  final String? message;

  /// What lies on the desk of the picture.
  final DeskScene scene;

  /// Two to four things that the page can do then.
  final List<RidgeBenefit> gives;
  final RidgeAccount account;
  final bool ended;

  /// Already signed in to UCT, which [account] uses as well.
  final bool signedIn;

  /// Null while a sign-in is already open.
  final VoidCallback? onSignIn;

  final bool _section;

  static const _again = 'Sign in again';

  @override
  Widget build(BuildContext context) => _section
      ? (ended ? _endedNote(context) : _card(context))
      : _page(context);

  Widget _picture(BuildContext context, {bool close = false}) =>
      ExcludeSemantics(
        child: RepaintBoundary(
          child: CustomPaint(
            painter: DeskPainter(scene, dark: context.isNight, close: close),
            size: Size.infinite,
          ),
        ),
      );

  /// The picture, what they get, and the way there, as one object. With room
  /// the picture stands beside the words.
  Widget _page(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
      final beside = box.maxWidth / scale >= 560;
      final wide = math.min(box.maxWidth, beside ? 820.0 : 560.0);
      final content = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              ended ? account.ended : title,
              style: context.type.heading,
            ),
          ),
          if (ended ? message ?? _carryOn : message case final message?) ...[
            const SizedBox(height: RidgeSpace.xs),
            Text(
              message,
              style: context.type.body.copyWith(color: context.rc.ink2),
            ),
          ],
          const SizedBox(height: RidgeSpace.l),
          if (!ended)
            for (final benefit in gives)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _Benefit(benefit),
              ),
          if (!ended && gives.isNotEmpty) const SizedBox(height: 6),
          RidgeButton(
            label: ended ? _again : account.action,
            expand: true,
            onPressed: onSignIn,
          ),
          if (signedIn && !ended) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: Text(
                'Uses your UCT sign-in',
                textAlign: TextAlign.center,
                style: context.type.meta,
              ),
            ),
          ],
        ],
      );
      return Align(
        alignment: AlignmentDirectional.topStart,
        child: SizedBox(
          width: wide,
          child: RidgeCard(
            padding: EdgeInsets.zero,
            child: beside
                ? Stack(
                    children: [
                      PositionedDirectional(
                        start: 0,
                        top: 0,
                        bottom: 0,
                        width: wide * .46,
                        child: _picture(context),
                      ),
                      Container(
                        constraints: const BoxConstraints(minHeight: 240),
                        alignment: Alignment.center,
                        padding: EdgeInsetsDirectional.only(
                          start: wide * .46 + RidgeSpace.xl,
                          end: RidgeSpace.xl,
                          top: RidgeSpace.xl,
                          bottom: RidgeSpace.xl,
                        ),
                        child: content,
                      ),
                    ],
                  )
                : Column(
                    children: [
                      SizedBox(
                        // Large text and small phones need the room more.
                        height: math.min(
                          wide * .44,
                          scale > 1.4 || MediaQuery.sizeOf(context).height < 720
                              ? 112
                              : 190,
                        ),
                        child: _picture(context),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                        child: content,
                      ),
                    ],
                  ),
          ),
        ),
      );
    },
  );

  /// What they get and the way there. The picture fills the end of the card.
  Widget _card(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
      final beside = box.maxWidth / scale >= 270;
      final wide = (box.maxWidth * .33).clamp(92.0, 150.0);
      final content = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: context.type.heading),
          if (message case final message?) ...[
            const SizedBox(height: RidgeSpace.xs),
            Text(message, style: context.type.meta),
          ],
          const SizedBox(height: 14),
          RidgeButton(label: account.action, onPressed: onSignIn),
        ],
      );
      return RidgeCard(
        padding: EdgeInsets.zero,
        child: beside
            ? Stack(
                children: [
                  PositionedDirectional(
                    end: 0,
                    top: 0,
                    bottom: 0,
                    width: wide,
                    child: _picture(context, close: true),
                  ),
                  Container(
                    constraints: BoxConstraints(
                      minHeight: wide * 1.1,
                      minWidth: double.infinity,
                    ),
                    alignment: AlignmentDirectional.centerStart,
                    padding: EdgeInsetsDirectional.only(
                      start: RidgeSpace.l,
                      end: wide + RidgeSpace.m,
                      top: RidgeSpace.l,
                      bottom: RidgeSpace.l,
                    ),
                    child: content,
                  ),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(height: 92, child: _picture(context)),
                  Padding(
                    padding: const EdgeInsets.all(RidgeSpace.l),
                    child: content,
                  ),
                ],
              ),
      );
    },
  );

  static const _carryOn = 'Sign in again to carry on here.';

  Widget _endedNote(BuildContext context) => RidgeNote(
    message ?? _carryOn,
    title: account.ended,
    tone: RidgeTone.caution,
    action: _again,
    onAction: onSignIn,
  );
}

class _Benefit extends StatelessWidget {
  const _Benefit(this.benefit);

  final RidgeBenefit benefit;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      RidgeGlyph(
        benefit.icon,
        color: context.rc.paint(benefit.hue).tone,
        size: 34,
      ),
      const SizedBox(width: RidgeSpace.m),
      Expanded(child: Text(benefit.words, style: context.type.body)),
    ],
  );
}

/// UCT cannot be reached, and the student is as signed in as before. For
/// `StudentPortal.offline`: never a sign-in, never "ended".
///
/// With something saved on the page it is no more than its date, because
/// nobody has to do anything about it.
class RidgeOfflineNote extends StatelessWidget {
  const RidgeOfflineNote({
    super.key,
    this.savedAt,
    this.waiting,
    required this.onRetry,
  }) : assert(
         (savedAt == null) != (waiting == null),
         'Say how old the page is, or what is missing from it',
       );

  /// When what is on the page came from UCT.
  final DateTime? savedAt;

  /// Without a saved copy: what is missing, as a sentence starts with it,
  /// "Your results".
  final String? waiting;

  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final waiting = this.waiting;
    if (waiting == null) {
      return RidgeUpdated(savedAt, goodFor: GoodFor.plans, onRetry: onRetry);
    }
    final what = waiting.startsWith('UCT')
        ? waiting
        : waiting.replaceRange(0, 1, waiting[0].toLowerCase());
    return RidgeNote(
      Trouble.offline.words(),
      title: 'Couldn’t load $what',
      posted: const RidgePosted(Trouble.offline),
      action: 'Try again',
      onAction: onRetry,
    );
  }
}
