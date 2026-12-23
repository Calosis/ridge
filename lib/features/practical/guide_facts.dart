import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../data/live/live.dart';
import '../../data/practical/guide_article.dart';
import '../../data/practical/guide_contacts.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/common.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';
import '../campus/live_campus_page.dart';
import 'guide_offices.dart';
import 'practical_topics.dart';

/// The short answers a page really gives: those [part] looks for, and where the
/// one [office] is and how to reach it. A number calls, a place opens the map.
List<RidgeFact> guideFacts(
  BuildContext context,
  CampusStore store, {
  required GuideArticle article,
  required PracticalPart part,
  required GuideContact? office,
  required RidgePaint paint,
}) => [
  for (final PracticalFact(:label, :pattern, :icon, :wide, :typed)
      in part.facts)
    if (article.find(pattern) case final value?)
      RidgeFact(
        label: label,
        value: typed ? value : value[0].toUpperCase() + value.substring(1),
        icon: icon,
        color: paint.tone,
        wide: wide,
        onTap: switch (typed ? null : _reach(value)) {
          final link? => () => openLink(context, '$link'),
          null => null,
        },
      ),
  if (office != null) ...officeFacts(context, store, office, paint),
];

Uri? _reach(String value) {
  final spans = withContactLinks([LiveSpan(value)]);
  return spans.length == 1 ? spans.single.link : null;
}

List<RidgeFact> officeFacts(
  BuildContext context,
  CampusStore store,
  GuideContact office,
  RidgePaint paint,
) {
  final place = officeOnMap(store, office);
  return [
    if (office.place.isNotEmpty)
      RidgeFact(
        label: 'Where',
        value: placeLine(office),
        icon: PhosphorIconsDuotone.mapPin,
        color: paint.tone,
        wide: true,
        onTap: place == null
            ? null
            : () => ridgePush<void>(
                context,
                LiveCampusPage(store: store, initialPosition: place.id),
              ),
      ),
    for (final phone in office.phones)
      RidgeFact(
        label: 'Call',
        value: phone.label,
        icon: PhosphorIconsDuotone.phone,
        color: paint.tone,
        wide: office.phones.length == 1,
        onTap: () => openLink(context, '${phone.link}'),
      ),
    for (final mail in office.emails)
      RidgeFact(
        label: 'Write to',
        value: mail.address,
        icon: PhosphorIconsDuotone.envelopeSimple,
        color: paint.tone,
        wide: true,
        onTap: () => openLink(context, '${mail.link}'),
      ),
  ];
}
