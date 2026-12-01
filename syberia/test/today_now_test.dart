import 'package:flutter_test/flutter_test.dart';
import 'package:syberia/src/domain/models.dart';
import 'package:syberia/src/domain/today_now.dart';

/// A lesson of [subject] from [start] for 45 minutes.
Lesson _lesson(String subject, DateTime start, {bool cancelled = false}) =>
    Lesson(
      id: '$subject-${start.toIso8601String()}',
      subject: subject,
      teacher: '',
      room: '',
      start: start,
      end: start.add(const Duration(minutes: 45)),
      cancelled: cancelled,
    );

TodayNow<Lesson> _at(List<Lesson> lessons, DateTime now) =>
    TodayNow.of(lessons, now, lessonOf: (lesson) => lesson);

void main() {
  final monday = DateTime(2026, 11, 30);
  DateTime at(int hour, int minute, {int day = 0}) =>
      DateTime(monday.year, monday.month, monday.day + day, hour, minute);
  final day = [
    _lesson('Język polski', at(8, 0)),
    _lesson('Matematyka', at(8, 55)),
    _lesson('Fizyka', at(9, 50)),
    _lesson('Biologia', at(8, 0, day: 1)),
    _lesson('Historia', at(8, 55, day: 1)),
  ];

  test('before the first lesson: today\'s first, in whole minutes', () {
    final now = _at(day, at(7, 25));
    expect(now.kind, TodayNowKind.beforeLessons);
    expect(now.featured!.subject, 'Język polski');
    expect(now.minutesTo, 35);
    expect(now.laterToday, hasLength(3));
    expect(now.today, hasLength(3));
    expect(now.progress, 0);
  });

  test('during a lesson: how far along it is and the minutes left', () {
    final now = _at(day, at(9, 17));
    expect(now.kind, TodayNowKind.lesson);
    expect(now.current!.subject, 'Matematyka');
    expect(now.featured, same(now.current));
    expect(now.minutesLeft, 23);
    expect(now.progress, closeTo(22 / 45, 0.001));
    expect(now.laterToday.single.subject, 'Fizyka');
  });

  test('in a break: the next lesson, today\'s lessons already started', () {
    final now = _at(day, at(9, 43));
    expect(now.kind, TodayNowKind.between);
    expect(now.featured!.subject, 'Fizyka');
    expect(now.minutesTo, 7);
    expect(now.current, isNull);
  });

  test('after the lessons: the next day\'s first, and that day\'s lessons', () {
    final now = _at(day, at(14, 5));
    expect(now.kind, TodayNowKind.nextDay);
    expect(now.featured!.subject, 'Biologia');
    expect(now.hadToday, isTrue);
    expect(now.featuredDay.map((lesson) => lesson.subject), [
      'Biologia',
      'Historia',
    ]);
  });

  test('a day without lessons says so, and points at the next day', () {
    final now = _at(day.skip(3).toList(), at(10, 0));
    expect(now.kind, TodayNowKind.nextDay);
    expect(now.hadToday, isFalse);
  });

  test('nothing to come, and cancelled lessons count for nothing', () {
    expect(_at(const [], at(10, 0)).kind, TodayNowKind.none);
    final now = _at([
      _lesson('Matematyka', at(10, 0), cancelled: true),
    ], at(10, 10));
    expect(now.kind, TodayNowKind.none);
    expect(now.today, isEmpty);
  });
}
