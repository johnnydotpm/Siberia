part of '../app_shell.dart';

// What Today's cards tell, apart from how they look: every design draws its
// own card from the same content, so they never tell different things.

/// What the card of the lesson now tells: which lesson it is, when, the day
/// as a line of lessons, the countdown, and what comes after it. In place of
/// it [holiday] when days off are under way, or nothing to tell when no
/// lesson is ahead at all.
class _NowContent {
  const _NowContent._({
    this.holiday,
    this.featured,
    this.label = '',
    this.when = '',
    this.details = '',
    this.left,
    this.right,
    this.after,
    this.timeline = const [],
    this.current,
    this.progress = 0,
    this.kind = TodayNowKind.none,
  });

  /// The days off under way, told in place of the lesson.
  final _HolidayContent? holiday;

  /// The lesson the card is of; none when no lesson is ahead.
  final _LessonBlock? featured;

  /// "Now · lesson 2 of 6", and the time on its right.
  final String label;
  final String when;

  /// The room and the teacher, and the time of a lesson of another day.
  final String details;

  /// The countdown, and when the day ends.
  final String? left;
  final String? right;

  /// What comes after, on the line at the bottom.
  final _LessonBlock? after;

  /// The lessons of the day the card is of.
  final List<_LessonBlock> timeline;

  /// The lesson on, and how far along it is, from 0 to 1.
  final _LessonBlock? current;
  final double progress;
  final TodayNowKind kind;

  /// Whether the card is of a lesson of another day.
  bool get dayAhead => kind == TodayNowKind.nextDay;

  static _NowContent of(
    BuildContext context,
    AppController controller,
    DateTime now,
  ) {
    final state = _todayNow(controller, now);
    final featured = state.featured;
    final holiday = _glassHoliday(controller.snapshot.freeDays, now);
    if (holiday != null && !state.hadToday) {
      return _NowContent._(
        holiday: _HolidayContent.of(context, holiday, featured, now),
        featured: featured,
      );
    }
    if (featured == null) return const _NowContent._();
    final lesson = featured.lesson;
    final current = state.current;
    final laterToday = state.laterToday;
    final String label;
    final String when;
    String? left;
    String? right;
    _LessonBlock? after;
    switch (state.kind) {
      case TodayNowKind.lesson:
        final before = state.today
            .takeWhile((block) => block != current)
            .fold(0, (sum, block) => sum + block.count);
        final all = state.today.fold(0, (sum, block) => sum + block.count);
        label =
            '${context.tr('nowLesson')} · '
            '${context.trArgs('todayLessonOf', {'number': '${before + 1}', 'count': '$all'})}';
        when = '${_time(lesson.start)} – ${_time(lesson.end)}';
        left = context.trArgs('lessonEndsIn', {
          'minutes': '${state.minutesLeft}',
        });
        after = laterToday.firstOrNull;
        right = after == null
            ? context.tr('todayLastLesson')
            : context.trArgs('todayLessonsUntil', {
                'time': _time(state.today.last.lesson.end),
              });
      case TodayNowKind.between:
        label = context.tr('todayBreak');
        when = context.trArgs('todayBreakUntil', {'time': _time(lesson.start)});
        left = context.trArgs('lessonStartsIn', {
          'minutes': '${state.minutesTo}',
        });
        right = context.trArgs('todayLessonsUntil', {
          'time': _time(state.today.last.lesson.end),
        });
        after = laterToday.skip(1).firstOrNull;
      case TodayNowKind.beforeLessons:
        label = context.tr('todayFirstLesson');
        when = '${_time(lesson.start)} – ${_time(lesson.end)}';
        left = state.minutesTo <= 60
            ? context.trArgs('lessonStartsIn', {
                'minutes': '${state.minutesTo}',
              })
            : context.trArgs('lessonStartsAt', {'time': _time(lesson.start)});
        right = _dayLessons(context, state.today);
      case TodayNowKind.nextDay || TodayNowKind.none:
        label = context.tr(state.hadToday ? 'todayDone' : 'todayNoLessons');
        final day = DateTime(
          lesson.start.year,
          lesson.start.month,
          lesson.start.day,
        );
        when = calendarDaysBetween(now, day) == 1
            ? context.tr('widgetTomorrow')
            : '${_shortWeekday(context, day)}, ${_shortDate(context, day)}';
        right = _dayLessons(context, state.featuredDay);
    }
    final dayAhead = state.kind == TodayNowKind.nextDay;
    return _NowContent._(
      featured: featured,
      label: label,
      when: when,
      details: [
        if (dayAhead) '${_time(lesson.start)}–${_time(lesson.end)}',
        _blockDetails(context, featured),
      ].where((value) => value.isNotEmpty).join(' · '),
      left: left,
      right: right,
      after: after,
      timeline: dayAhead ? state.featuredDay : state.today,
      current: current,
      progress: state.progress,
      kind: state.kind,
    );
  }

