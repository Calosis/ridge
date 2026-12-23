class Building {
  const Building({
    required this.name,
    required this.campus,
    required this.grid,
  });

  final String name;
  final String campus;
  final String grid;

  String get id => 'building:$name:$campus';

  bool matches(String query) =>
      '$name $campus $grid'.toLowerCase().contains(query.toLowerCase());
}
