class AmathubaActivity {
  AmathubaActivity.fromJson(Map<String, dynamic> json)
    : id = json['id'] as String,
      completed = json['completed'] == true,
      due = DateTime.tryParse(json['dueDate'] as String? ?? ''),
      title =
          (json['source'] as Map?)?['name'] as String? ?? 'Untitled activity',
      course = _organization(json)?['name'] as String? ?? '',
      url = (json['source'] as Map?)?['url'] as String?,
      courseId = _organization(json)?['id'] as String? ?? '';

  final String id;
  final String title;
  final String course;
  final String courseId;
  final bool completed;
  final DateTime? due;
  final String? url;

  static Map? _organization(Map<String, dynamic> activity) =>
      (activity['source'] as Map?)?['organization'] as Map?;
}

/// Deadlines that Amathuba gave at [readAt], when Ridge ran before.
class RememberedWork {
  const RememberedWork(this.items, this.readAt);

  final List<AmathubaActivity> items;
  final DateTime readAt;

  /// Without what is past its time: the student may have handed it in since.
  /// Null when nothing is left, which never means that nothing is due.
  RememberedWork? stillTrue(DateTime now) {
    final left = [
      for (final item in items)
        if (item.due case final due? when !item.completed)
          if (due.isAfter(now)) item,
    ];
    return left.isEmpty ? null : RememberedWork(left, readAt);
  }
}
