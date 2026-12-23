import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../theme/ridge_theme.dart';
import '../../../ui/campus_landscape.dart';
import '../../../ui/ridge_components.dart';
import '../assignments/activity_parts.dart';
import 'discussion_feed.dart';
import 'discussion_thread.dart';

/// Writes a thread or a reply at the bottom of the page. Sending, a failure
/// and waiting for approval are all shown here, next to the words themselves.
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
  }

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
          ActivityReveal(
            visible: feed.target != null,
            child: _Target(
              name: feed.target?.author ?? '',
              onClear: feed.sending
                  ? null
                  : () => feed.update(() => feed.target = null),
            ),
          ),
          ActivitySwitch(
            value: replying || feed.writing,
            child: replying || feed.writing
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(child: _fields(context, replying)),
                      const SizedBox(width: RidgeSpace.s),
                      _SendButton(
                        label: replying ? 'Post reply' : 'Post thread',
                        busy: feed.sending,
                        onTap: feed.ready ? feed.send : null,
                      ),
                    ],
                  )
                : RidgeButton(
                    label: 'Start a discussion',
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

  Widget _fields(BuildContext context, bool replying) {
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
                ? 'Reply to ${shortName((feed.target ?? feed.root!).author)}'
                : 'What do you want to ask or say?',
            enabled: !feed.sending,
            minLines: replying || short ? 1 : 3,
            maxLines: short ? 3 : 6,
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

class _SendButton extends StatelessWidget {
  const _SendButton({
    required this.label,
    required this.busy,
    required this.onTap,
  });

  final String label;
  final bool busy;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    if (busy) {
      return Semantics(
        label: 'Sending',
        child: Container(
          width: 50,
          height: 50,
          alignment: Alignment.center,
          decoration: BoxDecoration(shape: BoxShape.circle, color: c.primary),
          child: RidgeLoader(width: 30, height: 12, color: c.onPrimary),
        ),
      );
    }
    return RidgeRoundButton(
      size: 50,
      icon: PhosphorIconsFill.paperPlaneRight,
      label: label,
      color: onTap == null ? c.ink3 : c.onPrimary,
      background: onTap == null ? c.neutralFill : c.primary,
      onTap: onTap,
    );
  }
}

class _Target extends StatelessWidget {
  const _Target({required this.name, required this.onClear});

  final String name;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(
          'Replying to $name',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.type.label,
        ),
      ),
      RidgeRoundButton(
        icon: PhosphorIconsBold.x,
        label: 'Reply to the thread instead',
        color: context.rc.ink2,
        background: Colors.transparent,
        onTap: onClear,
      ),
    ],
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
