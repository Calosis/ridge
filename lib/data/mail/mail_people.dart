import 'mail_models.dart';

final _address = RegExp(
  r'^[^\s@<>(),;:"\[\]\\]+@[^\s@<>(),;:"\[\]\\.]+(\.[^\s@<>(),;:"\[\]\\.]+)+$',
);

bool isMailAddress(String value) =>
    value.length <= 254 && _address.hasMatch(value);

/// Reads what was typed or pasted into a recipient field.
///
/// Understands a plain address, `Name <address>`, and lists of either split by
/// commas, semicolons or new lines. What is not an address comes back in
/// [rest], so that nothing a student typed disappears.
({List<MailPerson> people, String rest}) parseRecipients(String value) {
  final people = <MailPerson>[];
  final rest = <String>[];
  // A comma can be part of a quoted name: "Jacobs, Amina" <a@example.test>.
  final parts = RegExp(r'(?:"[^"]*"|[^,;\n"])+').allMatches(value);
  for (final part in parts.map((match) => match[0]!.trim())) {
    if (part.isEmpty) continue;
    final named = RegExp(r'^(.*?)<([^<>]+)>$').firstMatch(part);
    final address = (named?[2] ?? part).trim();
    if (isMailAddress(address)) {
      final name = (named?[1] ?? '').replaceAll('"', '').trim();
      people.add(MailPerson(name: name, address: address));
      continue;
    }
    final words = part.split(RegExp(r'\s+'));
    if (words.length > 1 && words.every(isMailAddress)) {
      people.addAll(words.map((word) => MailPerson(address: word)));
    } else {
      rest.add(part);
    }
  }
  return (people: people, rest: rest.join(', '));
}

/// The same people once each, in order, without [without].
List<MailPerson> distinctPeople(
  Iterable<MailPerson> people, {
  Iterable<String> without = const [],
}) {
  final seen = {for (final address in without) address.toLowerCase()};
  return [
    for (final person in people)
      if (person.address.isNotEmpty && seen.add(person.key)) person,
  ];
}

/// Who an answer to [message] goes to. [me] is the student's own address.
({List<MailPerson> to, List<MailPerson> cc}) replyRecipients(
  MailMessage message, {
  required bool all,
  String me = '',
}) {
  final own = me.toLowerCase();
  final mine = own.isNotEmpty && message.senderAddress.toLowerCase() == own;
  final without = [if (own.isNotEmpty) own];
  final writer = [
    if (message.replyTo case final wanted? when wanted.isNotEmpty)
      ...wanted
    else
      ?message.from,
  ];
  // Answering something the student sent continues with the same people.
  final to = distinctPeople([
    if (mine) ...?message.to else ...writer,
    if (all && !mine) ...?message.to,
  ], without: without);
  if (to.isEmpty) return (to: distinctPeople(writer), cc: const []);
  return (
    to: to,
    cc: all
        ? distinctPeople(
            message.cc ?? const [],
            without: [...without, for (final person in to) person.address],
          )
        : const [],
  );
}

final _automatic = RegExp(
  r'^(no|do-?not|dont)[-_.]?reply|^(mailer-daemon|postmaster|microsoftexchange)',
  caseSensitive: false,
);

/// People to suggest while writing, from mail that is already on the device's
/// screen. Nothing is fetched for this and nothing is kept.
class MailPeople {
  MailPeople(Iterable<MailMessage> messages, {String me = ''}) {
    final own = me.toLowerCase();
    final found = <String, ({MailPerson person, int score, int order})>{};
    void add(MailPerson person, int score) {
      final key = person.key;
      if (key == own ||
          !isMailAddress(person.address) ||
          _automatic.hasMatch(person.address)) {
        return;
      }
      final known = found[key];
      found[key] = (
        person: known == null || known.person.name.isEmpty
            ? person
            : known.person,
        score: (known?.score ?? 0) + score,
        order: known?.order ?? found.length,
      );
    }

    for (final message in messages) {
      final wrote =
          own.isNotEmpty && message.senderAddress.toLowerCase() == own;
      if (message.from case final person?) add(person, 3);
      // People the student writes to matter more than the rest of a class list.
      for (final person in [...?message.to, ...?message.cc]) {
        add(person, wrote ? 5 : 1);
      }
    }
    _people = [
      for (final entry
          in found.values.toList()..sort(
            (a, b) => a.score != b.score
                ? b.score.compareTo(a.score)
                : a.order.compareTo(b.order),
          ))
        entry.person,
    ];
  }

  late final List<MailPerson> _people;

  /// The best matches for what was typed. Every word has to begin a word of
  /// the name or the address.
  List<MailPerson> matching(
    String typed, {
    Iterable<MailPerson> without = const [],
    int most = 5,
  }) {
    final words = typed
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .toList();
    if (words.isEmpty) return const [];

    final taken = {for (final person in without) person.key};
    return _people
        .where((person) {
          if (taken.contains(person.key)) return false;
          final parts = [
            person.key,
            ...'${person.name} ${person.address}'.toLowerCase().split(
              RegExp(r'[\s,.@()_-]+'),
            ),
          ];
          return words.every((word) => parts.any((p) => p.startsWith(word)));
        })
        .take(most)
        .toList();
  }
}
