import 'package:material_ui/material_ui.dart';

import '../../data/mail/mail_models.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/ridge_components.dart';
import 'mail_date.dart';
import 'mail_widgets.dart' show mailTextEdge;

typedef MailRowBuilder = Widget Function(
  BuildContext context,
  MailMessage message,
);

class _Entry {
  _Entry(this.message, this.group);

  MailMessage message;

  /// The heading it stands under.
  final String group;

  /// Opens or closes the space the row takes. Null while it stays.
  Animation<double>? room;
  bool leaving = false;
}

/// Messages on one surface for Today, Yesterday, This week and then by month.
///
/// Rows that leave (read under Unread, unflagged, filtered out) close up where
/// they were, and new mail opens its own space at the top. A different set of
/// messages altogether replaces the list without the show.
class MailList extends StatefulWidget {
  const MailList({
    super.key,
    required this.messages,
    required this.now,
    required this.builder,
  });

  final List<MailMessage> messages;
  final DateTime now;
  final MailRowBuilder builder;

  @override
  State<MailList> createState() => _MailListState();
}

class _MailListState extends State<MailList> with TickerProviderStateMixin {
  /// More rows than fit on a screen need no animation each.
  static const _most = 12;

  late var entries = arrange();
  final moving = <AnimationController>{};

  List<_Entry> arrange() => [
    for (final message in widget.messages)
      _Entry(message, mailGroup(message.received, widget.now)),
  ];

  /// Runs once, for all rows that come or go together.
  AnimationController move(void Function() then) {
    final controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    );
    moving.add(controller);
    controller.forward().whenComplete(() {
      if (!mounted) return;
      setState(then);
      moving.remove(controller);
      controller.dispose();
    });
    return controller;
  }

  void settle() {
    for (final controller in moving) {
      controller.dispose();
    }
    moving.clear();
  }

  @override
  void didUpdateWidget(covariant MailList old) {
    super.didUpdateWidget(old);
    final next = arrange();
    final wanted = {for (final entry in next) entry.message.id: entry};
    final before = {
      for (final entry in entries)
        if (!entry.leaving) entry.message.id: entry,
    };
    final kept = [...before.keys.where(wanted.containsKey)];
    final order = [...wanted.keys.where(before.containsKey)];
    // Back before it was gone, as after Undo.
    entries.removeWhere(
      (entry) => entry.leaving && wanted.containsKey(entry.message.id),
    );
    var same = kept.isNotEmpty && wanted.length == next.length;
    for (var i = 0; same && i < kept.length; i++) {
      // A row that moved, or that stands under another day by now.
      same =
          kept[i] == order[i] &&
          before[kept[i]]!.group == wanted[kept[i]]!.group;
    }
    final still = context.reduceMotion;
    if (!same || still) {
      settle();
      entries = next;
      return;
    }

    var left = 0;
    for (final entry in entries) {
      if (entry.leaving || wanted.containsKey(entry.message.id)) continue;
      entry.leaving = true;
      entry.room = left++ < _most ? null : kAlwaysDismissedAnimation;
    }
    if (left > 0) {
      final gone = [
        for (final entry in entries)
          if (entry.leaving && entry.room == null) entry,
      ];
      final room = ReverseAnimation(
        move(() => entries.removeWhere((entry) => entry.leaving)),
      );
      for (final entry in gone) {
        entry.room = room;
      }
    }

    // Everything that stays or comes, with the rows that are going between
    // them until they are gone.
    final merged = <_Entry>[];
    final fresh = <_Entry>[];
    // The next page of mail is below the screen already.
    final tail = kept.last;
    var pastTail = false;
    var at = 0;
    for (final entry in next) {
      final known = before[entry.message.id];
      if (known == null) {
        if (!pastTail && fresh.length < _most) fresh.add(entry);
        merged.add(entry);
        continue;
      }
      while (entries[at] != known) {
        if (entries[at].leaving) merged.add(entries[at]);
        at++;
      }
      at++;
      merged.add(known..message = entry.message);
      if (entry.message.id == tail) pastTail = true;
    }
    merged.addAll(entries.skip(at).where((entry) => entry.leaving));
    entries = merged;
    if (fresh.isNotEmpty) {
      final room = move(() {
        for (final entry in fresh) {
          if (!entry.leaving) entry.room = null;
        }
      });
      for (final entry in fresh) {
        entry.room = room;
      }
    }
  }

  @override
  void dispose() {
    settle();
    super.dispose();
  }

  Widget _surface(List<_Entry> rows) => RidgeSliverGroup(
    itemCount: rows.length,
    inset: mailTextEdge,
    findChildIndex: (key) {
      final index = rows.indexWhere((row) => ValueKey(row.message.id) == key);
      return index < 0 ? null : index;
    },
    itemBuilder: (context, index) {
      final _Entry(:message, :room, :leaving) = rows[index];
      return _Room(
        key: ValueKey(message.id),
        animation: room,
        child: IgnorePointer(
          ignoring: leaving,
          child: widget.builder(context, message),
        ),
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    // Search results are not always by date, so a heading can repeat.
    final days = <({Key key, List<_Entry> rows})>[];
    final times = <String, int>{};
    for (final entry in entries) {
      final group = entry.group;
      if (days.lastOrNull?.rows.first.group != group) {
        final time = times.update(group, (n) => n + 1, ifAbsent: () => 0);
        days.add((key: ValueKey((group, time)), rows: []));
      }
      days.last.rows.add(entry);
    }
    // It comes in as a whole, and after that only its new rows do.
    return SliverArrival(
      sliver: RidgeMotionScope(
        active: true,
        immediate: true,
        child: SliverMainAxisGroup(
          slivers: [
            for (final (i, day) in days.indexed)
              SliverMainAxisGroup(
                key: day.key,
                slivers: [
                  SliverToBoxAdapter(
                    child: _Room(
                      animation: day.rows.every((entry) => entry.leaving)
                          ? day.rows.first.room
                          : null,
                      child: _Heading(day.rows.first.group, first: i == 0),
                    ),
                  ),
                  SliverPadding(
                    padding: ridgeGutters(context),
                    sliver: _surface(day.rows),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// Opens or closes the space a row takes. Clips only while it moves.
class _Room extends StatelessWidget {
  const _Room({super.key, required this.animation, required this.child});

  final Animation<double>? animation;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: animation ?? kAlwaysCompleteAnimation,
    child: child,
    builder: (context, child) {
      final size = RidgeMotion.curve.transform(animation?.value ?? 1);
      return ClipRect(
        clipBehavior: size < 1 ? Clip.hardEdge : Clip.none,
        child: Align(
          alignment: AlignmentDirectional.bottomStart,
          heightFactor: size,
          child: child,
        ),
      );
    },
  );
}

class _Heading extends StatelessWidget {
  const _Heading(this.title, {required this.first});

  final String title;
  final bool first;

  @override
  Widget build(BuildContext context) => Padding(
    padding: ridgeGutters(context)
        .copyWith(top: first ? RidgeSpace.m : RidgeSpace.xl, bottom: 10),
    child: Semantics(
      header: true,
      child: Text(title, style: context.type.heading),
    ),
  );
}
