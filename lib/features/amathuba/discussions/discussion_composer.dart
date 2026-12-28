import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../api/amathuba/course_tools_api.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import '../assignments/activity_parts.dart';
import '../learning_course_components.dart';
import 'discussion_byline.dart';
import 'discussion_feed.dart';

/// Writes a thread or a reply at the bottom of the page. A reply is one line
/// until somebody writes in it, and then gets room and a button that says what
/// it does. Sending, a failure and waiting for approval are all shown here,
/// next to the words themselves.
class DiscussionComposer extends StatefulWidget {
  const DiscussionComposer({super.key, required this.feed});

  final DiscussionFeed feed;

  @override
  State<DiscussionComposer> createState() => _DiscussionComposerState();
}

class _DiscussionComposerState extends State<DiscussionComposer> {
  final messageFocus = FocusNode();
  late String? target = widget.feed.target?.id;
  late bool sending = widget.feed.sending;

  DiscussionFeed get feed => widget.feed;

  @override
  void initState() {
    super.initState();
    feed.addListener(_changed);
    messageFocus.addListener(_focused);
  }

  void _focused() => setState(() {});

  @override
  void didUpdateWidget(covariant DiscussionComposer old) {
    super.didUpdateWidget(old);
    if (old.feed == feed) return;
    old.feed.removeListener(_changed);
    feed.addListener(_changed);
  }

  @override
  void dispose() {
    feed.removeListener(_changed);
    messageFocus.dispose();
    super.dispose();
  }

  void _changed() {
    final next = feed.target?.id;
    if (next != null && next != target) messageFocus.requestFocus();
    if (sending && !feed.sending && feed.sendError == null) {
      FocusScope.of(context).unfocus();
    }
    setState(() {
      target = next;
      sending = feed.sending;
    });
  }

  @override
  Widget build(BuildContext context) {
    final replying = feed.thread != null;
    final note = feed.sendError ?? feed.sendResult;
    return RidgeActionBar(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ActivityReveal(
            visible: note != null,
            child: Padding(
              padding: const EdgeInsets.only(bottom: RidgeSpace.m),
              child: Semantics(
                liveRegion: true,
                child: RidgeNote(
                  note ?? '',
                  tone: feed.sendError != null
                      ? RidgeTone.error
                      : RidgeTone.success,
                  onDismiss: () => feed.update(
                    () => feed.sendError = feed.sendResult = null,
                  ),
                ),
              ),
            ),
          ),
          if (replying)
            _writing(context, replying)
          else
            ActivitySwitch(
              value: feed.writing,
              child: feed.writing
                  ? _writing(context, replying)
                  : RidgeButton(
                      label: feed.drafted
                          ? 'Keep writing'
                          : 'Start a discussion',
                      expand: true,
                      onPressed: () => feed.update(() {
                        feed
                          ..writing = true
                          ..sendResult = null;
                      }),
                    ),
            ),
        ],
      ),
    );
  }

  Widget _writing(BuildContext context, bool replying) {
    final target = feed.target;
    final active =
        !replying ||
        messageFocus.hasFocus ||
        feed.drafted ||
        feed.sending ||
        target != null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ActivityReveal(
          visible: !replying || target != null,
          child: _Heading(
            replying ? 'Reply to ${_whom(target)}' : 'New thread',
            icon: replying
                ? PhosphorIconsBold.x
                : PhosphorIconsRegular.caretDown,
            label: replying
                ? 'Reply to the thread instead'
                : 'Close. Your text stays here',
            onTap: feed.sending
                ? null
                : () {
                    if (!replying) FocusScope.of(context).unfocus();
                    feed.update(
                      () =>
                          replying ? feed.target = null : feed.writing = false,
                    );
                  },
          ),
        ),
        _fields(context, replying, active),
        // It comes up with the keyboard, so it is there at once.
        if (active)
          Padding(
            padding: const EdgeInsets.only(top: RidgeSpace.m),
            child: _send(context, replying),
          ),
      ],
    );
  }

  String _whom(AmathubaDiscussionPost? target) =>
      target == null ? '' : inSentenceWriter(target);

  Widget _send(BuildContext context, bool replying) {
    final words = Semantics(
      liveRegion: feed.sending,
      child: Text(
        feed.sending ? 'Sending to Amathuba' : 'People will see your name.',
        style: context.type.meta,
      ),
    );
    final button = RidgeButton(
      label: replying ? 'Post reply' : 'Post thread',
      loading: feed.sending,
      expand: largeText(context),
      onPressed: feed.ready ? feed.send : null,
    );
    return largeText(context)
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              words,
              const SizedBox(height: RidgeSpace.s),
              button,
            ],
          )
        : Row(
            children: [
              Expanded(child: words),
              const SizedBox(width: RidgeSpace.m),
              button,
            ],
          );
  }

  Widget _fields(BuildContext context, bool replying, bool active) {
    final c = context.rc;
    final short = context.window.short;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: c.surface,
        shape: ridgeShape(RidgeRadius.control, side: BorderSide(color: c.line)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!replying) ...[
            _BareField(
              controller: feed.subject,
              label: 'Subject',
              hint: 'Subject',
              enabled: !feed.sending,
              autofocus: !feed.drafted,
              style: context.type.lead,
              action: TextInputAction.next,
            ),
            Divider(
              indent: RidgeSpace.l,
              endIndent: RidgeSpace.l,
              color: c.line.withValues(alpha: .7),
            ),
          ],
          _BareField(
            controller: feed.message,
            focusNode: messageFocus,
            label: 'Message',
            hint: replying
                ? 'Reply to ${_whom(feed.target ?? feed.root)}'
                : 'What do you want to ask or say?',
            enabled: !feed.sending,
            minLines: short || !active
                ? 1
                : replying
                ? 3
                : 5,
            maxLines: short ? 3 : 8,
            style: context.type.body,
          ),
        ],
      ),
    );
  }
}

