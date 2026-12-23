import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/mail/outlook_client.dart';
import '../../api/portal/student_portal.dart';
import '../../core/campus_clock.dart';
import '../../data/mail/mail_actions.dart';
import '../../data/mail/mail_writing.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/campus_landscape.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';
import '../../ui/ridge_select.dart';
import '../student/student_login_page.dart';
import 'compose/mail_compose.dart';
import 'mail_date.dart';
import 'mail_deeds.dart';
import 'mail_detail_page.dart';
import 'mail_folders.dart';
import 'mail_glance.dart';
import 'mail_list.dart';
import 'mail_open_route.dart';
import 'mail_reader.dart';
import 'mail_search.dart';
import 'mail_selection.dart';
import 'mail_swipe.dart';
import 'mail_widgets.dart';
import 'outlook_web_page.dart';

export 'mail_date.dart';
export 'mail_detail_page.dart';

/// One list the student can look at.
typedef _View = ({String folder, MailFilter filter, String query});

class OutlookPage extends StatefulWidget {
  const OutlookPage({super.key, required this.portal, this.client});

  final StudentPortal portal;
  final OutlookClient? client;

  @override
  State<OutlookPage> createState() => _OutlookPageState();
}

class _OutlookPageState extends State<OutlookPage>
    with SingleTickerProviderStateMixin {
  static const _gives = [
    RidgeBenefit(
      PhosphorIconsDuotone.envelopeOpen,
      'Read and search all your mail',
      RidgeHue.atlantic,
    ),
    RidgeBenefit(
      PhosphorIconsDuotone.paperclip,
      'Open the files people send you',
      RidgeHue.kelp,
    ),
    RidgeBenefit(
      PhosphorIconsDuotone.houseSimple,
      'See on Home how much is unread',
      RidgeHue.fynbos,
    ),
  ];

  late final AnimationController inboxReveal;
  late final inboxOpacity = inboxReveal.drive(
    CurveTween(curve: Curves.easeOutCubic),
  );
  late final OutlookClient client;
  late final MailActions actions;
  late int generation;
  final search = TextEditingController();
  final searchFocus = FocusNode();
  final scroll = ScrollController();
  final folders = ValueNotifier(const MailFolders());

  /// Lists already loaded in this session, so that going back to one is
  /// instant. Each is still checked again when it is shown.
  final kept = <_View, MailPage>{};

  List<MailMessage> messages = [];
  String? next;
  String folder = inboxFolder;
  MailFilter filter = MailFilter.all;
  String query = '';

  String? error;
  String? moreError;
  bool needsConnection = false;

  /// Still finding out whether there is a UCT session.
  bool starting = true;
  bool loading = true;
  bool more = false;

  /// The student asked for this refresh, so it says that it is happening.
  bool refreshing = false;

  /// [messages] are the ones Ridge already had that match, not yet the whole
  /// answer from Outlook.
  bool partial = false;
  bool searching = false;
  int request = 0;
  int folderRequest = 0;

  /// The two halves of an unread count that can be trusted: a loaded inbox and
  /// a folder list that came back since. See [MailGlance].
  List<MailMessage>? inboxMessages;
  ({MailFolder? inbox})? freshInbox;

  /// The messages being chosen, or null when none are.
  Set<String>? chosen;

  /// Where the student was before searching all mail.
  String? searchedFrom;

  /// Inside the list, where the pane next to it can be found.
  final listKey = GlobalKey();

  /// The open message, in the pane beside the list or on a page over it.
  MailReader? reader;

  /// Changes when the pane must start again with nothing in it.
  int panes = 0;

  _View get view => (folder: folder, filter: filter, query: query);

  /// What is in the search field but has not been searched for yet.
  String get typed => search.text.trim();

  bool get narrowing => searching && typed.isNotEmpty && typed != query;

  @override
  void initState() {
    super.initState();
    inboxReveal = AnimationController(vsync: this, value: 1);
    client = widget.client ?? OutlookClient(portal: widget.portal);
    generation = widget.portal.generation;
    final portal = widget.portal;
    actions = MailActions(
      client,
      sync: sync,
      onInboxUnread: (by) =>
          MailGlance.writer(portal).changed(by, generation: portal.generation),
    )..addListener(actionsChanged);
    client.access.addListener(accessChanged);
    portal.addListener(sessionChanged);
    scroll.addListener(onScroll);
    start();
  }

  void onScroll() {
    if (scroll.positions.length == 1 &&
        scroll.position.extentAfter < 480 &&
        next != null &&
        !loading &&
        !more &&
        !narrowing &&
        error == null &&
        moreError == null) {
      load(append: true);
    }
  }

  void accessChanged() {
    if (mounted) setState(() {});
  }

  /// Something was changed, or put back.
  void actionsChanged() {
    if (!mounted) return;
    setState(
      () => folders.value = folders.value.copyWith(all: actions.folders),
    );
  }

  /// Not known yet whether there is a session. Once UCT has been asked and did
  /// not answer, the page says that instead.
  bool get waiting =>
      !widget.portal.authenticated &&
      !widget.portal.offline &&
      (starting || widget.portal.session == StudentSession.unconfirmed);

  void sessionChanged() {
    if (generation == widget.portal.generation) {
      // UCT did not answer, or has said that the session is over.
      if (mounted) setState(() {});
      return;
    }

    generation = widget.portal.generation;
    request++;
    folderRequest++;
    if (mounted) {
      setState(() {
        messages = [];
        kept.clear();
        chosen = null;
        searchedFrom = null;
        next = null;
        loading = false;
        more = false;
        refreshing = false;
        partial = false;
        error = null;
        moreError = null;
        needsConnection = false;
        inboxMessages = null;
        freshInbox = null;
        search.clear();
        searching = false;
        query = '';
        folder = inboxFolder;
        filter = MailFilter.all;
        folders.value = const MailFolders();
        // Beside the list it goes with the list. A page over the list stays,
        // empty, to say what happened and offer the way back.
        if (context.window.splits) {
          dropReader();
          panes++;
        }
      });
      // Signed in, or UCT has answered after all.
      if (widget.portal.authenticated && !starting) load();
    }
  }

  /// Asks UCT again who is signed in. Mail follows by itself once it answers.
  Future<void> reconnect() async {
    setState(() => refreshing = true);
    try {
      await widget.portal.restore();
    } catch (_) {
      /* The page still says that there is no connection. */
    }
    if (mounted && !widget.portal.authenticated) {
      setState(() => refreshing = false);
    }
  }

  void dropReader() {
    reader?.dispose();
    reader = null;
  }

  Future<void> start() async {
    try {
      if (!widget.portal.authenticated) await widget.portal.restore();
    } catch (_) {
      /* Sign-in stays available. */
    }
    if (!mounted) return;
    starting = false;
    if (widget.portal.authenticated) {
      await load();
    } else {
      setState(() => loading = false);
    }
  }

  Future<void> loadFolders() async {
    final gen = generation, serial = ++folderRequest;
    bool current() => mounted && gen == generation && serial == folderRequest;
    try {
      final result = await actions.loadFolders();
      if (!current()) return;
      setState(
        () => folders.value = folders.value.copyWith(
          all: result,
          error: () => null,
        ),
      );
      // A change on its way is counted when Outlook accepts it. Counting it
      // here as well would count it twice.
      await actions.idle;
      if (!current()) return;
      freshInbox = (inbox: folders.value.inbox);
      shareUnread(gen);
    } catch (_) {
      if (!current()) return;
      setState(
        () => folders.value = folders.value.copyWith(
          error: () => 'Your folders didn’t load. You can still read this one.',
        ),
      );
    }
  }

  Future<void> loadIdentity() async {
    final gen = generation;
    try {
      final identity = await client.identity();
      if (mounted && gen == generation) {
        setState(
          () =>
              folders.value = folders.value.copyWith(address: identity.address),
        );
      }
    } catch (_) {
      /* The mailbox address is optional. */
    }
  }

  void shareUnread(int gen) {
    final fresh = freshInbox, loaded = inboxMessages;
    if (fresh == null || loaded == null) return;

    freshInbox = null;
    MailGlance.writer(widget.portal)
        .inboxLoaded(generation: gen, inbox: fresh.inbox, messages: loaded);
  }

  /// [asked] when the student is waiting for something newer. Only then is a
  /// failure worth a word while there is mail to read.
  Future<void> load({bool append = false, bool asked = false}) async {
    if (append && (more || loading || next == null)) return;

    final serial = ++request, gen = generation, shown = view;
    setState(() {
      moreError = null;
      more = append;
      if (!append) {
        error = null;
        needsConnection = false;
        loading = true;
        freshInbox = null;
      }
    });
    if (!append) {
      loadFolders();
      if (folders.value.address.isEmpty) loadIdentity();
    }
    try {
      final result = await client.messages(
        folder: folder == allMail ? null : folder,
        search: query,
        nextLink: append ? next : null,
        filter: filter,
      );
      if (!mounted || serial != request || gen != generation) return;
      if (!append && messages.isEmpty && result.messages.isNotEmpty) {
        inboxReveal.duration = context.reduceMotion
            ? RidgeMotion.quick
            : RidgeMotion.standard;
        inboxReveal.forward(from: 0);
      }
      setState(() {
        actions.settle(result.messages);
        for (final fresh in result.messages) {
          sync(fresh.id, read: fresh.isRead, flagged: fresh.isFlagged);
        }
        final known = {for (final m in messages) m.id};
        messages = append
            ? [
                ...messages,
                ...result.messages.where((m) => !known.contains(m.id)),
              ]
            : result.messages;
        next = result.nextLink;
        partial = false;
        kept[shown] = MailPage(messages, next);
      });
      if (!append && shown.folder == inboxFolder) {
        inboxMessages = result.messages;
        shareUnread(gen);
      }
    } catch (e) {
      if (mounted && serial == request && gen == generation) {
        final message = troubleWords(e, who: 'Outlook');
        setState(() {
          if (append) {
            moreError = message;
          } else {
            error = message;
          }
          needsConnection = e is MailConnectionRequired;
        });
        if (asked && !needsConnection && !partial && visible.isNotEmpty) {
          showRidgeTrouble(context, e, who: 'Outlook', onRetry: refresh);
        }
      }
    } finally {
      if (mounted && serial == request && gen == generation) {
        setState(() {
          loading = false;
          more = false;
          refreshing = false;
        });
      }
    }
  }

  Future<void> refresh() {
    setState(() => refreshing = true);
    return load(asked: true);
  }

  /// Shows another list. What Ridge already has of it appears at once.
  void show({String? folder, MailFilter? filter, String? query}) {
    setState(() {
      chosen = null;
      this.folder = folder ?? this.folder;
      this.filter = filter ?? this.filter;
      this.query = query ?? this.query;
      final page = kept[view];
      partial = page == null;
      messages =
          page?.messages ??
          kept[(folder: this.folder, filter: MailFilter.all, query: this.query)]
              ?.messages ??
          [];
      next = page?.nextLink;
    });
    if (scroll.positions.length == 1 && scroll.offset > 0) scroll.jumpTo(0);
    load();
  }

  Future<void> connect() async {
    if (!widget.portal.authenticated) {
      await ridgePush<bool>(context, StudentLoginPage(portal: widget.portal));
      return;
    }
    await ridgePush<bool>(
      context,
      OutlookWebPage(portal: widget.portal, connection: client),
    );
    if (mounted && widget.portal.authenticated) load();
  }

  /// Every copy of a message agrees on whether it is read and flagged.
  void sync(String id, {bool? read, bool? flagged}) {
    for (final message in [
      ...messages,
      for (final page in kept.values) ...page.messages,
      ?reader?.row,
    ]) {
      if (message.id != id) continue;
      message
        ..isRead = read ?? message.isRead
        ..isFlagged = flagged ?? message.isFlagged;
    }
    if (reader?.row.id == id) reader!.sync(read: read, flagged: flagged);
  }

  MailFolderKind get kind => folders.value.kind(folder);

  /// Whether a row names who the message is for.
  bool isOutgoing(MailMessage message) =>
      kind == MailFolderKind.sent ||
      kind == MailFolderKind.drafts ||
      message.isDraft ||
      folder == allMail &&
          folders.value.address.isNotEmpty &&
          message.senderAddress.toLowerCase() ==
              folders.value.address.toLowerCase();

  List<MailDeed> deeds(
    Iterable<MailMessage> messages, {
    MailFolderKind? kind,
  }) =>
      mailDeeds(messages, access: client.access.value, kind: kind ?? this.kind);

  /// [context] is inside the list, where the pane next to it can be found.
  Future<void> open(
    BuildContext context,
    MailMessage message,
    Offset from,
  ) async {
    if (message.isDraft) return write(MailIntent.draft(message));
    if (reader?.row.id == message.id) return;

    final gen = generation, place = folder, kind = this.kind;
    final outgoing = isOutgoing(message);
    setState(() {
      dropReader();
      reader = MailReader(
        client: client,
        row: message,
        outgoing: outgoing,
        onLoaded: (loaded) {
          if (!mounted || gen != generation) return;
          final fresh = loaded.isRead && !message.isRead;
          actions.settle([loaded]);
          setState(
            () => sync(
              message.id,
              read: loaded.isRead,
              flagged: loaded.isFlagged,
            ),
          );
          if (fresh) loadFolders();
        },
        onRead: () => actions.setRead([message], true, from: place).done,
        deedsFor: () => deeds([message], kind: kind),
        onDeed: (deed) => act(deed, [message], from: place),
        onWrite: (kind, loaded) => write(switch (kind) {
          MailReplyKind.reply => MailIntent.reply(loaded),
          MailReplyKind.replyAll => MailIntent.replyAll(loaded),
          MailReplyKind.forward => MailIntent.forward(loaded),
        }),
        onWeb: (url) => web(url: url),
        hasOthers:
            message.conversationId.isNotEmpty &&
            messages.any(
              (other) =>
                  other.id != message.id &&
                  other.conversationId == message.conversationId,
            ),
      );
    });
    final opened = reader!;
    await RidgeListDetail.open(
      context,
      MailDetailPage(reader: opened),
      id: message.id,
      route: context.reduceMotion
          ? null
          : (builder) => MailRoute(
              builder: builder,
              center: from,
              pigment: mailPersonPaint(
                context,
                mailPerson(message, outgoing: outgoing),
              ).solid,
            ),
    );
    if (mounted && reader == opened) setState(dropReader);
  }

  /// Does [deed] to [messages], which were listed in the folder [from].
  Future<void> act(
    MailDeed deed,
    List<MailMessage> messages, {
    required String from,
  }) async {
    final gen = generation;
    if (messages.isEmpty) return;

    MailFolder? to;
    if (deed == MailDeed.move) {
      to = await showMailMove(
        context,
        count: messages.length,
        from: from,
        load: moveTargets,
      );
      if (to == null || !mounted || gen != generation) return;
    }
    final change = switch (deed) {
      MailDeed.read => actions.setRead(messages, true, from: from),
      MailDeed.unread => actions.setRead(messages, false, from: from),
      MailDeed.flag => actions.setFlagged(messages, true, from: from),
      MailDeed.unflag => actions.setFlagged(messages, false, from: from),
      MailDeed.archive => actions.archive(messages, from: from),
      MailDeed.delete => actions.delete(messages, from: from),
      MailDeed.inbox => actions.move(
        messages,
        const MailFolder(id: inboxFolder, name: 'Inbox'),
        from: from,
      ),
      MailDeed.move => actions.move(messages, to!, from: from),
    };
    setState(() => chosen = null);
    // What left the folder is not read on. Unread again means "later".
    final open = reader?.row.id;
    final inside = listKey.currentContext;
    if (open != null &&
        inside != null &&
        inside.mounted &&
        change.count > 0 &&
        (deed.moves || deed == MailDeed.unread) &&
        messages.any((message) => message.id == open)) {
      RidgeListDetail.close(inside, id: open);
    }
    follow(change, icon: deed.icon);
  }

  Future<List<MailFolder>> moveTargets() async {
    final kinds = {for (final f in actions.folders) f.id: f.kind};
    return [
      for (final folder in await client.folderTree())
        folder.copyWith(kind: kinds[folder.id]),
    ];
  }

  /// Says what was done and offers to take it back. Says so too when Outlook
  /// refuses, by when the messages are already back as they were.
  void follow(MailChange change, {IconData? icon, bool quiet = false}) {
    final gen = generation;
    bool current() => mounted && gen == generation;
    if (!quiet && change.count > 0) {
      showRidgeToast(
        context,
        change.label,
        icon: icon,
        action: 'Undo',
        onAction: () {
          if (current()) follow(change.undo(), quiet: true);
        },
      );
    }
    change.done.then((outcome) {
      if (!mounted || !current()) return;
      if (outcome.ok || outcome.message.isEmpty) return;
      final retry = outcome.unsure ? null : outcome.retry;
      showRidgeToast(
        context,
        outcome.message,
        icon: PhosphorIconsFill.warningCircle,
        action: outcome.notAllowed
            ? 'Open in Outlook'
            : retry != null
            ? 'Try again'
            : 'Refresh',
        onAction: () {
          if (!current()) return;
          if (outcome.notAllowed) {
            web();
          } else if (retry != null) {
            follow(retry(), quiet: true);
          } else {
            refresh();
          }
        },
      );
    });
  }

  /// Starts choosing with [message], or adds or removes it. Taking the last
  /// one away ends it.
  void pick(MailMessage message) => setState(() {
    final next = {...?chosen};
    if (!next.remove(message.id)) next.add(message.id);
    chosen = next.isEmpty ? null : next;
  });

  void stopChoosing() => setState(() => chosen = null);

  /// Always over the whole window: Outlook needs the room to write in.
  void web({String? url}) =>
      ridgePush<void>(context, OutlookWebPage(portal: widget.portal, url: url));

  /// Writes in Ridge where the mailbox allows it, and in Outlook web where it
  /// does not.
  Future<void> write(MailIntent intent) async {
    final gen = generation;
    final result = await openMailCompose(
      context,
      client: client,
      intent: intent,
      onWeb: (url) => web(url: url),
      loaded: {
        for (final m in [
          ...messages,
          for (final page in kept.values) ...page.messages,
        ])
          m.id: m,
      }.values.toList(),
      me: folders.value.address,
    );
    if (result != null && mounted && gen == generation) load();
  }

  void openSearch() {
    setState(() => searching = true);
    searchFocus.requestFocus();
  }

  void closeSearch() {
    searchFocus.unfocus();
    search.clear();
    setState(() => searching = false);
    final back = searchedFrom;
    searchedFrom = null;
    if (query.isNotEmpty || back != null) show(query: '', folder: back);
  }

  void searchChanged(String value) {
    if (value.trim().isEmpty && query.isNotEmpty) {
      show(query: '');
    } else {
      setState(() {});
    }
  }

  void submitSearch() {
    searchFocus.unfocus();
    if (typed != query) show(query: typed);
  }

  Future<void> chooseFolder() async {
    final selected = await showMailFolders(
      context,
      folders: folders,
      selected: folder,
      onRetry: loadFolders,
    );
    if (!mounted || selected == null || selected == folder) return;

    show(folder: selected);
  }

  List<MailMessage> get visible {
    final words = narrowing
        ? typed.toLowerCase().split(RegExp(r'\s+'))
        : const <String>[];
    return [
      for (final m in messages)
        // The open message keeps its row until it is closed.
        if (actions.shows(m, folder) &&
            (filter.matches(m) || m.id == reader?.row.id) &&
            words.every(
              '${m.sender} ${m.senderAddress} ${m.subject} ${m.preview}'
                  .toLowerCase()
                  .contains,
            ))
          m,
    ];
  }

  @override
  void dispose() {
    request++;
    widget.portal.removeListener(sessionChanged);
    client.access.removeListener(accessChanged);
    // What was asked for still reaches Outlook after leaving Mail.
    if (widget.client == null) actions.idle.whenComplete(client.close);
    actions.dispose();
    search.dispose();
    searchFocus.dispose();
    scroll.dispose();
    folders.dispose();
    reader?.dispose();
    inboxReveal.dispose();
    super.dispose();
  }

  Widget box(
    BuildContext context,
    Widget child, {
    double top = 0,
    double bottom = 0,
  }) => SliverPadding(
    padding: ridgeGutters(context).copyWith(top: top, bottom: bottom),
    sliver: SliverToBoxAdapter(child: child),
  );

  Widget empty({
    required String title,
    required String message,
    Widget? action,
  }) => SliverToBoxAdapter(
    child: RidgeEntrance(
      replay: (view, title),
      child: RidgeEmpty(title: title, message: message, action: action),
    ),
  );

  Widget webLink() => RidgeButton(
    label: 'Open in Outlook',
    variant: RidgeButtonStyle.quiet,
    small: true,
    onPressed: web,
  );

  Widget row(BuildContext context, MailMessage message) {
    final can = deeds([message]);
    final c = context.rc;
    MailSwipeAction? swipe(List<MailDeed> wanted) {
      final deed = wanted.where(can.contains).firstOrNull;
      if (deed == null) return null;
      return MailSwipeAction(
        label: deed.short,
        icon: deed.icon,
        paint: switch (deed) {
          MailDeed.flag || MailDeed.unflag => c.paint(RidgeHue.disa),
          MailDeed.archive || MailDeed.inbox => c.paint(RidgeHue.fynbos),
          MailDeed.delete => c.paint(RidgeHue.protea),
          _ => c.paint(RidgeHue.atlantic),
        },
        onTrigger: () => act(deed, [message], from: folder),
      );
    }

    final flag = can
        .where((d) => d == MailDeed.flag || d == MailDeed.unflag)
        .firstOrNull;
    return RidgeMailRow(
      key: ValueKey(message.id),
      message: message,
      when: mailRowTime(
        message.received ?? message.sent,
        ClockScope.now(context),
      ),
      selected: RidgeListDetail.selected(context) == message.id,
      outgoing: isOutgoing(message),
      picked: chosen?.contains(message.id),
      onPick: can.isEmpty ? null : () => pick(message),
      onOpen: (from) => open(context, message, from),
      right: swipe(const [MailDeed.read, MailDeed.unread]),
      left: swipe(
        folder == allMail || kind == MailFolderKind.sent
            ? const [MailDeed.flag, MailDeed.unflag]
            : const [
                MailDeed.archive,
                MailDeed.inbox,
                MailDeed.delete,
                MailDeed.flag,
                MailDeed.unflag,
              ],
      ),
      onFlag: flag == null ? null : () => act(flag, [message], from: folder),
    );
  }

  /// The list, or the honest reason there is none.
  Widget content(BuildContext context, List<MailMessage> visible) {
    final place = folders.value.label(folder);
    if (visible.isNotEmpty) {
      return SliverFadeTransition(
        opacity: inboxOpacity,
        sliver: MailList(
          messages: visible,
          now: ClockScope.now(context),
          builder: row,
        ),
      );
    }
    if (loading) return const SliverToBoxAdapter(child: MailSkeleton());
    if (narrowing) return const SliverToBoxAdapter();
    if (error case final message?) {
      return needsConnection
          ? box(
              context,
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  RidgeSignIn(
                    account: RidgeAccount.outlook,
                    signedIn: true,
                    scene: DeskScene.mail,
                    gives: _gives,
                    title: 'One more step for your mail',
                    message: 'Allow Ridge to open your UCT mailbox.',
                    onSignIn: connect,
                  ),
                  webLink(),
                ],
              ),
              top: RidgeSpace.l,
            )
          : empty(
              title: '$place didn’t load',
              message: message,
              action: Column(
                children: [
                  RidgeButton(label: 'Try again', onPressed: load),
                  const SizedBox(height: RidgeSpace.s),
                  webLink(),
                ],
              ),
            );
    }
    // Another page is waiting, so "none" would be a guess.
    if (next != null) {
      return empty(
        title: 'Nothing in the newest mail',
        message: 'Load more to check older mail.',
        action: more
            ? const RidgeLoader()
            : RidgeButton(
                label: 'Load more',
                variant: RidgeButtonStyle.tonal,
                onPressed: () => load(append: true),
              ),
      );
    }
    if (query.isNotEmpty) {
      return empty(
        title: 'No mail matches “$query”',
        message: switch (filter) {
          MailFilter.all => 'Try a sender, a subject or fewer words.',
          MailFilter.unread => 'Only unread mail in $place was searched.',
          MailFilter.flagged => 'Only flagged mail in $place was searched.',
          MailFilter.attachments =>
            'Only mail with files in $place was searched.',
        },
        action: filter != MailFilter.all
            ? RidgeButton(
                label: 'Search all of $place',
                variant: RidgeButtonStyle.tonal,
                onPressed: () => show(filter: MailFilter.all),
              )
            : folder != allMail
            ? RidgeButton(
                label: 'Search all mail',
                variant: RidgeButtonStyle.tonal,
                onPressed: () {
                  searchedFrom ??= folder;
                  show(folder: allMail);
                },
              )
            : null,
      );
    }
    return switch (filter) {
      MailFilter.unread => empty(
        title: 'Nothing unread',
        message: 'You have read everything in $place.',
      ),
      MailFilter.flagged => empty(
        title: 'No flagged mail',
        message: 'Tap the flag on a message to find it here later.',
      ),
      MailFilter.attachments => empty(
        title: 'No mail with files',
        message: 'Messages with a file show up here.',
      ),
      MailFilter.all => empty(
        title: 'Nothing in $place',
        message: switch (kind) {
          MailFolderKind.drafts =>
            'Messages you haven’t sent yet are kept here.',
          MailFolderKind.sent => 'Messages you send show up here.',
          MailFolderKind.archive =>
            'Archive a message to keep it out of your inbox.',
          MailFolderKind.deleted => 'Messages you delete are kept here first.',
          MailFolderKind.inbox =>
            'New messages show up here. Pull down to check again.',
          _ => 'Messages in this folder show up here.',
        },
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    // Without mail there is nothing to open beside it.
    final alone =
        reader == null &&
        (!widget.portal.authenticated && !waiting ||
            needsConnection && messages.isEmpty);
    final list = Builder(key: listKey, builder: inbox);
    return PopScope(
      canPop: !searching && chosen == null,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          // Undo needs this page.
          ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
        } else if (reader == null) {
          // One step at a time: an open message closes first, then choosing
          // ends, then the search does.
          chosen != null ? stopChoosing() : closeSearch();
        }
      },
      child: alone
          ? list
          : RidgeListDetail(
              // Nothing from one account stays open beside the next.
              key: ValueKey(panes),
              list: list,
              placeholder: const _NothingOpen(),
            ),
    );
  }

  /// Everything about the list. [context] is its pane, not the window.
  Widget inbox(BuildContext context) {
    final signedIn = widget.portal.authenticated;
    final offline = widget.portal.offline;
    final place = folders.value.label(folder);
    final visible = this.visible;
    final unread = query.isEmpty ? folders.value.byId(folder)?.unread ?? 0 : 0;
    final choosing = chosen != null;
    // Nothing to filter or search until Outlook is connected.
    final connected = signedIn && !(needsConnection && messages.isEmpty);
    final picked = [
      for (final message in visible)
        if (chosen?.contains(message.id) ?? false) message,
    ];
    return Stack(
      children: [
        RidgePage(
          // Choosing changes the title, not where the list has scrolled to.
          scrollKey: 'mail',
          title: choosing
              ? picked.isEmpty
                    ? 'Select messages'
                    : '${picked.length} selected'
              : connected || waiting
              ? place
              : 'Mail',
          close: choosing,
          subtitle: context.window.short
              ? null
              // The same height, so the list stays where it is.
              : choosing
              ? 'Tap messages to add or remove them'
              // The sign-in below says it already.
              : !waiting && !offline && !signedIn
              ? null
              : folders.value.address.isEmpty
              ? 'Your UCT mail'
              : folders.value.address,
          onTitleTap: connected && !choosing ? chooseFolder : null,
          titleTapLabel: '$place, change folder',
          controller: scroll,
          // Leaves Mail, also when a message is open beside the list.
          onBack: choosing
              ? stopChoosing
              : searching
              ? closeSearch
              : () => Navigator.pop(context),
          bottomBar: MailBottomBar(
            child: !choosing
                ? null
                : MailSelectionBar(
                    actions: [
                      for (final deed in deeds(picked))
                        (
                          icon: deed.icon,
                          label: deed.short,
                          onTap: picked.isEmpty
                              ? null
                              : () => act(deed, picked, from: folder),
                        ),
                    ],
                  ),
          ),
          onRefresh: signedIn
              ? () => load(asked: true)
              : offline
              ? reconnect
              : null,
          refreshing: refreshing,
          refreshLabel: offline ? 'Trying to reach UCT' : 'Checking for mail',
          pinned: connected || waiting
              ? RidgeChipBar<MailFilter>(
                  value: filter,
                  values: const {
                    MailFilter.all: 'All',
                    MailFilter.unread: 'Unread',
                    MailFilter.flagged: 'Flagged',
                    MailFilter.attachments: 'With files',
                  },
                  counts: {if (unread > 0) MailFilter.unread: unread},
                  onChanged: (value) {
                    if (signedIn && value != filter) show(filter: value);
                  },
                )
              : null,
          actions: [
            if (choosing)
              RidgeRoundButton(
                icon: PhosphorIconsRegular.checks,
                label: 'Select all shown',
                onTap: () => setState(
                  () => chosen = {for (final message in visible) message.id},
                ),
              )
            else if (signedIn)
              for (final action in [
                if (connected) ...[
                  RidgeRoundButton(
                    icon: PhosphorIconsRegular.magnifyingGlass,
                    label: 'Search mail',
                    onTap: openSearch,
                  ),
                  RidgeRoundButton(
                    icon: PhosphorIconsRegular.notePencil,
                    label: 'Compose',
                    onTap: () => write(const MailIntent.write()),
                  ),
                ],
                RidgeActionMenu<VoidCallback>(
                  label: 'Mail options',
                  onSelected: (run) => run(),
                  options: [
                    if (visible.isNotEmpty && deeds(const []).isNotEmpty)
                      RidgeOption(
                        () => setState(() => chosen = {}),
                        'Select messages',
                        icon: PhosphorIconsRegular.checkCircle,
                      ),
                    RidgeOption(
                      refresh,
                      'Refresh mail',
                      icon: PhosphorIconsRegular.arrowClockwise,
                    ),
                    RidgeOption(
                      web,
                      'Open in Outlook',
                      icon: PhosphorIconsRegular.globe,
                    ),
                    RidgeOption(
                      () => showMailAccess(context, client),
                      'What Ridge can do here',
                      icon: PhosphorIconsRegular.info,
                    ),
                  ],
                ),
              ])
                // The search field covers these.
                ExcludeFocus(
                  excluding: searching,
                  child: ExcludeSemantics(excluding: searching, child: action),
                ),
          ],
          slivers: [
            if (waiting)
              const SliverToBoxAdapter(child: MailSkeleton())
            else if (offline)
              box(
                context,
                RidgeOfflineNote(
                  waiting: 'Your mail',
                  onRetry: refreshing ? null : reconnect,
                ),
                top: RidgeSpace.l,
              )
            else if (!signedIn)
              box(
                context,
                RidgeSignIn(
                  title: 'Your UCT mail',
                  scene: DeskScene.mail,
                  gives: _gives,
                  message: widget.portal.session == StudentSession.ended
                      ? 'Sign in again to see your mail.'
                      : null,
                  ended: widget.portal.session == StudentSession.ended,
                  onSignIn: connect,
                ),
                top: RidgeSpace.l,
              )
            else ...[
              if (narrowing)
                box(
                  context,
                  _SearchEverywhere(
                    label: 'Search all of $place for “$typed”',
                    onTap: submitSearch,
                  ),
                  top: RidgeSpace.s,
                ),
              // What Ridge had already may not be everything that belongs here.
              if (error != null &&
                  visible.isNotEmpty &&
                  (partial || needsConnection))
                box(
                  context,
                  RidgeNote(
                    error!,
                    title: partial ? 'There may be more' : null,
                    action: needsConnection
                        ? 'Sign in to Outlook'
                        : 'Try again',
                    onAction: needsConnection ? connect : load,
                  ),
                  top: RidgeSpace.s,
                  bottom: RidgeSpace.s,
                ),
              content(context, visible),
              if (visible.isNotEmpty && !narrowing) ...[
                if (more || loading && partial)
                  box(
                    context,
                    Semantics(
                      label: 'Loading more mail',
                      child: const Center(child: RidgeLoader()),
                    ),
                    top: RidgeSpace.xl,
                    bottom: RidgeSpace.l,
                  )
                else if (moreError case final message?)
                  box(
                    context,
                    RidgeNote(
                      message,
                      title: 'Older mail didn’t load',
                      action: needsConnection
                          ? 'Sign in to Outlook'
                          : 'Try again',
                      onAction: needsConnection
                          ? connect
                          : () => load(append: true),
                    ),
                    top: RidgeSpace.l,
                  )
                else if (next != null && !loading)
                  box(
                    context,
                    Center(
                      child: RidgeButton(
                        label: 'Load more',
                        variant: RidgeButtonStyle.quiet,
                        onPressed: () => load(append: true),
                      ),
                    ),
                    top: RidgeSpace.s,
                  ),
              ],
            ],
            if (!choosing) const MailBottomRoom(),
          ],
        ),
        MailSearchBar(
          open: searching && !choosing,
          hint: 'Search ${place == 'All mail' ? 'all mail' : place}',
          controller: search,
          focusNode: searchFocus,
          onChanged: searchChanged,
          onSubmitted: (_) => submitSearch(),
          onClose: closeSearch,
        ),
      ],
    );
  }
}

/// The empty side of a tablet.
class _NothingOpen extends StatelessWidget {
  const _NothingOpen();

  @override
  Widget build(BuildContext context) => const Scaffold(
    body: Center(
      child: SingleChildScrollView(
        child: RidgeEmpty(
          title: 'Choose a message',
          message: 'It opens here, beside your mail.',
        ),
      ),
    ),
  );
}

/// While typing, the list narrows to what is loaded. This asks Outlook for the
/// rest.
class _SearchEverywhere extends StatelessWidget {
  const _SearchEverywhere({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => RidgeGroup(
    children: [
      RidgeRow(
        icon: PhosphorIconsRegular.magnifyingGlass,
        color: context.rc.link,
        title: label,
        onTap: onTap,
      ),
    ],
  );
}
