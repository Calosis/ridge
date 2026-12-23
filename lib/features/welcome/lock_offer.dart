import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../core/campus_clock.dart';
import '../../core/device_security.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/campus_landscape.dart';
import '../../ui/ridge_components.dart';

enum LockAnswer { lock, noThanks }

/// Asks whether Ridge should be locked, in a sheet over the page that is open.
///
/// Closes by itself with [LockAnswer.lock] once the phone has recognised its
/// owner. Null when the sheet was put away without an answer, or when [asks]
/// turned false: after signing out there is nothing left to lock.
Future<LockAnswer?> askToLock(
  BuildContext context, {
  required DeviceSecurity security,
  required Listenable changes,
  required bool Function() asks,
}) => showRidgeQuestion<LockAnswer>(
  context,
  builder: (_) => LockOffer(security: security, changes: changes, asks: asks),
);

class LockOffer extends StatefulWidget {
  const LockOffer({
    super.key,
    required this.security,
    required this.changes,
    required this.asks,
  });

  final DeviceSecurity security;

  /// Speaks up when [asks] may have changed.
  final Listenable changes;
  final bool Function() asks;

  @override
  State<LockOffer> createState() => _LockOfferState();
}

class _LockOfferState extends State<LockOffer> {
  ModalRoute<Object?>? _route;
  bool _closed = false;

  @override
  void initState() {
    super.initState();
    widget.changes.addListener(_check);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
  }

  @override
  void dispose() {
    widget.changes.removeListener(_check);
    super.dispose();
  }

  void _check() {
    if (widget.security.enabled) {
      _close(LockAnswer.lock);
    } else if (!widget.asks()) {
      _close(null);
    }
  }

  /// Once, and only this sheet: whatever lies over it stays.
  void _close(LockAnswer? answer) {
    final route = _route;
    if (_closed || !mounted || route == null || !route.isActive) return;
    _closed = true;
    final navigator = Navigator.of(context);
    route.isCurrent
        ? navigator.pop(answer)
        : navigator.removeRoute(route, answer);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.security,
    builder: (context, _) {
      final window = context.window;
      final large = MediaQuery.textScalerOf(context).scale(16) > 21;
      // On a phone on its side the picture stands beside the question. It
      // goes first when there is not room for everything.
      final beside = window.short && !window.compact && !large;
      final words = _words(context);
      final answers = _answers(context, note: !large);
      final bottom = RidgeSpace.m + MediaQuery.paddingOf(context).bottom;
      if (beside) {
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            RidgeSpace.gutter,
            RidgeSpace.s,
            RidgeSpace.gutter,
            bottom,
          ),
          child: Row(
            children: [
              const Expanded(child: LockPicture()),
              const SizedBox(width: RidgeSpace.l),
              Expanded(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    words,
                    const SizedBox(height: RidgeSpace.l),
                    answers,
                  ],
                ),
              ),
            ],
          ),
        );
      }
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(
                horizontal: RidgeSpace.gutter,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!large && !window.short) ...[
                    const SizedBox(height: RidgeSpace.xs),
                    LockPicture(
                      height: MediaQuery.sizeOf(context).height < 640
                          ? 120
                          : LockPicture.full,
                    ),
                    Divider(height: 1, color: context.rc.line),
                    const SizedBox(height: RidgeSpace.l),
                  ],
                  words,
                  // Large text needs the room at the bottom for the answers.
                  if (large) ...[const SizedBox(height: RidgeSpace.m), _note],
                ],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              RidgeSpace.gutter,
              RidgeSpace.l,
              RidgeSpace.gutter,
              bottom,
            ),
            child: answers,
          ),
        ],
      );
    },
  );

  Widget _words(BuildContext context) {
    final UnlockWay(:words, :backup, :onlyBackup) = widget.security.way;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text('Lock Ridge?', style: context.type.title),
        ),
        const SizedBox(height: RidgeSpace.xs),
        Text(
          [
            'Ridge will ask for $words when you open it.',
            'That keeps your marks and mail private.',
            if (!onlyBackup) '${sentenceCase(backup)} works too.',
          ].join(' '),
          style: context.type.body,
        ),
        if (widget.security.trouble case final trouble?) ...[
          const SizedBox(height: RidgeSpace.m),
          Semantics(
            liveRegion: true,
            child: Text(trouble.words, style: context.type.lead),
          ),
        ],
      ],
    );
  }

  Widget get _note => Text(
    'You can change this in You, under Security.',
    style: context.type.meta,
  );

  Widget _answers(BuildContext context, {required bool note}) {
    final busy = widget.security.busy;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RidgeButton(
          label: 'Lock Ridge',
          expand: true,
          // [_check] closes the sheet when this has worked.
          onPressed: busy ? null : widget.security.enable,
        ),
        const SizedBox(height: RidgeSpace.s),
        RidgeButton(
          label: 'No thanks',
          variant: RidgeButtonStyle.tonal,
          expand: true,
          onPressed: busy ? null : () => _close(LockAnswer.noThanks),
        ),
        if (note) ...[
          const SizedBox(height: RidgeSpace.m),
          Center(child: _note),
        ],
      ],
    );
  }
}

