import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../app/campus_store.dart';
import '../../data/campus/uct_content.dart';
import '../../data/practical/guide_article.dart';
import '../../data/practical/guide_contacts.dart';
import '../../data/practical/guide_outline.dart';
import '../../data/practical/guide_shapes.dart';
import '../../theme/ridge_theme.dart';
import '../../ui/common.dart';
import '../../ui/ridge_components.dart';
import '../../ui/ridge_navigation.dart';
import '../campus/campus_explorer.dart';
import '../campus/live_campus_page.dart';
import 'guide_blocks.dart';

/// Whom to ask, when they are there, and where that is.
class GuideOffices extends StatelessWidget {
  const GuideOffices(this.offices, {super.key, required this.store});

  final List<GuideContact> offices;
  final CampusStore store;

  @override
  Widget build(BuildContext context) => offices.isEmpty
      ? const SizedBox.shrink()
      : Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const RidgeSection('Who to ask'),
            RidgeGroup(
              inset: RidgeSpace.l,
              children: [
                for (final office in offices) _Office(office, store: store),
              ],
            ),
          ],
        );
}

class _Office extends StatelessWidget {
  const _Office(this.office, {required this.store});

  final GuideContact office;
  final CampusStore store;

  @override
  Widget build(BuildContext context) {
    final place = officeOnMap(store, office);
    return Padding(
      padding: const EdgeInsets.all(RidgeSpace.l),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(office.name, style: context.type.lead),
          if (office.hours.isNotEmpty) ...[
            const SizedBox(height: RidgeSpace.s),
            OfficeHours(office.hours),
          ],
          if (office.place.isNotEmpty)
            _Line(PhosphorIconsRegular.mapPin, placeLine(office)),
          const SizedBox(height: RidgeSpace.m),
          Wrap(
            spacing: RidgeSpace.s,
            runSpacing: RidgeSpace.s,
            children: [
              for (final phone in office.phones)
                _button(
                  phone.label,
                  PhosphorIconsRegular.phone,
                  () => openLink(context, '${phone.link}'),
                ),
              for (final mail in office.emails)
                _button(
                  mail.label.isEmpty ? mail.address : mail.label,
                  PhosphorIconsRegular.envelopeSimple,
                  () => openLink(context, '${mail.link}'),
                ),
              if (place != null)
                _button(
                  'Show on the map',
                  PhosphorIconsRegular.mapTrifold,
                  () => ridgePush<void>(
                    context,
                    LiveCampusPage(store: store, initialPosition: place.id),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _button(String label, IconData icon, VoidCallback onPressed) =>
      RidgeButton(
        label: label,
        icon: icon,
        variant: RidgeButtonStyle.tonal,
        small: true,
        onPressed: onPressed,
      );
}

/// The building on Ridge's map, when a line names exactly one.
CampusPosition? officeOnMap(CampusStore store, GuideContact office) {
  final explorer = CampusExplorer(store.content);
  for (final part in office.place.expand((line) => line.split(','))) {
    if (explorer.matchVenue(part.trim()) case final place?) return place;
  }
  return null;
}

/// Where an office is, up to the campus it is on. The suburb and the postcode
/// after that help the post, not a student.
String placeLine(GuideContact office) {
  final parts = office.place
      .expand((line) => line.split(','))
      .map((part) => part.trim())
      .where((part) => part.isNotEmpty)
      .toList();
  final campus = parts.indexWhere((part) => part.endsWith(' Campus'));
  return (campus < 0 ? parts : parts.take(campus + 1)).join(', ');
}

/// The one office of a page when it fits among the facts: a place, and a
/// number or an address or two. Opening hours need a card of their own.
GuideContact? shortOffice(List<GuideContact> offices) =>
    offices.length == 1 &&
        offices.single.hours.isEmpty &&
        offices.single.phones.length + offices.single.emails.length <= 2 &&
        offices.single.emails.every((mail) => mail.label.isEmpty)
    ? offices.single
    : null;

/// Days on the left, times on the right, as the page has them.
class OfficeHours extends StatelessWidget {
  const OfficeHours(this.lines, {super.key});

  final List<String> lines;

  /// "Open: Monday to Friday", and "Hours: 07:00-15:30" on the next line.
  static final _open = RegExp(r'^Open:\s*(\D+)$');
  static final _hours = RegExp(r'^Hours:\s*(\d.*)$');

  Iterable<String> get _lines sync* {
    for (var i = 0; i < lines.length; i++) {
      final days = _open.firstMatch(lines[i])?[1];
      final hours = _hours.firstMatch(lines.elementAtOrNull(i + 1) ?? '')?[1];
      if (days != null && hours != null) {
        yield '$days: $hours';
        i++;
      } else {
        yield lines[i];
      }
    }
  }

  static final _day = RegExp(r'^([A-Z][A-Za-z ,&]{2,40}):\s*(\d.*)$');

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final line in _lines)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: switch (_day.firstMatch(line)) {
            final day? => Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: RidgeSpace.l,
              children: [
                Text(day[1]!, style: context.type.meta),
                Text(
                  day[2]!,
                  style: context.type.code.copyWith(color: context.rc.ink),
                ),
              ],
            ),
            null => Text(line, style: context.type.meta),
          },
        ),
    ],
  );
}

class _Line extends StatelessWidget {
  const _Line(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 16, color: context.rc.ink3),
        ),
        const SizedBox(width: RidgeSpace.s),
        Expanded(child: Text(text, style: context.type.meta)),
      ],
    ),
  );
}