  /// "Physics · 10:45 · room 204": the lesson after, on its line.
  static String afterDetails(BuildContext context, _LessonBlock after) => [
    _time(after.lesson.start),
    if (after.lesson.room.isNotEmpty) _room(context, after.lesson.room),
  ].join(' · ');

  /// "6 lessons in all · until 13:20".
  static String? _dayLessons(BuildContext context, List<_LessonBlock> day) =>
      day.isEmpty
      ? null
      : context.trArgs('todayDayLessons', {
          'lessons': _lessonCount(
            context,
            day.fold(0, (sum, block) => sum + block.count),
          ),
          'time': _time(day.last.lesson.end),
        });
}

/// What the card of days off under way tells: their name and dates, how
/// many days are left, how far along they are, and the first lesson after.
class _HolidayContent {
  const _HolidayContent._({
    required this.day,
    required this.school,
    required this.name,
    required this.dates,
    required this.countdown,
    required this.length,
    required this.passed,
    required this.next,
    required this.nextDetails,
  });

  factory _HolidayContent.of(
    BuildContext context,
    FreeDay day,
    _LessonBlock? next,
    DateTime now,
  ) {
    final school = day.kind == FreeDayKind.school;
    final today = DateTime(now.year, now.month, now.day);
    return _HolidayContent._(
      day: day,
      school: school,
      name: day.name.isEmpty
          ? context.tr(school ? 'freeDaySchool' : 'freeDayClass')
          : _capitalize(day.name),
      dates: _sameDay(day.from, day.to)
          ? _shortDate(context, day.from)
          : '${_shortDate(context, day.from)} – '
                '${_shortDate(context, day.to)}',
      countdown: _freeDaysCountdown(context, day, now),
      length: calendarDaysBetween(day.from, day.to) + 1,
      passed: calendarDaysBetween(day.from, today) + 1,
      next: next,
      nextDetails: next == null
          ? ''
          : '${_shortWeekday(context, next.lesson.start)}, '
                '${_time(next.lesson.start)}',
    );
  }

  final FreeDay day;

  /// Whether they are the school's, which are told warm; the class's are
  /// told cool.
  final bool school;
  final String name;
  final String dates;

  /// "10 days left".
  final String countdown;

  /// How many days they last, and which of them today is.
  final int length;
  final int passed;

  /// The first lesson after them, and its weekday and time.
  final _LessonBlock? next;
  final String nextDetails;

  /// How far along they are, from 0 to 1.
  double get fraction => (passed / length).clamp(0.0, 1.0);

  /// "Day 3 of 12".
  String dayOf(BuildContext context) => context.trArgs('freeDaysDayOf', {
    'day': '${passed.clamp(1, length)}',
    'days': '$length',
  });

  /// The tone of their card: warm for the school's, as the calendar has
  /// them.
  ({Color background, Color foreground, Color accent}) tone(
    Brightness brightness,
  ) => SubjectColors.tone(school ? 46 : 172, brightness);
}
