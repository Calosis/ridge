import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../api/mail/outlook_client.dart';
import '../../api/portal/student_portal.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/campus_landscape.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';
import '../../ui/ridge_select.dart';
import '../student/student_login_page.dart';
import 'mail_date.dart';
import 'mail_detail_page.dart';
import 'mail_widgets.dart';
import 'outlook_web_page.dart';

export 'mail_date.dart';
export 'mail_detail_page.dart';

class OutlookPage extends StatefulWidget {
  const OutlookPage({super.key, required this.portal, this.client});

  final StudentPortal portal;
  final OutlookClient? client;

  @override
  State<OutlookPage> createState() => _OutlookPageState();
}

class _OutlookPageState extends State<OutlookPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController inboxReveal;
  late final inboxOpacity = inboxReveal.drive(
    CurveTween(curve: Curves.easeOutCubic),
  );
  late final OutlookClient client;
  late int generation;
  final search = TextEditingController();
  final searchFocus = FocusNode();
  final scroll = ScrollController();
  Timer? focusTimer;
  List<MailMessage> messages = [];
  List<MailFolder> folders = [];
  final updating = <String>{};
  String folder = 'inbox';
  String query = '';
  String address = '';
  String? next;
  String? error;
  String? folderError;
  MailFilter filter = MailFilter.all;
  bool loading = true;
  bool more = false;
  bool needsConnection = false;
  bool searching = false;
  int request = 0;
  int revision = 0;

  @override
  void initState() {
    super.initState();
    inboxReveal = AnimationController(vsync: this, value: 1);
    client = widget.client ?? OutlookClient(portal: widget.portal);
    generation = widget.portal.generation;
    widget.portal.addListener(sessionChanged);
    scroll.addListener(onScroll);
    start();
  }

  void onScroll() {
    if (scroll.hasClients &&
        scroll.position.extentAfter < 280 &&
        next != null &&
        !loading &&
        !more &&
        error == null) {
      load(append: true);
    }
  }

  void sessionChanged() {
    if (generation == widget.portal.generation) return;

    generation = widget.portal.generation;
    request++;
    if (mounted) {
      setState(() {
        messages = [];
        folders = [];
        next = null;
        address = '';
        loading = false;
        more = false;
        error = null;
        folderError = null;
        updating.clear();
        search.clear();
        query = '';
        folder = 'inbox';
        filter = MailFilter.all;
      });
    }
  }

  Future<void> start() async {
    try {
      if (!widget.portal.authenticated) await widget.portal.restore();
    } catch (_) {
      /* Sign-in stays available. */
    }
    if (!mounted) return;
    if (widget.portal.authenticated) {
      await load();
    } else {
      setState(() => loading = false);
    }
  }

  Future<void> metadata() async {
    final gen = generation;
    Future<void> loadFolders() async {
      try {
        final result = await client.folders();
        if (mounted && gen == generation) {
          setState(() {
            folders = result;
            folderError = null;
          });
        }
      } catch (_) {
        if (mounted && gen == generation) {
          setState(
            () => folderError =
                'Folders didn’t sync. You can still read this inbox.',
          );
        }
      }
    }

    Future<void> loadIdentity() async {
      try {
        final identity = await client.identity();
        if (mounted && gen == generation) {
          setState(() => address = identity.address);
        }
      } catch (_) {
        /* The mailbox address is optional. */
      }
    }

    await Future.wait([loadFolders(), loadIdentity()]);
  }

  Future<void> load({bool append = false, bool clear = false}) async {
    if (append && (more || loading || next == null)) return;

    final serial = ++request, gen = generation;
    setState(() {
      error = null;
      needsConnection = false;
      if (append) {
        more = true;
      } else {
        loading = true;
        if (clear) messages = [];
        next = null;
      }
    });
    if (!append) metadata();
    try {
      final result = await client.messages(
        folder: folder == '*' ? null : folder,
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
        messages = append
            ? [
                ...messages,
                ...result.messages.where(
                  (m) => !messages.any((old) => old.id == m.id),
                ),
              ]
            : result.messages;
        next = result.nextLink;
        if (!append) revision++;
      });
    } catch (e) {
      if (mounted && serial == request && gen == generation) {
        setState(() {
          error = e is PortalException
              ? e.message
              : 'Your inbox didn’t sync. Try again when you’re connected.';
          needsConnection = e is MailConnectionRequired;
        });
      }
    } finally {
      if (mounted && serial == request && gen == generation) {
        setState(() {
          loading = false;
          more = false;
        });
      }
    }
  }

  Future<void> connect() async {
    if (!widget.portal.authenticated) {
      await ridgePush<bool>(context, StudentLoginPage(portal: widget.portal));
    } else {
      await ridgePush<bool>(
        context,
        OutlookWebPage(portal: widget.portal, connection: client),
      );
    }
    if (mounted && widget.portal.authenticated) load(clear: true);
  }

  Future<void> open(MailMessage message) async {
    final gen = generation;
    final read = await ridgePush<bool>(
      context,
      MailDetailPage(client: client, message: message),
    );
    if (mounted && generation == gen && read == true) {
      setState(() => message.isRead = true);
      metadata();
    }
  }

  Future<void> updateMessage(MailMessage message, {bool flag = false}) async {
    if (updating.contains(message.id)) return;

    final gen = generation;
    setState(() => updating.add(message.id));
    try {
      if (flag) {
        await client.setFlagged(message.id, !message.isFlagged);
      } else {
        await client.markRead(message.id);
      }
      if (!mounted || gen != generation) return;
      setState(() {
        if (flag) {
          message.isFlagged = !message.isFlagged;
        } else {
          message.isRead = true;
        }
      });
      if (!flag) {
        metadata();
      }
    } catch (_) {
      if (mounted && gen == generation) {
        setState(
          () => error = flag
              ? 'That flag didn’t save. Please try again.'
              : 'The message couldn’t be marked as read. Please try again.',
        );
      }
    } finally {
      if (mounted && gen == generation) {
        setState(() => updating.remove(message.id));
      }
    }
  }

  void web({bool compose = false}) => ridgePush(
    context,
    OutlookWebPage(
      portal: widget.portal,
      url: compose ? 'https://outlook.office.com/mail/deeplink/compose' : null,
    ),
  );

  void toggleSearch() {
    focusTimer?.cancel();
    setState(() => searching = !searching);
    if (searching) {
      focusTimer = Timer(const Duration(milliseconds: 320), () {
        if (mounted) searchFocus.requestFocus();
      });
    } else {
      searchFocus.unfocus();
      search.clear();
      if (query.isNotEmpty) {
        query = '';
        load(clear: true);
      }
    }
  }

  void submitSearch() {
    searchFocus.unfocus();
    query = search.text.trim();
    load(clear: true);
  }

  String get folderLabel {
    if (folder == 'inbox') return 'Inbox';
    if (folder == '*') return 'All mail';

    return folders.where((f) => f.id == folder).firstOrNull?.name ??
        'Mail folder';
  }

  Future<void> chooseFolder() async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .7,
          ),
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(0, 0, 0, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Your folders', style: RidgeType.display(28)),
                    ),
                  ),
                  for (final f in [
                    const MailFolder(id: 'inbox', name: 'Inbox'),
                    const MailFolder(id: '*', name: 'All mail'),
                    ...folders.where((f) => f.id != 'inbox' && f.id != '*'),
                  ])
                    ListTile(
                      leading: Icon(
                        PhosphorIconsRegular.folder,
                        color: context.rc.atlantic,
                      ),
                      title: Text(f.name),
                      trailing: f.id == folder
                          ? const Icon(PhosphorIconsRegular.check)
                          : f.unread > 0
                          ? Text(
                              '${f.unread}',
                              style: RidgeType.mono(color: context.rc.ink2),
                            )
                          : null,
                      onTap: () => Navigator.pop(context, f.id),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (!mounted || selected == null || selected == folder) return;

    setState(() => folder = selected);
    load(clear: true);
  }

  @override
  void dispose() {
    request++;
    focusTimer?.cancel();
    widget.portal.removeListener(sessionChanged);
    search.dispose();
    searchFocus.dispose();
    scroll.dispose();
    inboxReveal.dispose();
    if (widget.client == null) client.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.rc, signedIn = widget.portal.authenticated;
    final visible = messages
        .where(
          (m) => switch (filter) {
            MailFilter.all => true,
            MailFilter.unread => !m.isRead,
            MailFilter.flagged => m.isFlagged,
          },
        )
        .toList();
    return Scaffold(
      body: RefreshIndicator.noSpinner(
        onRefresh: () => load(),
        child: CustomScrollView(
          controller: scroll,
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          slivers: [
            SliverAppBar(
              pinned: true,
              expandedHeight: 164,
              automaticallyImplyLeading: false,
              leading: Padding(
                padding: const EdgeInsets.all(4),
                child: RidgeRoundButton(
                  icon: PhosphorIconsRegular.arrowLeft,
                  label: 'Back',
                  onTap: () => Navigator.maybePop(context),
                  background: c.surface,
                ),
              ),
              actions: [
                RidgeRoundButton(
                  icon: PhosphorIconsRegular.magnifyingGlass,
                  label: searching ? 'Close mail search' : 'Search mail',
                  onTap: toggleSearch,
                  background: c.surface,
                ),
                const SizedBox(width: 6),
                RidgeRoundButton(
                  icon: PhosphorIconsRegular.notePencil,
                  label: 'Compose',
                  onTap: signedIn ? () => web(compose: true) : connect,
                  background: c.surface,
                ),
                RidgeActionMenu<String>(
                  label: 'Mail options',
                  icon: PhosphorIconsRegular.dotsThree,
                  onSelected: (v) {
                    if (v == 'refresh') load();
                    if (v == 'web') web();
                  },
                  options: [
                    const RidgeOption(
                      'refresh',
                      'Refresh mail',
                      icon: Icons.refresh_rounded,
                    ),
                    if (signedIn)
                      const RidgeOption(
                        'web',
                        'Outlook web',
                        icon: Icons.open_in_new_rounded,
                      ),
                  ],
                ),
                const SizedBox(width: 4),
              ],
              flexibleSpace: LayoutBuilder(
                builder: (context, box) {
                  final collapsed =
                      box.maxHeight < MediaQuery.paddingOf(context).top + 94;
                  return FlexibleSpaceBar(
                    titlePadding: EdgeInsets.only(
                      left: collapsed ? 60 : 20,
                      bottom: collapsed ? 16 : 18,
                      right: collapsed ? 174 : 20,
                    ),
                    expandedTitleScale: 1,
                    title: RidgeEntrance(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Mail',
                            style: collapsed
                                ? TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w600,
                                    color: c.ink,
                                  )
                                : RidgeType.display(34, color: c.ink),
                          ),
                          if (!collapsed) ...[
                            const SizedBox(height: 7),
                            AnimatedSwitcher(
                              key: ValueKey(generation),
                              duration: context.reduceMotion
                                  ? RidgeMotion.quick
                                  : RidgeMotion.standard,
                              switchInCurve: Curves.easeOutCubic,
                              layoutBuilder: (current, previous) => Stack(
                                alignment: AlignmentDirectional.centerStart,
                                children: [...previous, ?current],
                              ),
                              child: Text(
                                address.isEmpty ? 'Your UCT inbox' : address,
                                key: ValueKey(address),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w400,
                                  color: c.ink2,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            SliverToBoxAdapter(
              child: AnimatedSize(
                duration: context.reduceMotion
                    ? Duration.zero
                    : RidgeMotion.standard,
                curve: RidgeMotion.enter,
                alignment: Alignment.topCenter,
                child: searching
                    ? Padding(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                        child: TextField(
                          controller: search,
                          focusNode: searchFocus,
                          textInputAction: TextInputAction.search,
                          onSubmitted: (_) => submitSearch(),
                          decoration: InputDecoration(
                            hintText: 'Search your mail',
                            prefixIcon: const Icon(
                              PhosphorIconsRegular.magnifyingGlass,
                            ),
                            suffixIcon: IconButton(
                              tooltip: 'Search',
                              onPressed: submitSearch,
                              icon: const Icon(
                                PhosphorIconsRegular.arrowRight,
                                size: 18,
                              ),
                            ),
                          ),
                        ),
                      )
                    : const SizedBox(width: double.infinity),
              ),
            ),
            if (signedIn)
              SliverToBoxAdapter(
                child: RidgeEntrance(
                  order: 1,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              for (final f in MailFilter.values)
                                Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: RidgeChip(
                                    switch (f) {
                                      MailFilter.all => 'All',
                                      MailFilter.unread => 'Unread',
                                      MailFilter.flagged => 'Flagged',
                                    },
                                    selected: f == filter,
                                    onSelected: () {
                                      if (f == filter) return;
                                      setState(() => filter = f);
                                      load(clear: true);
                                    },
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 12, 16, 2),
                        child: Row(
                          children: [
                            RidgePress(
                              label: 'Choose mail folder',
                              onTap: chooseFolder,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      PhosphorIconsRegular.tray,
                                      size: 16,
                                      color: c.ink2,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      folderLabel,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        color: c.ink2,
                                      ),
                                    ),
                                    const SizedBox(width: 5),
                                    Icon(
                                      PhosphorIconsRegular.caretDown,
                                      size: 12,
                                      color: c.ink3,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const Spacer(),
                            if (query.isNotEmpty)
                              Flexible(
                                child: Text(
                                  'Results for “$query”',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 12, color: c.ink3),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (loading && messages.isNotEmpty || more)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Center(child: RidgeLoader()),
                ),
              ),
            if (error != null || folderError != null)
              SliverToBoxAdapter(
                child: RidgeEntrance(
                  child: MailSyncNote(
                    message: error ?? folderError!,
                    onRetry: needsConnection
                        ? connect
                        : error != null
                        ? () {
                            load(append: messages.isNotEmpty && next != null);
                          }
                        : metadata,
                  ),
                ),
              ),
            if (needsConnection)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                  child: Wrap(
                    spacing: 12,
                    children: [
                      RidgeButton(label: 'Connect Outlook', onPressed: connect),
                      TextButton(
                        onPressed: () => web(),
                        child: const Text('Use Outlook web'),
                      ),
                    ],
                  ),
                ),
              ),
            if (!signedIn)
              SliverToBoxAdapter(
                child: RidgeEntrance(
                  order: 1,
                  child: RidgeEmpty(
                    title: 'Your campus, connected.',
                    message: 'Use your UCT Microsoft account to view mail.',
                    action: RidgeButton(
                      label: 'Sign in with UCT',
                      icon: PhosphorIconsRegular.arrowRight,
                      onPressed: connect,
                    ),
                  ),
                ),
              )
            else if (loading && messages.isEmpty)
              const SliverToBoxAdapter(child: MailSkeleton())
            else if (visible.isEmpty)
              SliverToBoxAdapter(
                child: RidgeEntrance(
                  replay: '$filter$query$revision',
                  child: RidgeEmpty(
                    title: error != null
                        ? 'Let’s try that again.'
                        : switch (filter) {
                            MailFilter.unread => 'All caught up.',
                            MailFilter.flagged =>
                              'Keep the important ones close.',
                            MailFilter.all =>
                              query.isEmpty
                                  ? 'A little quiet here.'
                                  : 'No matching mail.',
                          },
                    message: error != null
                        ? 'Your mailbox is not available yet. Retry or open Outlook web.'
                        : switch (filter) {
                            MailFilter.unread =>
                              'No unread messages in this view.',
                            MailFilter.flagged =>
                              'Swipe left on a message to flag it for later.',
                            MailFilter.all =>
                              query.isEmpty
                                  ? 'New messages will appear here. Pull down to check again.'
                                  : 'Try a sender, subject, or a different search.',
                          },
                  ),
                ),
              )
            else
              SliverFadeTransition(
                opacity: inboxOpacity,
                sliver: SliverList.builder(
                  itemCount: visible.length,
                  itemBuilder: (context, i) {
                    final message = visible[i];
                    return RidgeMailRow(
                      key: ValueKey(message.id),
                      message: message,
                      when: mailDate(message.received, compact: true),
                      updating: updating.contains(message.id),
                      onOpen: () => open(message),
                      onRead: () => updateMessage(message),
                      onFlag: () => updateMessage(message, flag: true),
                    );
                  },
                ),
              ),
            if (next != null && !loading && !more)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: TextButton(
                    onPressed: () => load(append: true),
                    child: const Text('Load more'),
                  ),
                ),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 40)),
          ],
        ),
      ),
    );
  }
}
