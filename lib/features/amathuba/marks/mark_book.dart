import '../../../data/amathuba/amathuba_learning.dart';
import '../../../data/study/mark_outlook.dart';
import '../../../data/study/mark_plan.dart';

/// When Amathuba announced a mark, and whether the student has seen that.
typedef MarkNews = ({DateTime? date, bool fresh});

/// One released mark, with what is known about it from elsewhere.
class BookMark {
  const BookMark(this.grade, {this.news, this.part});

  final AmathubaGrade grade;

  /// Null when the announcement is too old for the phone to have it.
  final MarkNews? news;

  /// The part of the course it counts in, once the student has said so.
  final PartOutlook? part;

  String get id => grade.id;
  double? get percentage => grade.percentage;
  DateTime? get date => news?.date;
  bool get fresh => news?.fresh ?? false;

  /// Its own share of the final mark. Null when it shares that of its part
  /// with other marks, or when nobody knows it.
  double? get weight => switch (part) {
    final part? when part.part.counts && part.part.marks.length == 1 =>
      part.part.weight,
    _ => null,
  };
}

/// The marks of one course, and what they add up to when that is known.
///
/// Amathuba gives a name, a value and feedback for each mark. It doesn't say
/// what a mark counts, or what else is to come. Both are only known from the
/// weights that the student typed in for "What do I need?", so without them
/// there is no mark for the course here.
class MarkBook {
  MarkBook(
    List<AmathubaGrade> grades, {
    MarkPlan? plan,
    Map<String, MarkNews> news = const {},
  }) : outlook = switch (plan) {
         null => null,
         final plan => switch (MarkOutlook(
           plan,
           released: {for (final grade in grades) grade.id: grade.percentage},
         )) {
           final outlook when outlook.ready => outlook,
           _ => null,
         },
       } {
    final parts = {
      for (final part in outlook?.parts ?? const <PartOutlook>[])
        for (final mark in part.part.marks) ?mark.gradeId: part,
    };
    marks = [
      for (final grade in grades)
        BookMark(grade, news: news[grade.id], part: parts[grade.id]),
    ];
  }

  /// In the order in which Amathuba lists them.
  late final List<BookMark> marks;

  /// Null until the student has typed in weights, and while a mark that they
  /// linked is missing.
  final MarkOutlook? outlook;

  /// Those that have a percentage, and with that a height.
  late final List<BookMark> numbers = [
    for (final mark in marks)
      if (mark.percentage != null) mark,
  ];

  /// The one that was announced last.
  late final BookMark? newest = marks
      .where((mark) => mark.date != null)
      .fold<BookMark?>(
        null,
        (last, mark) =>
            last == null || mark.date!.isAfter(last.date!) ? mark : last,
      );

  /// The newest that the student hasn't seen.
  BookMark? get fresh => switch (newest) {
    final mark? when mark.fresh => mark,
    _ => null,
  };

  /// Up to [count] marks to look at next to each other, and what they are.
  ///
  /// The latest, if it is known when each of them was announced. A mark without
  /// a date is older than the news on the phone. If fewer have a date there is
  /// no telling, and it is the last ones in the order of Amathuba, with the new
  /// one if there is one.
  ({List<BookMark> marks, String title}) pick(int count) {
    final few = count < numbers.length ? count : numbers.length;
    final number = switch (few) {
      1 => 'one',
      2 => 'two',
      3 => 'three',
      4 => 'four',
      5 => 'five',
      _ => '$few',
    };
    final dated = [
      for (final mark in numbers)
        if (mark.date != null) mark,
    ];
    if (dated.length >= few) {
      dated.sort((a, b) => a.date!.compareTo(b.date!));
      final latest = dated.sublist(dated.length - few);
      if (few == numbers.length) {
        return (marks: latest, title: _all(few, number));
      }
      // A later one can be a word, such as "Complete".
      final skipped = marks.any(
        (mark) =>
            mark.percentage == null &&
            (mark.date?.isAfter(latest.first.date!) ?? false),
      );
      return (
        marks: latest,
        title: [
          'Your latest',
          if (few > 1) number,
          if (skipped) 'with a number',
        ].join(' '),
      );
    }
    final last = numbers.sublist(numbers.length - few);
    if (few == numbers.length) return (marks: last, title: _all(few, number));
    final news = fresh;
    if (news?.percentage == null || last.contains(news)) {
      return (marks: last, title: 'The last $number on the list');
    }
    return (
      marks: [news!, ...last.skip(1)],
      title: few == 2
          ? 'Your new mark and the last on the list'
          : 'Your new mark and the last ${few == 3 ? 'two' : few - 1} on the list',
    );
  }

  String _all(int few, String number) => few == marks.length
      ? 'Your $number ${few == 1 ? 'mark' : 'marks'}'
      : 'The $number with a number';

  /// The marks that [average] is made of: "4 marks", or "2 of your 4 marks" when
  /// some have no number.
  String get counted => switch (average?.included ?? 0) {
    final some when some < marks.length =>
      '$some of your ${marks.length} marks',
    1 => 'one mark',
    final all => '$all marks',
  };

  /// The plain mean of the marks that have a percentage. It is never called a
  /// course mark.
  late final ({double value, int included})? average = unweightedAverage([
    for (final mark in marks) mark.grade,
  ]);
}

/// The plain mean of the marks that have a percentage. Amathuba does not say
/// what each one counts, so this is never called a course mark.
({double value, int included})? unweightedAverage(List<AmathubaGrade> grades) {
  final marks = grades.map((grade) => grade.percentage).nonNulls.toList();
  return marks.isEmpty
      ? null
      : (
          value: marks.fold(0.0, (sum, mark) => sum + mark / marks.length),
          included: marks.length,
        );
}

/// "78%" or "66.7%".
String percentText(double value) =>
    '${value.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '')}%';
