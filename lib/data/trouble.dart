import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart' show DioException, DioExceptionType;
import 'package:http/http.dart' show ClientException;

/// What went wrong, as far as it matters to a student. What a page says about
/// it is written here and nowhere else.
///
/// Words in this file follow the rules in docs/ridge-design.md: what it means
/// for the student, then what to do, in two short sentences at most.
enum Trouble {
  /// There was no way through: no connection, or a network that answers in
  /// UCT's place, as a Wi-Fi sign-in page does.
  offline,

  /// They were reached and gave no usable answer: too slow, or an error.
  noAnswer,

  /// They asked for fewer questions.
  busy,

  /// They answered, and Ridge cannot read this page any more. Trying again
  /// rarely helps; their own site does.
  changed,

  /// What was asked for is no longer there.
  gone,

  /// They do not let Ridge do this.
  notAllowed,

  /// They ended the sign-in, or there is none.
  signIn,

  /// Not a failure. The account or the page changed while this was on its way,
  /// and what comes next replaces it. Say nothing.
  superseded,

  /// Something with words of its own, such as "Choose an answer first."
  other;

  /// What a page says. [who] as in the middle of a sentence: "UCT",
  /// "Amathuba", "the library".
  String words([String who = 'UCT']) => switch (this) {
    offline => '${brief(who)} Check your connection and try again.',
    noAnswer => '${brief(who)} Try again in a few minutes.',
    busy => '${brief(who)} Wait a moment, then try again.',
    changed => '${brief(who)} Open it ${_there(who)} instead.',
    gone => '${brief(who)} Go back and refresh the list.',
    notAllowed => '${brief(who)} You can do it ${_there(who)}.',
    signIn => '${brief(who)} Sign in again to carry on.',
    superseded || other => '${brief(who)} Try again.',
  };

  static String _there(String who) =>
      who == 'Amathuba' || who == 'Outlook' ? 'in $who' : 'on UCT’s site';

  /// The first of those sentences, for a toast.
  String brief([String who = 'UCT']) {
    final first = who.isEmpty ? who : who[0].toUpperCase() + who.substring(1);
    return switch (this) {
      offline => 'Ridge can’t reach $who right now.',
      noAnswer => '$first isn’t answering right now.',
      busy => '$first is busy right now.',
      changed => 'This page has changed, and Ridge can’t read it yet.',
      gone => '$first no longer has this.',
      notAllowed => '$first doesn’t allow this from Ridge.',
      signIn => 'Your ${who.replaceFirst('the ', '')} sign-in ended.',
      superseded => 'Something changed while this was loading.',
      other => 'That didn’t work.',
    };
  }

  /// Whether asking again without being told to can help.
  bool get passes => switch (this) {
    offline || noAnswer || busy => true,
    _ => false,
  };
}

/// An exception that knows what it means for the student.
abstract interface class TroubleException implements Exception {
  Trouble get trouble;

  /// Who it was about, as in the middle of a sentence.
  String get who;

  /// Plain words for the student.
  String get message;
}

/// What kind of trouble [error] is, whatever threw it.
Trouble troubleOf(Object error) => switch (error) {
  final Trouble trouble => trouble,
  TroubleException(:final trouble) => trouble,
  TimeoutException() => Trouble.noAnswer,
  DioException(type: DioExceptionType.badResponse) => Trouble.noAnswer,
  DioException(type: DioExceptionType.cancel) => Trouble.superseded,
  IOException() || ClientException() || DioException() => Trouble.offline,
  _ => Trouble.noAnswer,
};

/// What a page says about [error]. [who] is for errors that do not know it.
String troubleWords(Object error, {String who = 'UCT'}) => switch (error) {
  TroubleException(:final message) => message,
  _ => troubleOf(error).words(who),
};

/// The words for something the student wanted to send, save or change:
/// "Not sent. Outlook isn’t answering right now." [undone] is what did not
/// happen: "Not sent", "Not saved", "Not deleted".
String undoneWords(String undone, Object error, {String who = 'UCT'}) =>
    switch (error) {
      TroubleException(trouble: Trouble.other, :final message) =>
        '$undone. $message',
      TroubleException(:final trouble, :final who) =>
        '$undone. ${trouble.brief(who)}',
      _ => '$undone. ${troubleOf(error).brief(who)}',
    };
