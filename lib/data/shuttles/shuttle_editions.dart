import 'published_shuttles.dart' show timetableNotice;
import 'shuttle_timetable.dart';

/// Which of a route's timetables counts on a day.
///
/// In the term UCT keeps a sheet for each route. For a vacation it leaves the
/// sheets as they are, and publishes a PDF for each route that still runs, with
/// the dates on its page.
extension ShuttleEditions on ShuttleRoute {
  /// This route with the timetable that UCT has for [day].
  ///
  /// The dates UCT published decide. Where two of them include [day], the one
  /// that begins later was made for it, as an exception to the other, and of
  /// two that begin together the shorter. The sheet stays ahead of a PDF with
  /// the same dates, because UCT corrects a sheet in place.
  ///
  /// A sheet without dates counts until a PDF names the day. That also goes for
  /// a PDF whose times Ridge does not have: better no times than last term's.
  ShuttleRoute on(DateTime day) {
    ShuttleRoute? pdf;
    for (final other in editions) {
      final dates = other.dates!;
      if (!dates.contains(day)) continue;
      final best = pdf?.dates;
      if (best == null ||
          dates.start.isAfter(best.start) ||
          dates.start == best.start && dates.end.isBefore(best.end)) {
        pdf = other;
      }
    }
    if (pdf == null) return this;

    final own = _ownDates(day);
    return own == null ||
            !own.contains(day) ||
            pdf.dates!.start.isAfter(own.start)
        ? pdf
        : this;
  }

  /// Whether Ridge has this route's times for [day]: its published dates
  /// include the day. A timetable without dates is taken to be current.
  ///
  /// Nothing stretches those dates. When UCT's page says that its timetables
  /// are valid for longer, it means the newer ones that it links to.
  bool covers(DateTime day) {
    final counts = on(day);
    if (counts.isPdf && counts.tabs.isEmpty) return false;
    return counts._ownDates(day)?.contains(day) ?? true;
  }

  /// The published dates around [day], or else the last there are. Null for a
  /// timetable without any.
  ShuttleServicePeriod? datesOn(DateTime day) {
    final dates = on(day)._ownDates(day);
    if (dates == null || dates.contains(day)) return dates;
    return [
      dates,
      for (final other in editions) other.dates!,
    ].reduce((last, other) => other.end.isAfter(last.end) ? other : last);
  }

  /// The ones that came with it, or else those in its words. They can be in the
  /// notice or only in the sheet itself, since the guide's own words replace
  /// the notice.
  ShuttleServicePeriod? _ownDates(DateTime day) {
    if (dates case final dates?) return dates;

    ShuttleServicePeriod? last;
    for (final text in [
      ...notice.split('\n'),
      ...timetableNotice(tabs).split('\n'),
    ]) {
      final dates = ShuttleServicePeriod.parse(text);
      if (dates == null) continue;
      if (dates.contains(day)) return dates;
      if (last == null || dates.end.isAfter(last.end)) last = dates;
    }
    return last;
  }
}
