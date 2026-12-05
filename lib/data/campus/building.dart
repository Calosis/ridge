class Building {
  const Building({
    required this.name,
    required this.campus,
    required this.grid,
  });

  factory Building.fromJson(Map<String, dynamic> json) => Building(
    name: json['name'] as String,
    campus: json['campus'] as String,
    grid: json['grid'] as String,
  );

  final String name;
  final String campus;
  final String grid;

  String get id => 'building:$name:$campus';

  bool matches(String query) =>
      '$name $campus $grid'.toLowerCase().contains(query.toLowerCase());
}
