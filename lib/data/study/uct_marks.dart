/// How UCT classifies a percentage, from rule G26.1 of its General Rules:
/// "Results are classified and published as follows in all courses for bachelor
/// and honours degrees and for diplomas and certificates."
///
/// Sources, read in December 2026:
/// - General Rules and Policies 2026 (Handbook 3), rules G26.1 and GB9:
///   https://degree.uct.ac.za/sites/default/files/media/documents/uct_ac_za/49/2026-handbook-3.pdf
/// - Explanation of codes and symbols used:
///   https://www.uct.ac.za/sites/default/files/media/documents/Explanation%20of%20Codes%20and%20Symbols%20Used.pdf
///
/// Neither says how a decimal is rounded, so Ridge never rounds up into a
/// class. Minimum marks and duly performed (DP) requirements are set per course
/// and are not here: the student enters them.
enum UctClass {
  first(75, 'First Class'),
  upperSecond(70, 'Second Class (Division One)'),
  lowerSecond(60, 'Second Class (Division Two)'),
  third(50, 'Third Class'),
  fail(0, 'Fail');

  const UctClass(this.from, this.label);

  /// The lowest percentage in this class.
  final int from;
  final String label;

  static UctClass of(double percent) =>
      values.firstWhere((c) => reaches(percent, c.from), orElse: () => fail);
}

/// The marks a student can aim for: the lower edge of each class.
const uctTargets = [50, 60, 70, 75];

/// Absorbs binary rounding, so that 14 of 20 plus 36 of 80 is 50 and not
/// 49.999999. Far smaller than any mark.
const _slack = 1e-6;

/// Whether [percent] is at least [target].
bool reaches(double percent, num target) => percent >= target - _slack;

/// An estimate as a whole number, unless rounding would lift it into a class it
/// has not reached. 71.6 reads "72%" and 74.6 stays "74.6%".
String estimateText(double percent) {
  final whole = percent.roundToDouble();
  final lifted = uctTargets.any(
    (edge) => !reaches(percent, edge) && whole >= edge,
  );
  if (!lifted) return '${whole.toInt()}%';
  return '${((percent * 10 + _slack).floorToDouble() / 10).toStringAsFixed(1)}%';
}

/// The mark to aim for. Always rounded up, so that it is enough.
int neededWhole(double percent) => (percent - _slack).ceil();

/// A mark as it was given: at most two decimals, and none when it is whole.
String markText(double percent) {
  final text = percent.toStringAsFixed(2);
  return '${text.replaceFirst(RegExp(r'\.?0+$'), '')}%';
}

/// Reads "62", "62,5" or "62.5 %". Null when it is not a number from 0 to 100.
double? readPercent(String text) {
  final value = double.tryParse(
    text.replaceAll('%', '').replaceAll(',', '.').trim(),
  );
  return value == null || !value.isFinite || value < 0 || value > 100
      ? null
      : value;
}

/// Reads a mark the way students get them: "62%", "62,5" or "27/45".
double? readMark(String text) {
  final points = text.split('/');
  if (points.length != 2) return readPercent(text);
  double? number(String text) =>
      double.tryParse(text.replaceAll(',', '.').trim());
  final scored = number(points[0]), possible = number(points[1]);
  if (scored == null || possible == null || !(possible > 0)) return null;
  return readPercent('${scored / possible * 100}');
}
