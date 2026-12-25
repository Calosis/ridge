import '../../data/campus_info/event_sort.dart';
import '../../ui/landscape/posters/poster_painter.dart';
import '../campus_info/academic_pictures.dart';
import '../campus_info/event_pictures.dart';
import 'today_facts.dart';

/// What the poster of [date] shows.
PosterKind comingKind(ComingDate date) => switch (date) {
  ComingHoliday(:final title) => holidayPoster(title),
  ComingEvent(:final event) => eventPoster(event),
  ComingOther(isExam: true) => PosterKind.exam,
  ComingOther(:final title) => posterKind(ownSort(title)),
};
