import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../data/status/status_alert.dart';
import '../../data/status/status_words.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/common.dart';
import '../../ui/ridge_components.dart';
import 'status_looks.dart';

/// Something UCT has posted, in its own words: what it is about, when it was
/// posted, and whether it is over.
class AlertCard extends StatelessWidget {
  const AlertCard(this.alert, {super.key, required this.now});

  final StatusAlert alert;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final look = alertLook(alert);
    final words = _newest;
    return RidgeCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flex(
            direction: _large(context) ? Axis.vertical : Axis.horizontal,
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: _large(context)
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.center,
            children: [
              RidgeGlyph(
                look.icon,
                color: context.rc.paint(look.hue).tone,
                size: 44,
              ),
              const SizedBox(width: 14, height: RidgeSpace.s),
              Flexible(
                fit: _large(context) ? FlexFit.loose : FlexFit.tight,
                child: Semantics(
                  header: true,
                  child: Text(alertTitle(alert), style: context.type.heading),
                ),
              ),
            ],
          ),
          const SizedBox(height: RidgeSpace.m),
          AlertFacts(alert, now: now),
          for (final paragraph in words.split('\n').take(2))
            if (paragraph.isNotEmpty) ...[
              const SizedBox(height: RidgeSpace.s),
              Text(
                paragraph,
                maxLines: 5,
                overflow: TextOverflow.ellipsis,
                style: context.type.body,
              ),
            ],
          if (alert.page case final page?)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: RidgeButton(
                label: 'Read UCT’s page',
                variant: RidgeButtonStyle.quiet,
                small: true,
                onPressed: () => openLink(context, '$page', title: alert.title),
              ),
            )
          else
            const SizedBox(height: RidgeSpace.s),
        ],
      ),
    );
  }

  /// The latest of its messages, without the older ones under it. The plan for
  /// a whole year has only words that are in the facts already, and of something
  /// that Ridge can't place it says what UCT calls it and nothing more.
  String get _newest => alert.kind == AlertKind.maintenance || !alert.isCertain
      ? ''
      : alert.text
            .split(
              RegExp(
                r'^previous (?:message|update)',
                multiLine: true,
                caseSensitive: false,
              ),
            )
            .first
            .trim();
}

bool _large(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(10) > 13;

/// "Scheduled maintenance" alone doesn't say whose.
String alertTitle(StatusAlert alert) =>
    alert.title.toLowerCase() == 'scheduled maintenance'
    ? 'Maintenance on UCT’s systems'
    : alert.title;

/// When it is, what it touches, and whether it is over.
class AlertFacts extends StatelessWidget {
  const AlertFacts(this.alert, {super.key, required this.now});

  final StatusAlert alert;
  final DateTime now;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [for (final (name, value) in _facts) _Fact(name, value)],
  );

  Iterable<(String, String)> get _facts sync* {
    if (alert.from != null) yield ('When', alertPeriod(alert, now));
    if (alert.posted case final posted? when alert.from == null) {
      yield ('Posted', postedDay(posted, now));
      if (alert.changed case final changed?) {
        yield ('Changed', postedDay(changed, now));
      }
      yield (
        'Solved?',
        alert.at(now) == AlertState.over
            ? 'Yes, UCT says so'
            : 'UCT hasn’t said so',
      );
    }
    final names = [for (final service in alert.services) service.words];
    if (alert.touched.everything) {
      yield ('Goes down', _list([...names, 'all other UCT services']));
      final spared = alert.touched.spared.toList()
        ..sort((a, b) => a.index - b.index);
      if (spared.isNotEmpty) {
        yield ('Stays up', _list([for (final one in spared) one.words]));
      }
    } else if (names.isNotEmpty) {
      yield ('Affects', _list(names));
    }
  }

  static String _list(List<String> names) => names.length < 2
      ? names.join()
      : '${names.take(names.length - 1).join(', ')} and ${names.last}';
}

/// A name and what belongs to it, in two straight columns. Large text puts one
/// under the other.
class _Fact extends StatelessWidget {
  const _Fact(this.name, this.value);

  final String name, value;

  @override
  Widget build(BuildContext context) {
    final label = Text(name, style: context.type.meta);
    final text = Text(
      value.replaceRange(0, 1, value[0].toUpperCase()),
      style: context.type.label,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: _large(context)
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [label, text],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                SizedBox(width: 92, child: label),
                Expanded(child: text),
              ],
            ),
    );
  }
}

/// One line for something that is over, or that Ridge can't place.
class AlertRow extends StatelessWidget {
  const AlertRow(this.alert, {super.key, required this.now});

  final StatusAlert alert;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final look = alertLook(alert);
    final posted = alert.posted;
    final when = posted == null ? '' : postedDay(posted, now);
    final state = alert.at(now);
    final page = alert.page;
    return RidgeRow(
      icon: look.icon,
      color: context.rc.paint(look.hue).tone,
      title: alert.title,
      titleLines: 3,
      subtitle: [
        if (when.isNotEmpty) when,
        if (state == AlertState.over)
          alert.resolved ? 'solved' : 'over'
        else if (state == AlertState.unsaid)
          'UCT hasn’t said it’s solved',
      ].join(', '),
      trailing: page == null
          ? const SizedBox.shrink()
          : Icon(
              linkLeaves(page)
                  ? PhosphorIconsRegular.arrowUpRight
                  : PhosphorIconsRegular.caretRight,
              size: 16,
              color: context.rc.ink3,
            ),
      onTap: page == null
          ? null
          : () => openLink(context, '$page', title: alert.title),
    );
  }
}
