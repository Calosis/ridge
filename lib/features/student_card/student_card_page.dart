import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../api/portal/student_portal.dart';

import '../../data/student_card/student_card.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_select.dart';
import '../practical/practical_topics.dart';
import '../student/student_login_page.dart';
import 'card_faces.dart';
import 'card_flight.dart';
import 'card_sheets.dart';

import 'card_words.dart';

enum _Edit { photo, noPhoto, name, student, peopleSoft }

/// The student's name and student number, a tap away from the clipboard, and
/// the PeopleSoft ID when Ridge has it. For looking them up: it is not, and
/// does not imitate, UCT's own student card.
class StudentCardPage extends StatefulWidget {
  const StudentCardPage({super.key, required this.store, this.from});

  final CampusStore store;

  /// The `CardFlight.tag` of the small card that opens into this one.
  final Object? from;

  @override
  State<StudentCardPage> createState() => _StudentCardPageState();
}

class _StudentCardPageState extends State<StudentCardPage> {
  late final StudentCard card = widget.store.card;
  late (int, int) _asked;

  /// Another account, or a session that came back.
  (int, int) get _session => (card.turn, card.portal.generation);

  @override
  void initState() {
    super.initState();
    _asked = _session;
    card.addListener(_changed);
    unawaited(card.refresh());
  }

  @override
  void dispose() {
    card.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (_asked == _session) return;
    _asked = _session;
    unawaited(card.refresh());
  }

  Future<void> _retry() async {
    if (!card.portal.authenticated) await card.portal.restore();
    if (!mounted) return;
    await card.refresh(force: true);

    // A number that is missing says so itself.
    final session = card.portal.session;
    if (!mounted || card.gap != null) return;
    if (session == StudentSession.active && card.answered) return;
    showRidgeTrouble(context, switch (session) {
      StudentSession.active => Trouble.noAnswer,
      StudentSession.unconfirmed => Trouble.offline,
      _ => Trouble.signIn,
    });
  }

  Future<void> _signIn() async {
    await StudentLoginPage.open(context, card.portal);
  }

  Future<void> _pickPhoto() async {
    final turn = card.turn;
    String? problem;
    try {
      // Choosing a picture is part of using Ridge, so it does not lock.
      widget.store.security.openedOutside(true);
      final picked = await FilePicker.pickFiles(type: FileType.image);
      if (picked.isEmpty || turn != card.turn) return;
      final file = picked.first;
      if ((await file.length() ?? 0) > 40 * 1024 * 1024) {
        problem = 'That picture is too big. Choose a smaller one.';
      } else {
        final bytes = await file.readAsBytes();
        // The picker leaves copies in the cache.
        unawaited(FilePicker.clearTemporaryFiles().catchError((_) => false));
        if (turn != card.turn) return;
        await card.setPhoto(bytes);
      }
    } on CardSaveException {
      problem = 'Your phone didn’t save the photo. Try again.';
    } on Exception {
      problem = 'Ridge can’t open that picture. Choose another one.';
    } finally {
      widget.store.security.openedOutside(false);
    }
    if (problem != null) _tell(problem);
  }

  void _tell(String message) {
    if (!mounted) return;
    showRidgeToast(context, message, icon: PhosphorIconsRegular.warningCircle);
  }

  Future<void> _edit(_Edit choice) async {
    switch (choice) {
      case _Edit.photo:
        await _pickPhoto();
      case _Edit.noPhoto:
        try {
          await card.setPhoto(null);
        } on CardSaveException {
          _tell('Your phone didn’t remove the photo. Try again.');
        }
      case _Edit.name:
        await enterName(context, card);
      case _Edit.student:
        await enterNumber(context, card, StudentNumber.student);
      case _Edit.peopleSoft:
        await enterNumber(context, card, StudentNumber.peopleSoft);
    }
  }

  Future<void> _photoTapped() async {
    if (card.photo == null) return _pickPhoto();
    final choice = await showRidgeOptions(
      context,
      title: 'Your photo',
      options: _photoOptions,
    );
    if (choice != null && mounted) await _edit(choice);
  }

  List<RidgeOption<_Edit>> get _photoOptions => [
    RidgeOption(
      _Edit.photo,
      card.photo == null ? 'Add a photo' : 'Change photo',
    ),
    if (card.photo != null) const RidgeOption(_Edit.noPhoto, 'Remove photo'),
  ];

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: card,
    builder: (context, _) {
      if (!card.exists) {
        return RidgePage(
          title: 'Student card',
          children: [
            RidgeSignIn(
              title: 'Your student number, always with you',
              scene: DeskScene.card,
              gives: const [
                RidgeBenefit(
                  PhosphorIconsDuotone.identificationCard,
                  'With your PeopleSoft ID',
                  RidgeHue.atlantic,
                ),
                RidgeBenefit(
                  PhosphorIconsDuotone.copy,
                  'Copy either one with a tap',
                  RidgeHue.kelp,
                ),
                RidgeBenefit(
                  PhosphorIconsDuotone.deviceMobile,
                  'Kept on this phone, so it works offline',
                  RidgeHue.fynbos,
                ),
              ],
              onSignIn: _signIn,
            ),
          ],
        );
      }

      return RidgePage(
        title: 'Student card',
        onRefresh: _retry,
        actions: [
          RidgeActionMenu(
            label: 'Change the card',
            icon: PhosphorIconsRegular.pencilSimple,
            options: [
              ..._photoOptions,
              const RidgeOption(_Edit.name, 'Change the name'),
              for (final (edit, number) in const [
                (_Edit.student, StudentNumber.student),
                (_Edit.peopleSoft, StudentNumber.peopleSoft),
              ])
                RidgeOption(
                  edit,
                  card.shown.contains(number)
                      ? 'Correct the ${within(number)}'
                      : 'Add your ${within(number)}',
                ),
            ],
            onSelected: _edit,
          ),
        ],
        children: [
          _card(context),
          const SizedBox(height: RidgeSpace.xl),
          RidgeGroup(
            inset: RidgeSpace.l,
            children: [
              RidgeRow(
                title: 'Lost, new or broken card',
                onTap: () => openPracticalGuide(context, widget.store, 'card'),
              ),
            ],
          ),
        ],
      );
    },
  );

  Widget _card(BuildContext context) {
    final gutters = ridgeGutters(context, max: RidgeSpace.maxContent);
    final room = context.window.size.width - gutters.horizontal;
    return CardFlight(
      tag: widget.from,
      child: CardFront(
        card: card,
        actions: CardActions(
          photo: _photoTapped,
          enter: (number) => enterNumber(context, card, number),
          settle: (number) => settleNumber(context, card, number),
          retry: _retry,
          signIn: _signIn,
        ),
        wide: room / MediaQuery.textScalerOf(context).scale(1) >= 540,
      ),
    );
  }
}
