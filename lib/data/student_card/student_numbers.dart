/// The two numbers UCT gives every student.
///
/// UCT's own pages use several names for them:
/// * The student number is also the "campus ID" and the "user ID", in the form
///   XXXYYY001. It signs in to PeopleSoft as well, and it is the reference for
///   a payment. (icts.uct.ac.za "Welcome to UCT 2026", uct.ac.za "Requesting a
///   proof of registration" and "Payment methods", checked 22 December 2026.)
/// * The PeopleSoft ID is the "EmplID" on forms and `EMPLID` in replies. UCT's
///   School of Education writes "The Emplid number is your PeopleSoft number
///   (also found on the UCT student card)", and Student Systems Support's
///   guide for supervisors shows it with seven digits next to the campus ID.
///   (humanities.uct.ac.za FAQs for current PGCE students, uct.ac.za MOU and
///   PPA supervisor guide 2025, checked 22 December 2026.)
enum StudentNumber {
  student,
  peopleSoft;

  static final _student = RegExp(r'^[A-Z]{6}\d{3}$');
  static final _peopleSoft = RegExp(r'^\d{7}$');

  /// What [value] is by its form alone, wherever it came from. Null when it
  /// looks like neither, such as a staff number of eight digits.
  static StudentNumber? of(String value) {
    final text = tidy(value);
    if (_student.hasMatch(text)) return student;
    if (_peopleSoft.hasMatch(text)) return peopleSoft;
    return null;
  }

  /// What a value that UCT calls `EMPLID` is. The field says PeopleSoft ID, so
  /// digits are one even when their number is [unusual]. Should UCT put the
  /// student number there, it is called that. Null when it is neither. The fee
  /// page and the student card both ask this, so they never disagree.
  static StudentNumber? ofEmplId(String value) =>
      values.where((number) => number.accepts(value)).firstOrNull;

  /// [value] without spaces, in capitals, the way UCT writes it.
  static String tidy(String value) =>
      value.replaceAll(RegExp(r'\s'), '').toUpperCase();

  /// Whether the student may enter [value] as this number.
  ///
  /// UCT publishes the form of the student number, so anything else is a
  /// mistake. It does not publish the length of a PeopleSoft ID, so there a
  /// different length is [unusual] and still accepted.
  bool accepts(String value) => switch (this) {
    student => _student.hasMatch(tidy(value)),
    peopleSoft => RegExp(r'^\d{5,9}$').hasMatch(tidy(value)),
  };

  bool unusual(String value) => accepts(value) && of(value) != this;

  /// The student number in an [address] at UCT's student domain, such as
  /// XMPTHA001@myuct.ac.za. Null for every other address.
  static String? inStudentMail(String address) {
    final [account, ...host] = address.trim().split('@');
    return host.length == 1 &&
            host.single.toLowerCase() == 'myuct.ac.za' &&
            of(account) == student
        ? tidy(account)
        : null;
  }
}

/// Where Ridge learnt a number.
enum NumberSource {
  /// `EMPLID` in the student's own fee account.
  fees,

  /// The student's own UCT session.
  session,

  /// The address of the student's own UCT mailbox.
  mail,

  /// The username of the student's own Amathuba account.
  amathuba,

  /// The student entered it, or picked it from two that differ.
  student,
}

/// What is known about one of the numbers.
class NumberFacts {
  const NumberFacts({
    this.reported = const {},
    this.own,
    this.settled = const {},
  });

  factory NumberFacts.fromJson(StudentNumber kind, Object? json) {
    if (json is! Map) return const NumberFacts();
    final reported = json['reported'], own = json['own'];
    final settled = json['settled'];
    // For a day Ridge asked whether CampusM's number is the PeopleSoft ID, and
    // marked a yes as `matched`. It is not, so that answer does not count.
    final typed = own is String && json['matched'] != true && kind.accepts(own);
    return NumberFacts(
      reported: {
        if (reported is Map)
          for (final source in _official)
            if (reported[source.name] case final String value
                when kind.accepts(value))
              source: value,
      },
      own: typed ? own : null,
      settled: {if (settled is List) ...settled.whereType<String>()},
    );
  }

  static const _official = [
    NumberSource.fees,
    NumberSource.session,
    NumberSource.mail,
    NumberSource.amathuba,
  ];

  /// What UCT's services say, each on its own.
  final Map<NumberSource, String> reported;

  /// What the student entered or picked.
  final String? own;

  /// The reported numbers the student had in front of them when they chose
  /// [own]. A new one opens the question again.
  final Set<String> settled;

  /// The number, when there is no doubt about it.
  String? get value {
    if (disputed) return null;
    return own ?? reported.values.firstOrNull;
  }

  /// Sources differ, so none of them is shown as the student's number.
  bool get disputed {
    final values = reported.values.toSet();
    if (own case final own?) {
      return !settled.containsAll(values.difference({own}));
    }
    return values.length > 1;
  }

  /// Every number that was put forward, each with who says so.
  Map<String, Set<NumberSource>> get candidates {
    final found = <String, Set<NumberSource>>{};
    for (final MapEntry(key: source, value: number) in reported.entries) {
      (found[number] ??= {}).add(source);
    }
    if (own case final own?) (found[own] ??= {}).add(NumberSource.student);
    return found;
  }

  /// Who vouches for [value]. UCT comes before the student.
  NumberSource? get source {
    final value = this.value;
    if (value == null) return null;
    return reported.keys
            .where((source) => reported[source] == value)
            .firstOrNull ??
        NumberSource.student;
  }

  bool get isEmpty => reported.isEmpty && own == null;

  NumberFacts report(Map<NumberSource, String> found) => NumberFacts(
    reported: {...reported, ...found},
    own: own,
    settled: settled,
  );

  /// The student says it is [number]. Null takes their answer back.
  NumberFacts choose(String? number) => NumberFacts(
    reported: reported,
    own: number,
    settled: number == null ? const {} : reported.values.toSet(),
  );

  /// Without anything that came from UCT.
  NumberFacts get onlyOwn => NumberFacts(own: own);

  Map<String, dynamic> toJson() => {
    if (reported.isNotEmpty)
      'reported': {
        for (final MapEntry(:key, :value) in reported.entries) key.name: value,
      },
    'own': ?own,

    if (settled.isNotEmpty) 'settled': [...settled],
  };
}
