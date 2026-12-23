import '../../data/student_card/student_card.dart';

extension StudentNumberWords on StudentNumber {
  String get label => switch (this) {
    StudentNumber.student => 'Student number',
    StudentNumber.peopleSoft => 'PeopleSoft ID',
  };

  /// With the other name for the PeopleSoft ID, which UCT's forms ask for
  /// (uct.ac.za, Sibling rebate bursary application 2024).
  String get cardLabel => switch (this) {
    StudentNumber.student => label,
    StudentNumber.peopleSoft => 'PeopleSoft ID (EmplID)',
  };

  /// How to recognise it when typing it in. PeopleSoft's page about a student
  /// has the one under "ID" and the other under "Campus ID".
  String get help => switch (this) {
    StudentNumber.student => 'Six letters and three digits, like XXXYYY001.',
    StudentNumber.peopleSoft => 'Digits only, usually seven. PeopleSoft shows it as “ID”, next to your Campus ID.',
  };
}

extension NumberSourceWords on NumberSource {
  /// Follows "From".
  String get label => switch (this) {
    NumberSource.fees => 'your fee account',
    NumberSource.session => 'your UCT sign-in',
    NumberSource.mail => 'your UCT mail address',
    NumberSource.amathuba => 'Amathuba',
    NumberSource.student => 'you',
  };
}

/// Why the student number is missing, in one sentence.
String gapMessage(NumberGap gap) => switch (gap) {
  NumberGap.looking => 'Looking it up at UCT',
  NumberGap.unreachable => 'UCT isn’t answering right now.',
  NumberGap.offline => 'Ridge can’t reach UCT right now.',
  NumberGap.notConnected => 'Sign in to Outlook and Ridge can find it.',
  NumberGap.notSent => 'Your UCT mail address doesn’t have it.',
  NumberGap.signedOut => 'Your UCT sign-in ended. Sign in again to see it.',
};

/// "student number", within a sentence.
String within(StudentNumber number) => switch (number) {
  StudentNumber.student => 'student number',
  StudentNumber.peopleSoft => 'PeopleSoft ID',
};

/// One character at a time, so that a screen reader spells it.
String spelled(String number) => number.split('').join(' ');
