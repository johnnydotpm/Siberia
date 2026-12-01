import 'models.dart';

/// What the card for the lesson now tells on Today.
enum TodayNowKind {
  /// A lesson is on.
  lesson,

  /// Today's first lesson is still to come.
  beforeLessons,

  /// Between two of today's lessons.
  between,

  /// Today's lessons are over, or there are none today: the first lesson of
  /// the next day that has any.
  nextDay,

  /// No lesson to come.
  none,
}

/// The lesson now, or the next one, from the lessons as the timetable shows
/// them: [blocks], each one or more lessons in a row, read with [lessonOf]
/// (the first lesson, ending when the last one ends) and [countOf].
///
/// Every design draws its card from this, so they tell the same.
class TodayNow<B> {
  TodayNow._({
    required this.kind,
    required this.today,
    required this.current,
    required this.featured,
    required this.laterToday,
    required this.featuredDay,
    required this.minutesTo,
    required this.minutesLeft,
    required this.progress,
  });

  factory TodayNow.of(
    List<B> blocks,
    DateTime now, {
    required Lesson Function(B block) lessonOf,
  }) {
    bool sameDay(DateTime a, DateTime b) =>
        a.year == b.year && a.month == b.month && a.day == b.day;
    final open = [
      for (final block in blocks)
        if (!lessonOf(block).cancelled) block,
    ]..sort((a, b) => lessonOf(a).start.compareTo(lessonOf(b).start));
    B? current;
    for (final block in open) {
      final lesson = lessonOf(block);
      if (!now.isBefore(lesson.start) && now.isBefore(lesson.end)) {
        current = block;
        break;
      }
    }
    final upcoming = [
      for (final block in open)
        if (lessonOf(block).start.isAfter(now)) block,
    ];
    final laterToday = [
      for (final block in upcoming)
        if (sameDay(lessonOf(block).start, now)) block,
    ];
    final today = [
      for (final block in open)
        if (sameDay(lessonOf(block).start, now)) block,
    ];
    final featured = current ?? upcoming.firstOrNull;
    final TodayNowKind kind;
    if (featured == null) {
      kind = TodayNowKind.none;
    } else if (current != null) {
      kind = TodayNowKind.lesson;
    } else if (sameDay(lessonOf(featured).start, now)) {
      final started = today.any((block) => !lessonOf(block).start.isAfter(now));
      kind = started ? TodayNowKind.between : TodayNowKind.beforeLessons;
    } else {
      kind = TodayNowKind.nextDay;
    }
    final lesson = featured == null ? null : lessonOf(featured);
    final featuredDay = lesson == null
        ? <B>[]
        : [
            for (final block in open)
              if (sameDay(lessonOf(block).start, lesson.start)) block,
          ];
    var progress = 0.0;
    var minutesLeft = 0;
    if (current != null) {
      final running = lessonOf(current);
      final length = running.end.difference(running.start).inSeconds;
      if (length > 0) {
        progress = (now.difference(running.start).inSeconds / length).clamp(
          0.0,
          1.0,
        );
      }
      minutesLeft = (running.end.difference(now).inSeconds / 60).ceil();
    }
    return TodayNow._(
      kind: kind,
      today: today,
      current: current,
      featured: featured,
      laterToday: laterToday,
      featuredDay: featuredDay,
      minutesTo: lesson == null
          ? 0
          : (lesson.start.difference(now).inSeconds / 60).ceil(),
      minutesLeft: minutesLeft,
      progress: progress,
    );
  }

  final TodayNowKind kind;

  /// All of today's lessons, those over too, in order.
  final List<B> today;

  /// The lesson on now, if any.
  final B? current;

  /// The lesson the card is about: the one on, or the next.
  final B? featured;

  /// Today's lessons still to start, in order.
  final List<B> laterToday;

  /// The lessons of [featured]'s day, in order.
  final List<B> featuredDay;

  /// Whole minutes, rounded up, until [featured] starts.
  final int minutesTo;

  /// Whole minutes, rounded up, until the lesson on ends; 0 without one.
  final int minutesLeft;

  /// How far along the lesson on is, from 0 to 1; 0 without one.
  final double progress;

  /// Whether any lesson was or is today.
  bool get hadToday => today.isNotEmpty;
}
