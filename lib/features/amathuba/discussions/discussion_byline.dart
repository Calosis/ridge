import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../api/amathuba/amathuba_client.dart';
import '../../../api/amathuba/course_tools_api.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';
import 'discussion_thread.dart';
import 'topics_seen.dart';

IconData? _icon(AmathubaDiscussionPost post) =>
    post.deleted ||
        post.author == 'Anonymous' ||
        RidgeAvatar.initials(post.author).isEmpty
    ? PhosphorIconsRegular.user
    : null;

/// The same person has the same pigment everywhere. The student has the colour
/// of their own buttons, and a deleted post has nobody.
RidgePaint _pigment(BuildContext context, AmathubaDiscussionPost post) {
  final c = context.rc;
  if (post.deleted) {
    return RidgePaint(solid: c.ink3, tone: c.ink3, wash: c.sunk);
  }
  return isMine(post)
      ? RidgePaint(
          solid: c.primary,
          onSolid: c.onPrimary,
          tone: c.link,
          wash: c.neutralFill,
        )
      : c.paint(RidgeColors.hueFor(post.authorId ?? post.author));
}

/// What a post is signed with: "You" for the student's own.
String writerName(AmathubaDiscussionPost post) => post.deleted
    ? 'Deleted post'
    : isMine(post)
    ? 'You'
    : post.author;

/// The same in a small row.
String shortWriter(AmathubaDiscussionPost post) =>
    isMine(post) ? 'You' : shortName(post.author);

/// And after another word: "To you", "To Lindiwe".
String inSentenceWriter(AmathubaDiscussionPost post) =>
    isMine(post) ? 'you' : shortName(post.author);

/// Who wrote a post and when. Their Amathuba picture takes the place of the
/// initials if there is one. Laid out as [RidgeByline], which would take the
/// initials of "You".
class DiscussionByline extends StatelessWidget implements PreferredSizeWidget {
  const DiscussionByline({
    super.key,
    required this.post,
    required this.client,
    required this.detail,
    this.lead,
    this.onPaint = false,
    this.mineApart = false,
    this.size = RidgeAvatar.regular,
  });

  final AmathubaDiscussionPost post;
  final AmathubaClient client;
  final String detail;

  /// Before the [detail] and stronger, when it concerns the student.
  final String? lead;

  /// In a painted header, rather than in the writer's own pigment on paper.
  final bool onPaint;

  /// Among the posts of others the student's own have their mark at the other
  /// side, as in any chat, so that they are found without reading a name.
  final bool mineApart;

  /// Of the avatar.
  final double size;

  @override
  Size get preferredSize => const Size.fromHeight(74);

  @override
  Widget build(BuildContext context) {
    final c = context.rc;
    final apart = mineApart && isMine(post) && !post.deleted;
    final avatar = DiscussionAvatar(
      post: post,
      client: client,
      size: size,
      onPaint: onPaint,
    );
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.5,
      child: Row(
        children: [
          if (!apart) ...[avatar, const SizedBox(width: 12)],
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  writerName(post),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.type.label.copyWith(
                    color: onPaint ? Colors.white : c.ink,
                  ),
                ),
                Text.rich(
                  TextSpan(
                    children: [
                      if (lead case final lead?)
                        TextSpan(
                          text: '$lead · ',
                          style: context.type.meta.copyWith(
                            color: c.link,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      TextSpan(text: detail),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.type.meta.copyWith(
                    color: onPaint
                        ? Colors.white.withValues(alpha: .86)
                        : c.ink2,
                  ),
                ),
              ],
            ),
          ),
          if (apart) ...[const SizedBox(width: 12), avatar],
        ],
      ),
    );
  }
}

/// The writer alone.
class DiscussionAvatar extends StatelessWidget {
  const DiscussionAvatar({
    super.key,
    required this.post,
    required this.client,
    this.size = RidgeAvatar.regular,
    this.onPaint = false,
  });

  final AmathubaDiscussionPost post;
  final AmathubaClient client;
  final double size;
  final bool onPaint;

  @override
  Widget build(BuildContext context) => _AuthorPhoto(
    authorId: post.authorId,
    client: client,
    builder: (context, photo) => RidgeAvatar(
      post.author,
      size: size,
      icon: _icon(post),
      photo: photo,
      paint: onPaint ? null : _pigment(context, post),
    ),
  );
}

/// Loads a writer's picture with the student's own Amathuba session, and drops
/// one that arrives after the account changed.
class _AuthorPhoto extends StatefulWidget {
  const _AuthorPhoto({
    required this.authorId,
    required this.client,
    required this.builder,
  });

  final String? authorId;
  final AmathubaClient client;
  final Widget Function(BuildContext context, ImageProvider? photo) builder;

  @override
  State<_AuthorPhoto> createState() => _AuthorPhotoState();
}

class _AuthorPhotoState extends State<_AuthorPhoto> {
  Future<Uint8List?>? photo;
  int? session;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant _AuthorPhoto old) {
    super.didUpdateWidget(old);
    if (old.authorId != widget.authorId ||
        old.client != widget.client ||
        session != widget.client.sessionRevision) {
      _load();
    }
  }

  void _load() {
    session = widget.client.sessionRevision;
    final id = widget.authorId;
    photo = id == null ? null : widget.client.profilePhoto(id);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List?>(
    future: photo,
    builder: (context, snapshot) {
      final bytes =
          snapshot.connectionState == ConnectionState.done &&
              session == widget.client.sessionRevision
          ? snapshot.data
          : null;
      return widget.builder(context, bytes == null ? null : MemoryImage(bytes));
    },
  );
}
