import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syberia/src/domain/models.dart';
import 'package:syberia/src/l10n/app_localizations.dart';
import 'package:syberia/src/live_activity.dart';

final _day = DateTime(2026, 12, 14);
final _l10n = AppLocalizations(const Locale('pl'));

Lesson _lesson(
  String subject,
  int hour,
  int minute, {
  bool cancelled = false,
  bool substitution = false,
  DateTime? day,
}) {
  final date = day ?? _day;
  final start = DateTime(date.year, date.month, date.day, hour, minute);
  return Lesson(
    id: '$subject$hour$minute',
    subject: subject,
    teacher: 'Teacher',
    room: '1$hour',
    start: start,
    end: start.add(const Duration(minutes: 45)),
    cancelled: cancelled,
    substitution: substitution,
  );
}

AppSnapshot _snapshot(List<Lesson> lessons) => AppSnapshot(
  profile: const StudentProfile(
    id: 'test',
    name: 'Test',
    school: 'School',
    provider: 'Librus Synergia',
  ),
  lessons: lessons,
  grades: const [],
  events: const [],
  messages: const [],
  attendance: const [],
  announcements: const [],
  notices: const [],
  lastSync: _day,
);

DateTime _at(int hour, int minute) =>
    DateTime(_day.year, _day.month, _day.day, hour, minute);

void main() {
  final day = _snapshot([
    _lesson('Matematyka', 8, 0),
    _lesson('Fizyka', 8, 55, substitution: true),
    _lesson('Chemia', 9, 50, cancelled: true),
    _lesson('Historia', 10, 45),
    _lesson('Biologia', 8, 0, day: _day.add(const Duration(days: 1))),
  ]);

  test('shows the lesson going on and the one after it', () {
    final state = buildLiveLessonState(day, _at(8, 10), _l10n)!;
    expect(state.lessonNow, isTrue);
    expect(state.subject, 'Matematyka');
    expect(state.from, _at(8, 0));
    expect(state.to, _at(8, 45));
    expect(state.index, 1);
    // The cancelled lesson does not count.
    expect(state.count, 3);
    expect(state.nextSubject, 'Fizyka');
    expect(state.nextStart, _at(8, 55));
    expect(state.dayStart, _at(8, 0));
    expect(state.dayEnd, _at(11, 30));
    expect(state.labels['now'], _l10n.text('widgetNow'));
  });

  test('counts a break down to the lesson coming', () {
    final state = buildLiveLessonState(day, _at(8, 50), _l10n)!;
    expect(state.lessonNow, isFalse);
    expect(state.subject, 'Fizyka');
    expect(state.substitution, isTrue);
    expect(state.from, _at(8, 45));
    expect(state.to, _at(8, 55));
    expect(state.index, 2);
    expect(state.nextSubject, 'Historia');

    // A gap where the cancelled lesson was is a break too.
    final gap = buildLiveLessonState(day, _at(10, 0), _l10n)!;
    expect(gap.lessonNow, isFalse);
    expect(gap.subject, 'Historia');
    expect(gap.from, _at(9, 40));
    expect(gap.nextSubject, isNull);
  });

  test('starts an hour before the first lesson and ends after the last', () {
    expect(buildLiveLessonState(day, _at(6, 59), _l10n), isNull);
    final early = buildLiveLessonState(day, _at(7, 30), _l10n)!;
    expect(early.lessonNow, isFalse);
    expect(early.subject, 'Matematyka');
    expect(early.from, _at(7, 0));
    expect(early.to, _at(8, 0));
    expect(buildLiveLessonState(day, _at(11, 30), _l10n), isNull);
    expect(buildLiveLessonState(_snapshot(const []), _at(9, 0), _l10n), isNull);
  });

  test('uses the short names and writes the JSON the iPhone reads', () {
    final state = buildLiveLessonState(
      day,
      _at(10, 50),
      _l10n,
      shortNames: const {'Historia': 'Hist'},
    )!;
    final json = state.toJson();
    expect(json['phase'], 'lesson');
    expect(json['subject'], 'Hist');
    expect(json['room'], '110');
    expect(json['from'], _at(10, 45).millisecondsSinceEpoch);
    expect(json['to'], _at(11, 30).millisecondsSinceEpoch);
    expect(json['index'], 3);
    expect(json['count'], 3);
    expect(json.containsKey('nextSubject'), isFalse);
    expect(json['labels'], containsPair('lessonOf', 'lekcja %d z %d'));
  });

  test('lays out the coming days for Android, lesson by lesson', () {
    final schedule = buildLiveLessonSchedule(day, _at(6, 0), _l10n);
    // Today from an hour before the first lesson, then tomorrow the same way.
    expect(
      [
        for (final state in schedule)
          (state.subject, state.lessonNow, state.from, state.to),
      ],
      [
        ('Matematyka', false, _at(7, 0), _at(8, 0)),
        ('Matematyka', true, _at(8, 0), _at(8, 45)),
        ('Fizyka', false, _at(8, 45), _at(8, 55)),
        ('Fizyka', true, _at(8, 55), _at(9, 40)),
        ('Historia', false, _at(9, 40), _at(10, 45)),
        ('Historia', true, _at(10, 45), _at(11, 30)),
        ('Biologia', false, _at(31, 0), _at(32, 0)),
        ('Biologia', true, _at(32, 0), _at(32, 45)),
      ],
    );
    expect(
      schedule.first.labels,
      containsPair('title', 'Lekcja na ekranie blokady'),
    );
    // Lessons past the horizon are left for a later sync.
    expect(
      buildLiveLessonSchedule(day, _at(6, 0), _l10n, days: 1).last.subject,
      'Historia',
    );
    expect(buildLiveLessonSchedule(day, _at(33, 0), _l10n), isEmpty);
  });

  test('hands Android the schedule, and ends it when there is none', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final calls = <MethodCall>[];
    const channel = MethodChannel('siberia/live_activity');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );
    const bridge = LiveActivityBridge();
    final schedule = buildLiveLessonSchedule(day, _at(6, 0), _l10n);

    expect(
      await bridge.show(null, profile: 'test', schedule: schedule),
      isTrue,
    );
    expect(await bridge.show(null, profile: 'test'), isFalse);

    expect(calls.map((call) => call.method), ['update', 'end']);
    final sent = jsonDecode(calls.first.arguments['states'] as String) as List;
    expect(sent, hasLength(schedule.length));
    expect((sent.first as Map)['subject'], 'Matematyka');
  });
}