/// "Your fingerprint" for "your fingerprint", at the start of a sentence.
String sentenceCase(String words) =>
    words.isEmpty ? words : words[0].toUpperCase() + words.substring(1);

/// Ridge's locked door on a phone, with the marks and the mail behind it. It
/// stands still.
class LockPicture extends StatelessWidget {
  const LockPicture({super.key, this.height = full});

  static const full = 172.0;

  final double height;

  /// A clear night in spring, with the moon still behind the mountain and not
  /// behind the lock.
  static DateTime _evening(int year) => DateTime.utc(year, 10, 21, 20, 40);

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    return ExcludeSemantics(
      child: MediaQuery.withNoTextScaling(
        child: SizedBox(
          height: height,
          child: FittedBox(
            child: SizedBox(
              width: 300,
              height: full,
              child: ClipRect(
                child: Stack(
                  alignment: Alignment.topCenter,
                  children: [
                    Positioned(
                      left: 4,
                      top: 40,
                      child: _Paper(
                        PhosphorIconsDuotone.chartBar,
                        'Marks',
                        color: c.fynbos,
                        turn: -.12,
                      ),
                    ),
                    Positioned(
                      right: 4,
                      top: 40,
                      child: _Paper(
                        PhosphorIconsDuotone.envelopeSimple,
                        'Mail',
                        color: c.atlantic,
                        turn: .12,
                      ),
                    ),
                    Positioned(top: 6, child: _phone(context)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Taller than the picture, so its lower end is out of sight.
  Widget _phone(BuildContext context) => Container(
    width: 128,
    height: 190,
    padding: const EdgeInsets.all(5),
    decoration: ShapeDecoration(
      color: context.isNight ? context.rc.line : context.rc.ink,
      shape: ridgeShape(RidgeRadius.sheet),
      shadows: [
        BoxShadow(
          color: context.rc.shadow,
          blurRadius: 20,
          offset: const Offset(0, 8),
        ),
      ],
    ),
    child: ClipPath(
      clipper: ShapeBorderClipper(shape: ridgeShape(RidgeRadius.card)),
      child: Stack(
        alignment: Alignment.topCenter,
        children: [
          CampusLandscape(
            date: _evening(ClockScope.now(context).year),
            height: 180,
            view: const LandscapeView(center: .45),
            child: const SizedBox.expand(),
          ),
          const Positioned(
            top: 34,
            child: Icon(
              PhosphorIconsFill.lockKey,
              size: 46,
              color: Colors.white,
            ),
          ),
        ],
      ),
    ),
  );
}

/// A sheet of paper that looks out from behind the phone on one side.
class _Paper extends StatelessWidget {
  const _Paper(this.icon, this.word, {required this.color, required this.turn});

  final IconData icon;
  final String word;
  final Color color;

  /// Against the clock when it looks out on the left.
  final double turn;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    Widget line(double width) => Container(
      width: width,
      height: 5,
      margin: const EdgeInsets.only(bottom: 7),
      decoration: ShapeDecoration(
        color: c.ink3.withValues(alpha: .35),
        shape: const StadiumBorder(),
      ),
    );
    return Transform.rotate(
      angle: turn,
      child: Container(
        width: 116,
        height: 112,
        padding: const EdgeInsets.all(13),
        decoration: ShapeDecoration(
          color: c.surface,
          shape: ridgeShape(
            RidgeRadius.control,
            side: BorderSide(color: c.line),
          ),
          shadows: [
            BoxShadow(
              color: c.shadow,
              blurRadius: 14,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: turn < 0
              ? CrossAxisAlignment.start
              : CrossAxisAlignment.end,
          children: [
            Icon(icon, size: 24, color: color),
            const SizedBox(height: RidgeSpace.xs),
            Text(word, style: context.type.label.copyWith(color: c.ink)),
            const SizedBox(height: RidgeSpace.s),
            line(54),
            line(40),
          ],
        ),
      ),
    );
  }
}
