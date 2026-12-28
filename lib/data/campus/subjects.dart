/// What a course at UCT is about, as far as its code tells.
///
/// "CSC2001F" is Computer Science: the three letters are the department that
/// gives the course. Letters that say nothing about the subject have none, such
/// as those of a whole faculty (DOC, DOH, END). Neither has the study of
/// religions (REL), because every picture for it would favour one of them.
enum Subject {
  computing(3),
  informationSystems(2),
  mathematics(3),
  statistics(3),
  physics(2),
  astronomy(1),
  chemistry(2),
  biology(2),
  cells(1),
  geography(1),
  geology(1),
  oceans(1),
  archaeology(1),
  health(3),
  psychology(2),
  accounting(2),
  economics(2),
  finance(2),
  management(2),
  law(3),
  mechanicalEngineering(1),
  civilEngineering(1),
  electricalEngineering(1),
  chemicalEngineering(1),
  construction(1),
  architecture(1),
  languages(2),
  history(1),
  politics(1),
  society(1),
  philosophy(1),
  education(1),
  libraries(1),
  art(1),
  music(2),
  stage(1),
  media(1);

  const Subject(this.variants);

  /// How many pictures there are of it, for a list with several.
  final int variants;

  /// Checked in the lists of letter codes and the course descriptions of UCT's
  /// own handbooks, https://uct.ac.za/students/study-uct-handbooks/handbooks:
  /// Commerce 6a, Engineering 7a, Health Sciences 8a and 8b, Humanities 9a and
  /// 9b, Law 10 and Science 11. Those of 2020 have the codes that only older
  /// results still carry: AXL, DRM and LAB.
  static const _departments = {
    'CSC': computing,
    'INF': informationSystems,
    'MAM': mathematics,
    'STA': statistics,
    'PHY': physics,
    'AST': astronomy,
    'CEM': chemistry,
    'BIO': biology,
    // Molecular and cell biology, and integrative biomedical sciences.
    'MCB': cells,
    'IBS': cells,
    'EGS': geography,
    'GEO': geology,
    'SEA': oceans,
    'AGE': archaeology,
    // Human biology, pathology, and the departments of the hospital.
    'AAE': health,
    'AHS': health,
    'CHM': health,
    'DOM': health,
    'FCE': health,
    'HSE': health,
    'HUB': health,
    'LAB': health,
    'MDN': health,
    'OBS': health,
    'PED': health,
    'PPH': health,
    'PTY': health,
    'RAY': health,
    // Psychology, and psychiatry.
    'PSY': psychology,
    'PRY': psychology,
    'ACC': accounting,
    'ECO': economics,
    // Finance and tax.
    'FTX': finance,
    // Management studies, and the Graduate School of Business.
    'BUS': management,
    'GSB': management,
    // Commercial, public and private law, and the faculty of law.
    'CML': law,
    'PBL': law,
    'PVL': law,
    'DOL': law,
    'MEC': mechanicalEngineering,
    'CIV': civilEngineering,
    'EEE': electricalEngineering,
    'CHE': chemicalEngineering,
    'CON': construction,
    'APG': architecture,
    // English, and the School of Languages and Literatures.
    'ELL': languages,
    'SLL': languages,
    'HST': history,
    // Political studies, and public governance.
    'POL': politics,
    'GPP': politics,
    // Sociology, anthropology, social work, feminist and African studies.
    'SOC': society,
    'ANS': society,
    'SWK': society,
    'AFS': society,
    'ASL': society,
    'AXL': society,
    'PHI': philosophy,
    'EDN': education,
    'LIS': libraries,
    'FIN': art,
    'MUZ': music,
    // Theatre, dance and performance, once drama.
    'TDP': stage,
    'DRM': stage,
    'FAM': media,
  };

  static final _code = RegExp(r'^\s*([A-Za-z]{3})\s?(\d{4})');

  /// African Studies shares its letters with linguistics, whose numbers have a
  /// 3 in the second place.
  static final _linguistics = RegExp(r'^(ASL|AXL)\d3');

  /// Null when nobody can tell.
  static Subject? of(String courseCode) {
    final code = _code.firstMatch(courseCode);
    if (code == null) return null;
    final letters = code[1]!.toUpperCase();
    return _linguistics.hasMatch('$letters${code[2]}')
        ? languages
        : _departments[letters];
  }

  /// Which of its [variants] a course has. It is always the same one, also in
  /// another semester, and courses with numbers in a row take turns.
  int variantOf(String courseCode) =>
      int.parse(_code.firstMatch(courseCode)?[2] ?? '0') % variants;
}
