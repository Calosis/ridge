import 'package:ridge/data/portal/student_models.dart';

/// Made-up years of results, in the order of the page: released first.
CourseResult result(String code, String title, [String mark = '']) =>
    CourseResult.fromJson({
      'courseCode': code,
      'courseTitle': title,
      'gradeFinal': mark,
    });

final resultYears = {
  'seven': [
    result('CSC2001F', 'Data structures', '78'),
    result('CSC2002S', 'Parallel programming and computer architecture', '71'),
    result('CSC2006Z', 'Programming laboratory', 'PA'),
    result('CSC2046S', 'Digital graphics', '81'),
    result('INF2008F', 'Information economics', '84'),
    result('INF2010S', 'Database design and queries', '74'),
    result('PHI2043S', 'Business ethics'),
  ],
  'low': [
    result('MAM1000W', 'Mathematics 1', '38'),
    result('CSC1015F', 'Computer science 1015', '66'),
    result('PHY1004W', 'Matter and interactions', '52'),
    result('STA1000S', 'Introductory statistics', '71'),
    result('ECO1010F', 'Microeconomics', '58'),
  ],
  'one': [result('CSC1010H', 'Computer science extended', '75')],
  'twelve': [
    result('ACC1006F', 'Financial accounting', '64'),
    result('BUS1036F', 'Evidence-based management', '72'),
    result('CSC1015F', 'Computer science 1015', '88'),
    result('CSC1016S', 'Computer science 1016', '81'),
    result('ECO1010F', 'Microeconomics', '58'),
    result('ECO1011S', 'Macroeconomics', '61'),
    result('INF1002F', 'Information systems 1', '77'),
    result('MAM1010F', 'Mathematics 1010', '55'),
    result('MAM1012S', 'Mathematics 1012', '49'),
    result('PHI1024F', 'Introduction to philosophy', '72'),
    result('STA1000S', 'Introductory statistics', '74'),
    result('DOH1002F', 'Language in the humanities', '69'),
  ],
  'none': [
    result('CSC3002F', 'Operating systems'),
    result('CSC3003S', 'Compilers and theory of algorithms'),
    result('INF3011F', 'Project management'),
    result('INF3014F', 'Electronic commerce'),
  ],
  'passes': [
    result('CSC2006Z', 'Programming laboratory', 'PA'),
    result('DOH1002F', 'Language in the humanities', 'PA'),
  ],
};
