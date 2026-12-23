import 'dart:math' as math;

import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../data/mail/mail_models.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_skeleton.dart';
import 'mail_sender.dart';
import 'mail_swipe.dart';

/// Someone's own pigment, the same in the list and on the open message.
RidgePaint mailPersonPaint(BuildContext context, MailPerson person) =>
    context.rc.coursePaint(mailSeed(person));

String mailSeed(MailPerson person) =>
    person.address.isEmpty ? person.name : person.key;

/// Who a message is about: whoever wrote it, or in Sent and Drafts the first
/// person it is for.
MailPerson mailPerson(MailMessage message, {bool outgoing = false}) =>
    outgoing && (message.to?.isNotEmpty ?? false)
    ? message.to!.first
    : mailWriter(message);

/// The name on a row: "To Naledi Mokoena, Thandeka Ndlovu" in Sent.
String mailRowName(MailMessage message, {bool outgoing = false}) {
  final to = outgoing ? message.to : null;
  return to == null
      ? mailWriter(message).label
      : to.isEmpty
      ? 'No recipient yet'
      : 'To ${to.map((person) => person.label).join(', ')}';
}

/// Stands in when a name has no letters to take initials from.
IconData? mailPersonIcon(MailPerson person) =>
    RidgeAvatar.initials(person.label).isEmpty
    ? PhosphorIconsFill.envelopeSimple
    : null;

/// Someone's initials in their own pigment: solid while their message is
/// unread, a tint once it has been read. While messages are being chosen, a
/// chosen one shows a tick instead.
class MailAvatar extends StatelessWidget {
  const MailAvatar({
    super.key,
    required this.person,
    this.size = _avatar,
    this.solid = true,
    this.picked = false,
  });

  final MailPerson person;
  final double size;
  final bool solid;
  final bool picked;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final paint = mailPersonPaint(context, person);
    final color = picked
        ? c.onPrimary
        : solid
        ? paint.onSolid
        : paint.tone;
    final icon = picked ? PhosphorIconsBold.check : mailPersonIcon(person);
    final duration = context.reduceMotion ? Duration.zero : RidgeMotion.quick;
    return ExcludeSemantics(
      child: AnimatedContainer(
        duration: duration,
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: picked
              ? c.primary
              : solid
              ? paint.solid
              : paint.wash,
        ),
        child: AnimatedSwitcher(
          duration: duration,
          transitionBuilder: (child, animation) =>
              ScaleTransition(scale: animation, child: child),
          child: icon != null
              ? Icon(icon, key: ValueKey(icon), size: size / 2, color: color)
              : Text(
                  RidgeAvatar.initials(person.label),
                  textScaler: TextScaler.noScaling,
                  style: context.type.label.copyWith(color: color),
                ),
        ),
      ),
    );
  }
}

