import 'package:flutter_test/flutter_test.dart';
import 'package:ridge/core/course_names.dart';

void main() {
  test('A name is found by any spelling of the code, Amathuba first', () {
    final names = CourseNames()
      ..fromExams({'CSC2002S': 'Computer Science 2002', 'MAM2000W': 'Maths 2'})
      ..fromAmathuba({'CSC2002S_2026': 'Computer Science 2B'});
    addTearDown(names.dispose);
    expect(names.nameOf('CSC2002S'), 'Computer Science 2B');
    expect(names.nameOf('csc2002s 2026'), 'Computer Science 2B');
    expect(names.nameOf('MAM2000W'), 'Maths 2');
    expect(names.nameOf('PHI1024F'), isNull);
    expect(names.nameOf(''), isNull);
  });

  test('A name that is only a code, or nothing, is no name', () {
    final names = CourseNames()
      ..fromAmathuba({
        'CSC2002S': 'CSC2002S',
        'MAM2000W': '  ',
        'SCI_a173cce5': 'Orientation',
      });
    addTearDown(names.dispose);
    expect(names.nameOf('CSC2002S'), isNull);
    expect(names.nameOf('MAM2000W'), isNull);
    expect(names.nameOf('SCI_a173cce5'), isNull);
  });

  test('It only speaks up when something changed, and forgets on sign-out', () {
    var changes = 0;
    final names = CourseNames()..addListener(() => changes++);
    addTearDown(names.dispose);
    names
      ..clear()
      ..fromAmathuba({'CSC2002S': 'Computer Science 2B'})
      ..fromAmathuba({'CSC2002S': 'Computer Science 2B'});
    expect(changes, 1);
    names.clear();
    expect(changes, 2);
    expect(names.nameOf('CSC2002S'), isNull);
  });
}
