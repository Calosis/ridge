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
