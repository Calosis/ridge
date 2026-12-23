import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../api/amathuba/amathuba_client.dart';
import '../../../api/amathuba/course_tools_api.dart';
import '../../../theme/ridge_theme.dart';
import '../../../ui/ridge_components.dart';

IconData? _icon(AmathubaDiscussionPost post) =>
    post.deleted ||
        post.author == 'Anonymous' ||
        RidgeAvatar.initials(post.author).isEmpty
    ? PhosphorIconsRegular.user
    : null;

/// The same person has the same pigment everywhere. A deleted post has nobody.
RidgePaint _pigment(BuildContext context, AmathubaDiscussionPost post) {
  final c = context.rc;
  return post.deleted
      ? RidgePaint(solid: c.ink3, tone: c.ink3, wash: c.sunk)
      : c.paint(RidgeColors.hueFor(post.authorId ?? post.author));
}

/// Who wrote a post and when. Their Amathuba picture takes the place of the
/// initials if there is one.
class DiscussionByline extends StatelessWidget implements PreferredSizeWidget {
  const DiscussionByline({
    super.key,
    required this.post,
    required this.client,
    required this.detail,
    this.onPaint = false,
  });

  final AmathubaDiscussionPost post;
  final AmathubaClient client;
  final String detail;

  /// In a painted header, rather than in the writer's own pigment on paper.
  final bool onPaint;

  @override
  Size get preferredSize => const Size.fromHeight(74);

  @override
  Widget build(BuildContext context) => _AuthorPhoto(
    authorId: post.authorId,
    client: client,
    builder: (context, photo) => RidgeByline(
      name: post.deleted ? 'Deleted post' : post.author,
      detail: detail,
      icon: _icon(post),
      photo: photo,
      paint: onPaint ? null : _pigment(context, post),
    ),
  );
}

/// The writer alone, for a row that is about something else.
class DiscussionAvatar extends StatelessWidget {
  const DiscussionAvatar({super.key, required this.post, required this.client});

  static const size = 38.0;

  final AmathubaDiscussionPost post;
  final AmathubaClient client;

  @override
  Widget build(BuildContext context) => _AuthorPhoto(
    authorId: post.authorId,
    client: client,
    builder: (context, photo) => RidgeAvatar(
      post.author,
      size: size,
      icon: _icon(post),
      photo: photo,
      paint: _pigment(context, post),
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
