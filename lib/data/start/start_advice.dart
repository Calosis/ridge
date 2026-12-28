import 'package:flutter/foundation.dart';

import '../live/live.dart';
import '../practical/guide_article.dart';
import '../practical/parking.dart';
import 'start_dates.dart';
import 'start_plan.dart';
import 'start_task.dart';
import 'start_who.dart';

/// How something is done, in UCT's own words. Empty where its page says nothing
/// that could be told apart: the page itself is one tap away.
@immutable
class StartAdvice {
  const StartAdvice({
    this.says = const [],
    this.items = const [],
    this.links = const [],
  });

  /// Whole sentences.
  final List<String> says;

  /// Things to do one after the other, with their links.
  final List<List<LiveSpan>> items;

  /// Documents and forms.
  final List<GuideLink> links;

  factory StartAdvice.of(
    StartTask task,
    StartWho who,
    int year,
    StartFacts facts,
  ) {
    /// The first sentence of [page] for each of [patterns].
    List<String> quote(GuideArticle? page, List<String> patterns) => {
      for (final pattern in patterns)
        ?page?.sentences
            .where(RegExp(pattern, caseSensitive: false).hasMatch)
            // A line that was forgotten when the rest got its new year.
            .where((text) => !yearsIn(text).any((other) => other < year))
            .firstOrNull,
    }.toList();

    switch (task) {
      case StartTask.account:
        return StartAdvice(items: facts.it?.before ?? const []);
      case StartTask.preRegister:
        final page = facts.preRegistering?.article;
        return StartAdvice(
          says: quote(page, const [
            r'\brequired to submit\b|\bshow their study visa\b',
            r'\bworking days\b',
          ]),
          links: [?page?.findLink('pre-registration guide')],
        );
      case StartTask.fees:
        final page = facts.fees;
        final document = page == null
            ? null
            : feesDocument(page, year, international: who.international);
        return StartAdvice(links: [?document]);
      case StartTask.arrive:
        return StartAdvice(says: facts.parking?.firstYears ?? const []);
      case StartTask.orientation:
        return StartAdvice(
          links: [
            for (final programme in ownProgrammes(facts.programmes, who, year))
              GuideLink(programme.name, programme.link.address),
          ],
        );
      case StartTask.card:
        return StartAdvice(
          says: quote(facts.card, const [
            r'\bregister(?:ed)?\b.*\bcard\b',
            r'\bissued\b',
          ]),
        );
      case StartTask.wifi:
        return StartAdvice(
          items: [
            for (final item in facts.it?.onCampus ?? const <List<LiveSpan>>[])
              if (item.any((span) => span.text.contains('eduroam'))) item,
          ],
        );
      case StartTask.parking:
        final page = facts.parking;
        final disc = page?.discsFor(ParkingUser.student).firstOrNull;
        return StartAdvice(
          says: [
            ...?disc?.rules.map((rule) => rule.text).take(1),
            ?page?.collecting,
          ],
          links: page?.forms ?? const [],
        );
      case StartTask.register || StartTask.lectures:
        return const StartAdvice();
    }
  }
}