/// Keeps the composer above the keyboard and lets it scroll by itself where
/// the two leave little room, such as on a phone on its side.
class ComposerSpace extends StatelessWidget {
  const ComposerSpace({super.key, required this.height, required this.child});

  /// What is left of the screen above the keyboard.
  final double height;
  final Widget child;

  static double of(BuildContext context) {
    final media = MediaQuery.of(context);
    return media.size.height - media.viewInsets.bottom - media.padding.top;
  }

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(
      maxHeight: math.max(
        height * .7,
        math.min(190, height - RidgeSpace.xxl * 2),
      ),
    ),
    child: SingleChildScrollView(reverse: true, child: child),
  );
}

/// What is being written, and the way out of it.
class _Heading extends StatelessWidget {
  const _Heading(
    this.title, {
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final String title;
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: RidgeSpace.xs),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.type.heading,
          ),
        ),
        RidgeRoundButton(
          icon: icon,
          label: label,
          color: context.rc.ink2,
          background: Colors.transparent,
          onTap: onTap,
        ),
      ],
    ),
  );
}

class _BareField extends StatelessWidget {
  const _BareField({
    required this.controller,
    required this.label,
    required this.hint,
    required this.enabled,
    required this.style,
    this.focusNode,
    this.minLines = 1,
    this.maxLines = 1,
    this.autofocus = false,
    this.action,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  final String label;
  final String hint;
  final bool enabled;
  final bool autofocus;
  final int minLines;
  final int maxLines;
  final TextStyle style;
  final TextInputAction? action;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    // design: subject and message share one surface, which RidgeTextField cannot
    child: TextField(
      controller: controller,
      focusNode: focusNode,
      enabled: enabled,
      autofocus: autofocus,
      minLines: minLines,
      maxLines: maxLines,
      textInputAction: action,
      textCapitalization: TextCapitalization.sentences,
      style: style,
      decoration: InputDecoration(
        hintText: hint,
        filled: false,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        disabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: RidgeSpace.l,
          vertical: 14,
        ),
      ),
    ),
  );
}
