/// UCT's campuses, in the order of its own list of maps.
///
/// The names, and the middles of the last four, are from
/// https://uct.ac.za/contacts-maps/campus-maps, read on 22 December 2026. That
/// page has one map for the first three, so [upper] is Sarah Baartman Hall and
/// [middle] the law building.
enum Campus {
  upper('Upper Campus', null, -33.9576, 18.4607),
  middle('Middle Campus', null, -33.9576, 18.4651),
  lower('Lower Campus', null, -33.9569, 18.4688),
  health(
    'Health Sciences Campus',
    'Medical campus, Observatory',
    -33.9418,
    18.4623,
  ),
  hiddingh('Hiddingh Campus', 'Gardens', -33.9299, 18.4145),
  breakwater(
    'Breakwater Campus',
    'Business school, Waterfront',
    -33.9068,
    18.4186,
  );

  const Campus(this.title, this.place, this.latitude, this.longitude);

  final String title;

  /// What else it is called, and where it is when that is not Rondebosch.
  final String? place;
  final double latitude;
  final double longitude;
}