/// Whether a line is too short for a name and a time next to each other.
bool _stacks(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(16) > 21;

const _avatar = 40.0;
const _edge = RidgeSpace.gutter;

/// Where the words of a row start on its surface.
const mailTextEdge = _edge + _avatar + 14;

/// The geometry of an inbox row. Real rows and loading rows both fill it, so
/// nothing moves when the mail arrives.
class _RowFrame extends StatelessWidget {
  const _RowFrame({
    required this.avatar,
    required this.sender,
    required this.time,
    required this.subject,
    required this.preview,
    this.marks,
    this.unread,
    this.selected = false,
  });

  final Widget avatar;
  final Widget sender;
  final Widget time;
  final Widget subject;
  final Widget preview;
  final Widget? marks;
  final Widget? unread;

  /// Open beside the list.
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    return Stack(
      children: [
        Positioned.fill(
          left: 6,
          right: 6,
          top: 5,
          bottom: 5,
          child: AnimatedContainer(
            duration: context.reduceMotion ? Duration.zero : RidgeMotion.quick,
            decoration: ShapeDecoration(
              color: c.neutralFill.withValues(
                alpha: selected ? c.neutralFill.a : 0,
              ),
              shape: ridgeShape(RidgeRadius.control),
            ),
          ),
        ),
        // In the margin, so it never moves the text.
        if (unread != null) Positioned(left: 7, top: 30, child: unread!),
        Padding(
          padding: const EdgeInsets.fromLTRB(_edge, 13, RidgeSpace.l, 13),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(padding: const EdgeInsets.only(top: 1), child: avatar),
              const SizedBox(width: mailTextEdge - _edge - _avatar),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_stacks(context)) ...[
                      sender,
                      subject,
                      const SizedBox(height: 2),
                      preview,
                      const SizedBox(height: 2),
                      Row(children: [time, ?marks]),
                    ] else ...[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Expanded(child: sender),
                          const SizedBox(width: 10),
                          time,
                        ],
                      ),
                      const SizedBox(height: 1),
                      Row(
                        children: [
                          Expanded(child: subject),
                          ?marks,
                        ],
                      ),
                      const SizedBox(height: 2),
                      preview,
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// One message in the inbox. Unread mail carries weight, a mark in the margin
/// and two lines of what it says; read mail steps back to one.
class RidgeMailRow extends StatelessWidget {
  const RidgeMailRow({
    super.key,
    required this.message,
    required this.when,
    required this.onOpen,
    this.onFlag,
    this.onPick,
    this.right,
    this.left,
    this.selected = false,
    this.outgoing = false,
    this.picked,
  });

  final MailMessage message;
  final String when;

  /// Given the middle of the avatar on the screen, which the message grows
  /// out of.
  final ValueChanged<Offset> onOpen;

  /// Null when this mailbox cannot be changed. A set flag still shows.
  final VoidCallback? onFlag;

  /// Starts choosing messages with this one, or adds and removes it. Reached by
  /// a long press, a right click and the menu key.
  final VoidCallback? onPick;

  /// Shortcuts for what can also be done from the open message, and for
  /// several messages at once from [MailSelectionBar].
  final MailSwipeAction? right;
  final MailSwipeAction? left;

  /// Open beside the list. See [RidgeListDetail.selected].
  final bool selected;

  /// In Sent and Drafts: names who it is for.
  final bool outgoing;

  /// Whether it is chosen. Null while messages are not being chosen.
  final bool? picked;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final t = context.type;
    final unread = !message.isRead;
    final choosing = picked != null;
    final swipes = [
      if (!choosing) ...[?right, ?left],
    ];
    final preview = message.preview.replaceAll(RegExp(r'\s+'), ' ').trim();
    return MailSwipe(
      right: choosing ? null : right,
      left: choosing ? null : left,
      child: CallbackShortcuts(
        bindings: {
          if (onPick case final pick?) ...{
            const SingleActivator(LogicalKeyboardKey.contextMenu): pick,
            const SingleActivator(LogicalKeyboardKey.f10, shift: true): pick,
          },
        },
        child: GestureDetector(
          excludeFromSemantics: true,
          onSecondaryTap: onPick,
          child: Stack(
            children: [
              Semantics(
                container: true,
                label: unread ? null : 'Read',
                selected: selected ? true : null,
                checked: picked,
                customSemanticsActions: {
                  for (final swipe in swipes)
                    CustomSemanticsAction(label: swipe.label): swipe.onTrigger,
                },
                child: RidgePress(
                  onTap: choosing
                      ? onPick
                      : () => onOpen(
                          (context.findRenderObject()! as RenderBox)
                              .localToGlobal(
                                const Offset(_edge + _avatar / 2, 34),
                              ),
                        ),
                  onLongPress: onPick,
                  depth: .985,
                  child: RidgeResize(
                    clipBehavior: Clip.none,
                    child: _RowFrame(
                      selected: picked ?? selected,
                      unread: unread
                          ? Semantics(
                              label: 'Unread',
                              child: Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: c.link,
                                ),
                              ),
                            )
                          : null,
                      avatar: MailAvatar(
                        person: mailPerson(message, outgoing: outgoing),
                        solid: unread || selected,
                        picked: picked ?? false,
                      ),
                      sender: Text.rich(
                        TextSpan(
                          text: mailRowName(message, outgoing: outgoing),
                          children: [
                            if (outgoing ? null : mailRowAddress(message)
                                case final address?)
                              TextSpan(text: '  $address', style: t.meta),
                          ],
                        ),
                        maxLines: _stacks(context) ? 2 : 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.lead.copyWith(
                          fontWeight: unread ? null : FontWeight.w500,
                        ),
                      ),
                      time: Text(
                        when,
                        style: t.code.copyWith(
                          color: unread ? c.link : c.ink3,
                          fontWeight: unread ? FontWeight.w600 : null,
                        ),
                      ),
                      subject: Text(
                        message.subject.isEmpty
                            ? '(No subject)'
                            : message.subject,
                        maxLines: _stacks(context) ? 2 : 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.label.copyWith(
                          color: unread ? c.ink : c.ink2,
                          fontWeight: unread ? null : FontWeight.w400,
                        ),
                      ),
                      marks: !message.attachments
                          ? null
                          : Padding(
                              padding: const EdgeInsets.only(left: 8),
                              child: Icon(
                                PhosphorIconsBold.paperclip,
                                size: 14,
                                color: c.ink3,
                                semanticLabel: 'Has attachments',
                              ),
                            ),
                      preview: Padding(
                        // Room for the flag, which is a button of its own.
                        padding: EdgeInsets.only(
                          right: _stacks(context) ? 0 : 32,
                        ),
                        child: Text(
                          preview.isEmpty ? 'No text' : preview,
                          maxLines: unread ? 2 : 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.meta.copyWith(color: unread ? null : c.ink3),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (!choosing && (onFlag != null || message.isFlagged))
                Positioned(
                  right: 3,
                  bottom: 0,
                  child: RidgePress(
                    label: onFlag == null
                        ? 'Flagged'
                        : message.isFlagged
                        ? 'Remove flag'
                        : 'Flag for later',
                    onTap: onFlag,
                    haptic: true,
                    child: SizedBox(
                      width: 44,
                      height: 44,
                      child: AnimatedSwitcher(
                        duration: context.reduceMotion
                            ? Duration.zero
                            : RidgeMotion.quick,
                        transitionBuilder: (child, animation) =>
                            ScaleTransition(scale: animation, child: child),
                        child: Icon(
                          message.isFlagged
                              ? PhosphorIconsFill.flag
                              : PhosphorIconsRegular.flag,
                          key: ValueKey(message.isFlagged),
                          size: 17,
                          color: message.isFlagged ? c.disa : c.ink3,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A bar the height of a line of text, so loading rows match loaded ones at
/// every text size.
class MailSkeletonLine extends StatelessWidget {
  const MailSkeletonLine(this.style, {super.key, this.width, this.fill = 1});

  final TextStyle style;
  final double? width;
  final double fill;

  @override
  Widget build(BuildContext context) {
    final text = MediaQuery.textScalerOf(context).scale(style.fontSize!);
    final block = SkeletonBlock(height: text * .72, width: width);
    return SizedBox(
      height: text * style.height!,
      child: Align(
        alignment: Alignment.centerLeft,
        widthFactor: width == null ? null : 1,
        child: width == null
            ? FractionallySizedBox(widthFactor: fill, child: block)
            : block,
      ),
    );
  }
}

class MailSkeleton extends StatelessWidget {
  const MailSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    const senders = [.62, .44, .7, .5, .58, .4, .66];
    const subjects = [.86, .94, .7, .9, .64, .8, .92];
    final gutters = ridgeGutters(context);
    return RidgeSkeleton(
      child: Column(
        children: [
          Padding(
            padding: gutters.copyWith(top: RidgeSpace.m, bottom: 10),
            child: MailSkeletonLine(t.heading, fill: .24),
          ),
          Padding(
            padding: gutters,
            child: RidgeGroup(
              inset: mailTextEdge,
              children: [
                for (var i = 0; i < senders.length; i++)
                  _RowFrame(
                    avatar: const SkeletonBlock(
                      width: _avatar,
                      height: _avatar,
                      radius: _avatar / 2,
                    ),
                    sender: MailSkeletonLine(t.lead, fill: senders[i]),
                    time: MailSkeletonLine(t.code, width: 34),
                    subject: MailSkeletonLine(t.label, fill: subjects[i % 7]),
                    // The newest mail is the mail most likely to be unread.
                    preview: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        MailSkeletonLine(t.meta),
                        if (i < 2)
                          MailSkeletonLine(
                            t.meta,
                            fill: math.max(.3, 1 - senders[i]),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The bar at the bottom of a mail page, which slides in and out. Always hand
/// this to the page, also when [child] is null: a page whose bar appears later
/// would build its list again from the start.
class MailBottomBar extends StatelessWidget {
  const MailBottomBar({super.key, required this.child});

  final Widget? child;

  @override
  Widget build(BuildContext context) => RidgeResize(
    alignment: Alignment.topCenter,
    child: child ?? const SizedBox(width: double.infinity),
  );
}

/// Goes at the end of the page while its [MailBottomBar] is empty, to clear the
/// system's own bar.
class MailBottomRoom extends StatelessWidget {
  const MailBottomRoom({super.key});

  @override
  Widget build(BuildContext context) => SliverToBoxAdapter(
    child: SizedBox(height: MediaQuery.paddingOf(context).bottom),
  );
}