/// Offices from several pages, once each. One without a name is the office
/// that publishes the page.
List<GuideContact> mergeOffices(
  Iterable<({GuideContact office, String publisher})> found,
) {
  final merged = <String, GuideContact>{};
  for (final (:office, :publisher) in found) {
    final name = office.name.isEmpty ? publisher : office.name;
    final key = name.toLowerCase().replaceFirst(RegExp(r'^uct '), '');
    final before = merged[key];
    merged[key] = before == null
        ? GuideContact(
            name: name,
            phones: office.phones,
            emails: office.emails,
            hours: office.hours,
            place: office.place,
          )
        : GuideContact(
            name: before.name,
            phones: _once([
              ...before.phones,
              ...office.phones,
            ], (phone) => phone.label),
            emails: _once([
              ...before.emails,
              ...office.emails,
            ], (mail) => mail.address),
            // Two pages may word the same hours or room differently.
            hours: before.hours.isEmpty ? office.hours : before.hours,
            place: before.place.isEmpty ? office.place : before.place,
          );
  }
  return merged.values.toList();
}

/// The first of those that have the same [key].
List<T> _once<T>(List<T> items, String Function(T item) key) {
  final seen = <String>{};
  return [
    for (final item in items)
      if (seen.add(key(item))) item,
  ];
}

/// What a student needs only now and then: forms, further pages, and what the
/// service says about itself. Closed, so the guide stays short.
class GuideMore extends StatelessWidget {
  const GuideMore({
    super.key,
    required this.links,
    required this.about,
    required this.store,
    required this.paint,
  });

  final List<GuideLink> links;
  final List<GuideShape> about;
  final CampusStore store;
  final RidgePaint paint;

  @override
  Widget build(BuildContext context) {
    final seen = <Uri>{};
    final once = [
      for (final link in links)
        if (seen.add(link.address)) link,
    ];
    final forms = once.where(_isForm).toList();
    final pages = once.where((link) => !_isForm(link)).toList();
    final folds = [
      if (forms.isNotEmpty)
        _links('Forms and documents', PhosphorIconsDuotone.files, forms),
      if (pages.isNotEmpty)
        _links('Further reading', PhosphorIconsDuotone.bookOpen, pages),
      if (about.isNotEmpty)
        RidgeFold(
          title: 'About this service',
          summary: GuideSubject('', about).summary,
          icon: PhosphorIconsDuotone.info,
          color: paint.tone,
          child: SelectionArea(
            child: GuideShapes(about, store: store, paint: paint),
          ),
        ),
    ];
    if (folds.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const RidgeSection('More'),
        RidgeFolds(key: ValueKey(folds.length), folds),
      ],
    );
  }

  static bool _isForm(GuideLink link) {
    final group = link.group.toLowerCase();
    return group.contains('form') || group.contains('download') || link.isFile;
  }

  RidgeFold _links(String title, IconData icon, List<GuideLink> links) =>
      RidgeFold(
        title: title,
        summary: links.map((link) => link.label).join(', '),
        icon: icon,
        color: paint.tone,
        child: GuideShapes(
          [
            WaysShape([
              for (final link in links) GuideWay(link.label, link.address),
            ]),
          ],
          store: store,
          paint: paint,
        ),
      );
}
