import '../data/study/uct_marks.dart';

/// The class of a course mark, in short. The edges and their official source
/// are in [UctClass].
String resultBand(double grade) => switch (UctClass.of(grade)) {
  UctClass.first => 'First',
  UctClass.upperSecond => 'Upper second',
  UctClass.lowerSecond => 'Lower second',
  UctClass.third => 'Third',
  UctClass.fail => 'Fail',
};

double? numericGrade(String grade) =>
    double.tryParse(grade.replaceAll('%', '').trim());
