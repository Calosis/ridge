import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/data/study/mark_outlook.dart';
import 'package:ridge/data/study/mark_plan.dart';
import 'package:ridge/data/study/uct_marks.dart';

CoursePart part(
  String id,
  double? weight, {
  double? mark,
  List<double> marks = const [],
  int drop = 0,
  double? minimum,
  bool counts = true,
}) => CoursePart(
  id: id,
  name: id,
  weight: weight,
  marks: [
    for (final (index, value) in [?mark, ...marks].indexed)
      PlanMark(id: '$id$index', typed: value),
  ],
  dropLowest: drop,
  minimum: minimum,
  counts: counts,
);

MarkOutlook look(
  List<CoursePart> parts, {
  List<DpRequirement> dp = const [],
  Map<String, double?> released = const {},
}) => MarkOutlook(
  MarkPlan(id: 'p', code: 'CSC2002S', parts: parts, requirements: dp),
  released: released,
);

double needed(MarkOutlook outlook, num target) =>
    (outlook.need(target) as NeedMark).percent;

void main() {
  group('UCT classes', () {
    test('follow rule G26.1', () {
      expect(UctClass.of(75), UctClass.first);
      expect(UctClass.of(70), UctClass.upperSecond);
      expect(UctClass.of(60), UctClass.lowerSecond);
      expect(UctClass.of(50), UctClass.third);
      expect(UctClass.of(49.9), UctClass.fail);
      expect(UctClass.of(0), UctClass.fail);
      expect(uctTargets, [50, 60, 70, 75]);
    });

    test('a decimal is never rounded up into a class', () {
      expect(UctClass.of(74.96), UctClass.upperSecond);
      expect(estimateText(74.96), '74.9%');
      expect(estimateText(49.5), '49.5%');
      expect(estimateText(71.6), '72%');
      expect(estimateText(75.4), '75%');
      expect(estimateText(100), '100%');
    });

    test('binary crumbs do not cost a class', () {
      expect(UctClass.of(49.99999999), UctClass.third);
      expect(estimateText(49.99999999), '50%');
    });

    test('a needed mark is rounded up, and only when it must be', () {
      expect(neededWhole(62.01), 63);
      expect(neededWhole(62), 62);
      expect(neededWhole(62.0000000001), 62);
    });
  });

  test('percentages are read the way students type them', () {
    expect(readPercent('62'), 62);
    expect(readPercent(' 62,5 % '), 62.5);
    expect(readPercent('0'), 0);
    expect(readPercent('100'), 100);
    expect(readPercent('101'), isNull);
    expect(readPercent('-1'), isNull);
    expect(readPercent('NaN'), isNull);
    expect(readPercent('Infinity'), isNull);
    expect(readPercent('27/45'), isNull);
    expect(readPercent(''), isNull);
    expect(markText(62.5), '62.5%');
    expect(markText(60), '60%');
    expect(markText(66.666), '66.67%');
  });

  test('a mark can also be typed as points', () {
    expect(readMark('27/45'), closeTo(60, 1e-9));
    expect(readMark(' 13,5 / 20 '), closeTo(67.5, 1e-9));
    expect(readMark('62%'), 62);
    expect(readMark('46/45'), isNull);
    expect(readMark('5/0'), isNull);
    expect(readMark('/45'), isNull);
    expect(readMark('1/2/3'), isNull);
  });

  test('a weight in the name is only a suggestion when it is clear', () {
    expect(weightInName('Class test 1 (20%)'), 20);
    expect(weightInName('Essay 12,5 %'), 12.5);
    expect(weightInName('Class test 1'), isNull);
    expect(weightInName('Best 80% of 20%'), isNull);
    expect(weightInName('Bonus 100%'), isNull);
    expect(weightInName('0%'), isNull);
  });

  group('What do I need?', () {
    test('the mark so far, the forecast and the mark needed', () {
      final outlook = look([
        part('test', 20, mark: 60),
        part('work', 20, mark: 80),
        part('exam', 60),
      ]);
      expect(outlook.addsUp, isTrue);
      expect(outlook.soFar, closeTo(70, 1e-9));
      expect(outlook.earned, closeTo(28, 1e-9));
      expect(outlook.ahead, 60);
      expect(needed(outlook, 50), closeTo(22 / 60 * 100, 1e-9));
      expect(needed(outlook, 70), closeTo(70, 1e-9));
      expect(outlook.finish(rest: 70), closeTo(70, 1e-9));
      expect(outlook.finish(rest: 0, marks: {'exam': 50}), closeTo(58, 1e-9));
    });

    test('exactly reaching a target counts, whatever the binary says', () {
      final outlook = look([
        part('a', 33.3, mark: 50),
        part('b', 33.3, mark: 50),
        part('c', 33.4, mark: 50),
      ]);
      expect(outlook.settled, isTrue);
      expect(outlook.need(50), isA<NeedReached>());
      expect(outlook.need(60), isA<NeedOutOfReach>());
    });

    test('weights rounded to two decimals still make a whole', () {
      final outlook = look([
        for (final id in ['a', 'b', 'c']) part(id, 33.33, mark: 60),
      ]);
      expect(outlook.addsUp, isTrue);
      expect(outlook.settled, isTrue);
      expect(outlook.missing, 0);
      // 59.99 is what 99.99 parts of 60 make: the crumb must not cost the 60.
      expect(outlook.need(60), isA<NeedReached>());
    });

    test('a target already reached, before and after the last mark', () {
      final early = look([part('work', 60, mark: 90), part('exam', 40)]);
      expect((early.need(50) as NeedReached).settled, isFalse);
      final done = look([part('work', 100, mark: 90)]);
      expect((done.need(75) as NeedReached).settled, isTrue);
    });

    test('a target out of reach says what still is', () {
      final outlook = look([part('work', 60, mark: 30), part('exam', 40)]);
      final need = outlook.need(60) as NeedOutOfReach;
      expect(need.best, closeTo(58, 1e-9));
      expect(need.settled, isFalse);
      expect(needed(outlook, 50), closeTo(80, 1e-9));
    });

    test('full marks in the rest is still a possible answer', () {
      final outlook = look([part('work', 50, mark: 40), part('exam', 50)]);
      expect(needed(outlook, 70), closeTo(100, 1e-9));
    });

    test('without any mark everything is still to come', () {
      final outlook = look([part('work', 40), part('exam', 60)]);
      expect(outlook.soFar, isNull);
      expect(needed(outlook, 75), closeTo(75, 1e-9));
      expect(outlook.settled, isFalse);
    });

    test('several parts to come can each get their own what-if', () {
      final outlook = look([
        part('done', 20, mark: 50),
        part('essay', 30),
        part('exam', 50),
      ]);
      expect(outlook.pending.map((p) => p.part.id), ['essay', 'exam']);
      expect(
        outlook.finish(rest: 60, marks: {'essay': 80}),
        closeTo(10 + 24 + 30, 1e-9),
      );
      // A mark for a part that already has one changes nothing.
      expect(outlook.finish(rest: 60, marks: {'done': 100}), closeTo(58, 1e-9));
    });
  });

  group('weights that are not 100', () {
    test('what is missing counts as still to come', () {
      final outlook = look([part('a', 30, mark: 70), part('b', 30, mark: 50)]);
      expect(outlook.addsUp, isFalse);
      expect(outlook.missing, 40);
      expect(outlook.ahead, 40);
      expect(outlook.settled, isFalse);
      expect(outlook.pending, isEmpty);
      expect(needed(outlook, 50), closeTo(35, 1e-9));
      expect(outlook.finish(rest: 100), closeTo(76, 1e-9));
    });

    test('too much is scaled down to shares, and says so', () {
      final outlook = look([
        part('a', 60, mark: 60),
        part('b', 60, mark: 80),
        part('exam', 80),
      ]);
      expect(outlook.over, isTrue);
      expect(outlook.missing, 0);
      expect(outlook.ahead, closeTo(40, 1e-9));
      expect(outlook.earned, closeTo(42, 1e-9));
      expect(outlook.best, closeTo(82, 1e-9));
    });

    test('a part without a weight is left out and named', () {
      final outlook = look([
        part('a', 50, mark: 70),
        part('b', null, mark: 10),
      ]);
      expect(outlook.unweighted.single.part.id, 'b');
      expect(outlook.soFar, 70);
    });

    test('no weights at all is no estimate', () {
      final outlook = look([part('a', null, mark: 70)]);
      expect(outlook.ready, isFalse);
      expect(outlook.soFar, isNull);
      expect(look([]).ready, isFalse);
    });
  });

  group('parts made of several marks', () {
    test('the lowest are dropped', () {
      final outlook = look([
        part('quizzes', 40, marks: [20, 80, 70, 60], drop: 1),
        part('exam', 60),
      ]);
      final quizzes = outlook.parts.first;
      expect(quizzes.mark, closeTo(70, 1e-9));
      expect(quizzes.dropped, 1);
      expect(quizzes.counted, 3);
    });

    test('one mark always counts', () {
      final outlook = look([
        part('tests', 100, marks: [40, 60], drop: 5),
      ]);
      expect(outlook.parts.single.mark, 60);
      expect(outlook.parts.single.dropped, 1);
    });

    test('a dropped part has no weight and no minimum', () {
      final outlook = look([
        part('old test', 20, mark: 10, minimum: 40, counts: false),
        part('exam', 100),
      ]);
      expect(outlook.addsUp, isTrue);
      expect(outlook.soFar, isNull);
      expect(outlook.belowMinimum, isEmpty);
      expect(outlook.unweighted, isEmpty);
    });
  });

  group('minimum marks', () {
    test('a minimum can ask for more than the target', () {
      final outlook = look([
        part('work', 50, mark: 80),
        part('exam', 50, minimum: 45),
      ]);
      expect(needed(outlook, 50), closeTo(20, 1e-9));
      expect(outlook.heldByMinimum(50).single.part.id, 'exam');
      expect(outlook.heldByMinimum(70), isEmpty);
    });

    test('and stands when the target is already reached', () {
      final outlook = look([
        part('work', 70, mark: 80),
        part('exam', 30, minimum: 40),
      ]);
      expect(outlook.need(50), isA<NeedReached>());
      expect(outlook.heldByMinimum(50), hasLength(1));
    });

    test('a mark below its minimum is named, one at it is not', () {
      final outlook = look([
        part('test', 50, mark: 39.99, minimum: 40),
        part('essay', 50, mark: 40, minimum: 40),
      ]);
      expect(outlook.belowMinimum.single.part.id, 'test');
    });
  });

  group('marks from Amathuba', () {
    CoursePart linked(double weight, {double? typed}) => CoursePart(
      id: 'test',
      name: 'Class test',
      weight: weight,
      marks: [PlanMark(id: 'm', gradeId: 'g1', typed: typed)],
    );

    test('are read from the release, and say where they came from', () {
      final outlook = look([linked(100)], released: {'g1': 64});
      expect(outlook.parts.single.mark, 64);
      expect(outlook.parts.single.origin, MarkOrigin.amathuba);
    });

    test('a typed mark replaces a released one', () {
      final outlook = look([linked(100, typed: 70)], released: {'g1': 64});
      expect(outlook.parts.single.mark, 70);
      expect(outlook.parts.single.origin, MarkOrigin.typed);
    });

    test('nothing is estimated while one is not loaded', () {
      final outlook = look([linked(40), part('exam', 60)]);
      expect(outlook.waiting, isTrue);
      expect(outlook.ready, isFalse);
    });

    test('one released without a percentage is still to come', () {
      final outlook = look([linked(100)], released: {'g1': null});
      expect(outlook.waiting, isFalse);
      expect(outlook.pending, hasLength(1));
    });

    test('only the link is saved', () {
      final json = MarkPlan(
        id: 'p',
        amathubaId: '7',
        parts: [linked(40)],
      ).toJson();
      final mark = ((json['parts'] as List).single as Map)['marks'] as List;
      expect(mark.single, {'id': 'm', 'grade': 'g1'});
      expect(MarkPlan.fromJson(json).parts.single.marks.single.gradeId, 'g1');
    });
  });

  group('DP requirements', () {
    DpOutlook dp(List<CoursePart> parts, double minimum, List<String> of) =>
        look(
          parts,
          dp: [DpRequirement(id: 'd', minimum: minimum, partIds: of)],
        ).requirements.single;

    test('an average across parts, by their weight', () {
      final parts = [
        part('tests', 30, mark: 30),
        part('essay', 10),
        part('exam', 60),
      ];
      final open = dp(parts, 40, ['tests', 'essay']);
      expect(open.standing, DpStanding.open);
      expect(open.average, 30);
      expect(open.needed, closeTo(70, 1e-9));
      expect(dp(parts, 60, ['tests', 'essay']).standing, DpStanding.outOfReach);
      expect(dp(parts, 28, ['tests', 'essay']).standing, DpStanding.onTrack);
      expect(dp(parts, 20, ['tests', 'essay']).standing, DpStanding.met);
      expect(dp(parts, 30, ['tests']).standing, DpStanding.met);
      expect(dp(parts, 31, ['tests']).standing, DpStanding.outOfReach);
    });

    test('says nothing when weights or parts are missing', () {
      final parts = [part('a', null, mark: 50), part('b', 20, mark: 50)];
      expect(dp(parts, 40, ['a', 'b']).standing, DpStanding.unknown);
      expect(dp(parts, 40, ['a']).standing, DpStanding.met);
      expect(dp(parts, 40, []).standing, DpStanding.unknown);
    });

    test('something else is ticked off by the student', () {
      const rule = DpRequirement(id: 'd', text: 'Hand in every practical');
      expect(
        look([], dp: [rule]).requirements.single.standing,
        DpStanding.open,
      );
      expect(
        look([], dp: [rule.withMet(true)]).requirements.single.standing,
        DpStanding.met,
      );
    });

    test('removing a part keeps a requirement about the others', () {
      final plan = MarkPlan(
        id: 'p',
        parts: [part('a', 10), part('b', 10)],
        requirements: const [
          DpRequirement(id: 'both', minimum: 40, partIds: ['a', 'b']),
          DpRequirement(id: 'one', minimum: 40, partIds: ['a']),
          DpRequirement(id: 'words', text: 'Attend'),
        ],
      ).withoutPart('a');
      expect(plan.requirements.map((rule) => rule.id), ['both', 'words']);
      expect(plan.requirements.first.partIds, ['b']);
    });
  });

  test('a plan survives being saved, and damaged values do not break it', () {
    final plan = MarkPlan(
      id: 'p',
      code: 'STA2020S',
      title: 'Applied Statistics',
      target: 70,
      parts: [
        part('tests', 12.5, marks: [61.25, 70], drop: 1, minimum: 40),
        part('old', 5, counts: false),
      ],
      requirements: const [
        DpRequirement(id: 'd', minimum: 35, partIds: ['tests']),
        DpRequirement(id: 'e', text: 'Attend', met: true),
      ],
    );
    expect(MarkPlan.fromJson(plan.toJson()).toJson(), plan.toJson());
    final odd = MarkPlan.fromJson({
      'id': 4,
      'parts': [
        {'id': 'a', 'name': 'Test', 'weight': 'lots', 'marks': 'none'},
        'nonsense',
      ],
      'target': null,
    });
    expect(odd.parts.single.weight, isNull);
    expect(odd.target, 50);
  });
}
