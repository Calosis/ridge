import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../api/amathuba/amathuba_client.dart';
import '../../../api/amathuba/course_tools_api.dart';
import 'discussion_thread.dart';

/// The threads of a topic, or with [thread] the posts inside one, together
/// with what the student is writing there.
///
/// The topic keeps one for every thread that was opened, so a half-written
/// reply is still there after a look at another thread.
class DiscussionFeed extends ChangeNotifier {
  DiscussionFeed({
    required this.orgUnitId,
    required this.forum,
    required this.topic,
    required this.client,
    this.thread,
  }) {
    subject.addListener(_typed);
    message.addListener(_typed);
  }

  final OrgUnit orgUnitId;
  final AmathubaDiscussion forum;
  final AmathubaDiscussion topic;
  final AmathubaDiscussionPost? thread;
  final AmathubaClient client;

  final items = <String, AmathubaDiscussionPost>{};

  /// Posts sent from here. One that waits for approval may be missing from
  /// Amathuba's list, but the student still needs to see it.
  final sent = <String, AmathubaDiscussionPost>{};

  bool busy = false;
  bool hasMore = true;
  Object? error;
  String query = '';
  int _page = 1;

  final subject = TextEditingController();
  final message = TextEditingController();

  /// One reply to answer instead of [thread].
  AmathubaDiscussionPost? target;
  bool writing = false;
  bool sending = false;
  String? sendError;
  String? sendResult;
  String? lastSent;

  bool _drafted = false;
  bool _ready = false;
  bool _disposed = false;

  AmathubaDiscussionPost? get root =>
      thread == null ? null : items[thread!.id] ?? thread;

  /// Newest thread first in a topic, oldest post first in a thread.
  List<AmathubaDiscussionPost> get posts =>
      (thread == null ? {...sent, ...items} : {...items, ...sent}).values
          .toList();

  /// Something is written here and has not been posted.
  bool get drafted => _drafted;
  bool get ready => _ready;

  @override
  void dispose() {
    _disposed = true;
    subject.dispose();
    message.dispose();
    super.dispose();
  }

  void update(VoidCallback change) {
    if (_disposed) return;
    change();
    notifyListeners();
  }

  void _typed() {
    final hasMessage = message.text.trim().isNotEmpty;
    final hasSubject = subject.text.trim().isNotEmpty;
    final drafted = hasMessage || hasSubject;
    final ready = hasMessage && (thread != null || hasSubject);
    final settled = drafted && sendResult != null;
    if (drafted == _drafted && ready == _ready && !settled) return;
    _drafted = drafted;
    _ready = ready;
    if (settled) sendResult = null;
    notifyListeners();
  }

  void discard() {
    subject.clear();
    message.clear();
    update(() => sendError = null);
  }

  /// With [preferCached] the threads the list of topics has just read will do.
  Future<void> load({bool reset = false, bool preferCached = false}) async {
    if (busy || _disposed) return;

    update(() {
      busy = true;
      error = null;
    });
    try {
      final result = await client.discussionPosts(
        orgUnitId,
        forum.id,
        topic.id,
        page: reset ? 1 : _page,
        threadId: thread?.threadId,
        preferCached: preferCached,
      );
      update(() {
        if (reset) {
          items.clear();
          _page = 1;
        }
        final added = result.items
            .where((post) => !items.containsKey(post.id))
            .length;
        for (final post in result.items) {
          items[post.id] = post;
        }
        if (result.hasMore && added == 0) {
          error = const AmathubaException(
            'These posts didn’t load properly. Try again.',
          );
          hasMore = false;
        } else {
          hasMore = result.hasMore;
        }
        _page++;
      });
    } catch (e) {
      update(() => error = e);
    } finally {
      update(() => busy = false);
    }
  }

  Future<void> send() async {
    if (sending || !ready) return;

    final clock = DateTime.now();
    if (!topic.canPost(clock) || !forum.canPost(clock) || topic.group) {
      update(() => sendError = 'Posting is closed here.');
      return;
    }

    final parent = target ?? root;
    update(() {
      sending = true;
      sendError = null;
      sendResult = null;
    });
    try {
      final result = await client.createDiscussionPost(
        orgUnitId,
        forum.id,
        topic.id,
        subject: parent == null ? subject.text : replySubject(parent.subject),
        message: message.text,
        parentId: parent?.id,
      );
      if (_disposed) return;
      subject.clear();
      message.clear();
      update(() {
        sent[result.id] = result;
        lastSent = result.id;
        target = null;
        writing = false;
        query = '';
        sendResult = result.approval
            ? 'Post sent for approval.'
            : 'Your post was sent.';
      });
      // Posting can unlock threads that were hidden until now.
      if (thread == null) unawaited(load(reset: true));
    } catch (e) {
      // Without an answer from Amathuba the post may have arrived after all.
      final refused = e is AmathubaException && (e.statusCode ?? 500) < 500;
      update(
        () => sendError = refused
            ? undoneWords('Not sent', e)
            : '${troubleOf(e).brief('Amathuba')} This may have been sent, so '
                  'look for your post before you send it again.',
      );
    } finally {
      update(() => sending = false);
    }
  }
}
