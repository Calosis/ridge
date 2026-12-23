/// What a student entered about how a course is marked. Plain values: the
/// arithmetic is in `mark_outlook.dart`.
library;

double? _number(Object? value) =>
    value is num && value.isFinite ? value.toDouble() : null;

List<Map<String, dynamic>> _maps(Object? value) => [
  for (final item in value is List ? value : const [])
    if (item is Map) Map<String, dynamic>.from(item),
];

/// One mark inside a part: a released Amathuba mark, a typed one, or both.
///
/// Only the link to an Amathuba mark is ever stored. Its value is read again
/// from Amathuba, so released marks are not copied to the device.
class PlanMark {
  const PlanMark({required this.id, this.name = '', this.typed, this.gradeId});

  factory PlanMark.fromJson(Map<String, dynamic> json) => PlanMark(
    id: '${json['id']}',
    name: json['name'] as String? ?? '',
    typed: _number(json['typed']),
    gradeId: json['grade'] as String?,
  );

  final String id;
  final String name;

  /// A percentage the student typed. It replaces the one from Amathuba.
  final double? typed;
  final String? gradeId;

  PlanMark withTyped(double? value) =>
      PlanMark(id: id, name: name, typed: value, gradeId: gradeId);

  Map<String, dynamic> toJson() => {
    'id': id,
    if (name.isNotEmpty) 'name': name,
    'typed': ?typed,
    'grade': ?gradeId,
  };
}

/// A part of the course that counts, such as "Class tests, 20%".
class CoursePart {
  const CoursePart({
    required this.id,
    required this.name,
    this.weight,
    this.marks = const [],
    this.dropLowest = 0,
    this.minimum,
    this.counts = true,
  });

  factory CoursePart.fromJson(Map<String, dynamic> json) => CoursePart(
    id: '${json['id']}',
    name: json['name'] as String? ?? '',
    weight: _number(json['weight']),
    marks: _maps(json['marks']).map(PlanMark.fromJson).toList(),
    dropLowest: _number(json['drop'])?.toInt() ?? 0,
    minimum: _number(json['minimum']),
    counts: json['counts'] != false,
  );

  final String id;
  final String name;

  /// Its share of the final mark, in percent. Null until the student says so.
  final double? weight;

  /// The marks it is made of, each counting the same.
  final List<PlanMark> marks;

  /// How many of the lowest [marks] do not count.
  final int dropLowest;

  /// The lowest mark allowed for this part, where the course has one.
  final double? minimum;

  /// False for something that was dropped or was only practice.
  final bool counts;

  CoursePart copyWith({
    String? name,
    double? Function()? weight,
    List<PlanMark>? marks,
    int? dropLowest,
    double? Function()? minimum,
    bool? counts,
  }) => CoursePart(
    id: id,
    name: name ?? this.name,
    weight: weight == null ? this.weight : weight(),
    marks: marks ?? this.marks,
    dropLowest: dropLowest ?? this.dropLowest,
    minimum: minimum == null ? this.minimum : minimum(),
    counts: counts ?? this.counts,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'weight': ?weight,
    if (marks.isNotEmpty) 'marks': [for (final mark in marks) mark.toJson()],
    if (dropLowest > 0) 'drop': dropLowest,
    'minimum': ?minimum,
    if (!counts) 'counts': false,
  };
}

/// Something a student must do to be allowed into the exam. Set by the course,
/// typed in by the student: either a mark across some parts, or their own words
/// that they tick off.
class DpRequirement {
  const DpRequirement({
    required this.id,
    this.text = '',
    this.minimum,
    this.partIds = const [],
    this.met = false,
  });

  factory DpRequirement.fromJson(Map<String, dynamic> json) => DpRequirement(
    id: '${json['id']}',
    text: json['text'] as String? ?? '',
    minimum: _number(json['minimum']),
    partIds: [
      for (final id in json['parts'] is List ? json['parts'] as List : const [])
        '$id',
    ],
    met: json['met'] == true,
  );

  final String id;
  final String text;

  /// The lowest average across [partIds]. Null for one that is ticked off.
  final double? minimum;
  final List<String> partIds;
  final bool met;

  DpRequirement withMet(bool value) => DpRequirement(
    id: id,
    text: text,
    minimum: minimum,
    partIds: partIds,
    met: value,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    if (text.isNotEmpty) 'text': text,
    'minimum': ?minimum,
    if (partIds.isNotEmpty) 'parts': partIds,
    if (met) 'met': true,
  };
}

/// One course as the student described it.
class MarkPlan {
  const MarkPlan({
    required this.id,
    this.amathubaId,
    this.code = '',
    this.title = '',
    this.parts = const [],
    this.requirements = const [],
    this.target = 50,
  });

  factory MarkPlan.fromJson(Map<String, dynamic> json) => MarkPlan(
    id: '${json['id']}',
    amathubaId: json['amathuba'] as String?,
    code: json['code'] as String? ?? '',
    title: json['title'] as String? ?? '',
    parts: _maps(json['parts']).map(CoursePart.fromJson).toList(),
    requirements: _maps(json['dp']).map(DpRequirement.fromJson).toList(),
    target: _number(json['target'])?.toInt() ?? 50,
  );

  final String id;

  /// The course's id in Amathuba. Null for a course that was typed in.
  final String? amathubaId;
  final String code;
  final String title;
  final List<CoursePart> parts;
  final List<DpRequirement> requirements;
  final int target;

  /// What to call it, and what its colour is chosen by.
  String get name => title.isEmpty ? code : title;
  String get seed => code.isEmpty ? title : code;

  MarkPlan copyWith({
    String? amathubaId,
    String? code,
    String? title,
    List<CoursePart>? parts,
    List<DpRequirement>? requirements,
    int? target,
  }) => MarkPlan(
    id: id,
    amathubaId: amathubaId ?? this.amathubaId,
    code: code ?? this.code,
    title: title ?? this.title,
    parts: parts ?? this.parts,
    requirements: requirements ?? this.requirements,
    target: target ?? this.target,
  );

  MarkPlan withPart(CoursePart part) {
    final known = parts.any((p) => p.id == part.id);
    return copyWith(
      parts: known
          ? [for (final p in parts) p.id == part.id ? part : p]
          : [...parts, part],
    );
  }

  /// A requirement that named the part keeps its other parts.
  MarkPlan withoutPart(String id) => copyWith(
    parts: [
      for (final part in parts)
        if (part.id != id) part,
    ],
    requirements: [
      for (final rule in requirements)
        if (rule.minimum == null || !rule.partIds.contains(id))
          rule
        else if (rule.partIds.length > 1)
          DpRequirement(
            id: rule.id,
            text: rule.text,
            minimum: rule.minimum,
            partIds: [
              for (final part in rule.partIds)
                if (part != id) part,
            ],
          ),
    ],
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'amathuba': ?amathubaId,
    if (code.isNotEmpty) 'code': code,
    if (title.isNotEmpty) 'title': title,
    'parts': [for (final part in parts) part.toJson()],
    if (requirements.isNotEmpty)
      'dp': [for (final rule in requirements) rule.toJson()],
    'target': target,
  };
}

/// A weight written into the name of an Amathuba mark, such as
/// "Class test 1 (20%)". A suggestion for the student, never used by itself.
double? weightInName(String name) {
  final found = RegExp(r'(?<![\d.,])(\d{1,2}(?:[.,]\d+)?)\s*%')
      .allMatches(name)
      .toList();
  if (found.length != 1) return null;
  final value = double.parse(found.single[1]!.replaceAll(',', '.'));
  return value > 0 ? value : null;
}
