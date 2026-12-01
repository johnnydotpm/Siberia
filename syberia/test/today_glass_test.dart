import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:syberia/src/app.dart';
import 'package:syberia/src/data/app_repository.dart';
import 'package:syberia/src/domain/models.dart';
import 'package:syberia/src/state/app_controller.dart';
import 'package:syberia/src/ui/glass/glass_platform.dart';

final _now = DateTime.now();
final _today = DateTime(_now.year, _now.month, _now.day);

/// A lesson of [subject] starting [from] minutes from now, for 45 minutes.
Lesson _lesson(String id, String subject, int from) => Lesson(
  id: id,
  subject: subject,
  teacher: 'Ewa Próbna',
  room: '12',
  start: _now.add(Duration(minutes: from)),
  end: _now.add(Duration(minutes: from + 45)),
);

SchoolEvent _homework(String id, String title, int days) => SchoolEvent(
  id: id,
  title: title,
  subject: 'Matematyka',
  date: DateTime(_today.year, _today.month, _today.day + days),
  kind: EventKind.homework,
);

AppSnapshot _snapshot({
  List<Lesson> lessons = const [],
  List<SchoolEvent> events = const [],
  List<FreeDay> freeDays = const [],
  List<LuckyNumber> luckyNumbers = const [],
}) => AppSnapshot(
  profile: const StudentProfile(
    id: 'p1',
    name: 'Anna Przykładowa',
    school: 'School',
    provider: 'Librus Synergia',
  ),
  lessons: lessons,
  grades: const [],
  events: events,
  messages: const [],
  attendance: const [],
  announcements: const [],
  notices: const [],
  freeDays: freeDays,
  luckyNumbers: luckyNumbers,
  lastSync: _now,
);

class _Repository extends AppRepository {
  _Repository(this.data);
  final AppSnapshot data;

  @override
  Future<AppSnapshot> load() async => data;

  @override
  Future<AppSnapshot> sync(AppSnapshot current) async => current;

  @override
  Future<List<Lesson>> fetchTimetableWeek(
    DateTime day, {
    String? profileId,
  }) async => const [];
}

/// The app in the glass design on [data].
Future<AppController> _pump(WidgetTester tester, AppSnapshot data) async {
  SharedPreferences.setMockInitialValues({
    'app_design_v1': 'glass',
    'app_locale_v1': 'en',
    'auto_sync_on_open_v1': false,
  });
  GlassPlatform.debugSetBackend(GlassBackend.rendered);
  addTearDown(() => GlassPlatform.debugSetBackend(GlassBackend.none));
  tester.view.physicalSize = const Size(420, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final controller = AppController(_Repository(data), updatesEnabled: false);
  await controller.bootstrap();
  await tester.pumpWidget(SyberiaApp(controller: controller));
  await tester.pumpAndSettle();
  return controller;
}

Future<void> _done(WidgetTester tester, AppController controller) async {
  await tester.pumpWidget(const SizedBox.shrink());
  controller.dispose();
}

void main() {
  testWidgets('the lesson on: which of the day it is, the day as segments, '
      'and what comes next', (tester) async {
    // Lessons over an hour and a half either side, which cannot cross
    // midnight.
    if (_now.hour < 2 || _now.hour >= 22) return;
    final controller = await _pump(
      tester,
      _snapshot(
        lessons: [
          _lesson('l1', 'Język polski', -80),
          _lesson('l2', 'Matematyka', -20),
          _lesson('l3', 'Fizyka', 35),
        ],
      ),
    );
    final card = find.byKey(const ValueKey('today-now-card'));
    expect(
      find.descendant(of: card, matching: find.text('NOW · LESSON 2 OF 3')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card, matching: find.text('Matematyka')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('today-now-day')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('today-now-next')),
        matching: find.textContaining('Fizyka'),
      ),
      findsOneWidget,
    );
    expect(find.text('Ends in 25 min'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _done(tester, controller);
  });

  testWidgets('a break says so, and counts down to the next lesson', (
    tester,
  ) async {
    // Lessons within an hour either side, which cannot cross midnight.
    if (_now.hour < 1 || _now.hour == 23) return;
    final controller = await _pump(
      tester,
      _snapshot(
        lessons: [
          _lesson('l1', 'Język polski', -50),
          _lesson('l2', 'Fizyka', 7),
        ],
      ),
    );
    expect(find.text('BREAK'), findsOneWidget);
    expect(find.text('In 7 min'), findsOneWidget);
    await _done(tester, controller);
  });

  testWidgets('holidays under way take the lesson card, and are not told '
      'twice', (tester) async {
    final controller = await _pump(
      tester,
      _snapshot(
        lessons: [_lesson('l1', 'Matematyka', 60 * 24 * 10)],
        freeDays: [
          FreeDay(
            id: 'f1',
            kind: FreeDayKind.school,
            name: 'Winter break',
            from: DateTime(_today.year, _today.month, _today.day - 1),
            to: DateTime(_today.year, _today.month, _today.day + 12),
          ),
        ],
      ),
    );
    expect(find.text('WINTER BREAK'), findsOneWidget);
    expect(find.byKey(const ValueKey('today-holiday-left')), findsOneWidget);
    expect(find.text('day 2 of 14'), findsOneWidget);
    expect(find.byKey(const ValueKey('today-free-days')), findsNothing);
    await _done(tester, controller);
  });

  testWidgets('the lucky number is one of the widgets, not a card of its '
      'own', (tester) async {
    final controller = await _pump(
      tester,
      _snapshot(luckyNumbers: [LuckyNumber(number: 7, day: _today)]),
    );
    expect(find.byKey(const ValueKey('today-widgets')), findsOneWidget);
    expect(find.byKey(const ValueKey('today-lucky-number-')), findsOneWidget);
    expect(find.byKey(const ValueKey('today-lucky-numbers')), findsNothing);
    expect(find.byKey(const ValueKey('summary-grades')), findsOneWidget);
    await _done(tester, controller);
  });

  testWidgets('homework ticked on Today stays there struck through, and the '
      'tick can be taken back', (tester) async {
    final controller = await _pump(
      tester,
      _snapshot(
        events: [
          _homework('h1', 'Zadania 1–5', 1),
          _homework('h2', 'Notatka', 3),
        ],
      ),
    );
    final first = controller.snapshot.events.first;
    await tester.tap(find.byKey(const ValueKey('homework-done-h1')));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(controller.isHomeworkDone(first), isTrue);
    expect(find.text('Zadania 1–5'), findsOneWidget);
    final title = tester.widget<Text>(find.text('Zadania 1–5'));
    expect(title.style?.decoration, TextDecoration.lineThrough);

    await tester.tap(find.byKey(const ValueKey('homework-done-h1')));
    await tester.pumpAndSettle();
    expect(controller.isHomeworkDone(first), isFalse);

    // All of it done, the block goes.
    await controller.setHomeworkDone(first, true);
    await controller.setHomeworkDone(controller.snapshot.events.last, true);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('today-homework')), findsNothing);
    await _done(tester, controller);
  });
}
